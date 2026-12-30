/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_js_runtime.cpp
	Desc: runs JavaScript and TypeScript mods, on quickjs-ng.

	What a script can and cannot do is the same as in Lua (sam_lua_runtime.cpp):
	  * memory        JS_SetMemoryLimit; a script over it gets an out-of-memory error
	  * stack         JS_SetMaxStackSize; endless recursion is a RangeError, not a crash
	  * time          a deadline checked by JS_SetInterruptHandler ends `while(true){}`
	  * no file, network or system access: quickjs-libc is not part of the build
	  * every script has its own context, so a broken one stops only itself

	The sam_* functions themselves live in sam_lua_runtime.cpp and nowhere else.
	samJsCall below carries a call from JavaScript to them and the answer back.

	TypeScript is turned into JavaScript once, when it is loaded, by typescript.js
	in a runtime of its own, and kept in a cache named after the source's hash.

-------------------------------------------------------------------------------*/

#ifndef NOMINMAX
#define NOMINMAX // keep windows.h min/max macros away from the engine and QuickJS headers
#endif

#include "sam_js_runtime.hpp"
#include "sam_classes.hpp"   // noteScript
#include "sam_errors.hpp"    // writeFileAtomic
#include "sam_logger.hpp"
#include "sam_lua_runtime.hpp"
#include "sam_net.hpp"       // what a refused call answers
#include "sam_problems.hpp"

#include "lua.h"
#include "lauxlib.h"

extern "C" {
#include "quickjs.h"
}

#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <map>
#include <set>
#include <sstream>
#include <string>
#include <vector>

namespace
{
	// ---- runtime state --------------------------------------------------------
	JSRuntime* g_rt   = nullptr;   // sandbox runtime (mod scripts run here)
	JSRuntime* g_tsRt = nullptr;   // privileged transpile runtime (typescript.js)
	JSContext* g_tsCtx = nullptr;
	SAMJs::SandboxConfig g_cfg;

	struct Script
	{
		JSContext* ctx = nullptr;
		JSValue onEvent = JS_UNDEFINED; // owned ref, or JS_UNDEFINED
		JSValue onTick  = JS_UNDEFINED; // owned ref to on_tick (v0.7.0), or JS_UNDEFINED
		std::string path;
		std::string ns;                 // owning mod namespace (per-mod data / custom hooks / timers)
		bool enabled = false;
	};
	std::vector<Script> g_scripts;

	// The mod whose script is running, shared with Lua: set around every callback and top-level
	// run, so a function knows which mod called it.
	std::string& g_currentNs = SAMLua::currentNamespace();

	// ---- wall-clock watchdog --------------------------------------------------
	long long g_deadlineMs = 0; // 0 = disabled

	long long nowMs()
	{
		return (long long)std::chrono::duration_cast<std::chrono::milliseconds>(
			std::chrono::steady_clock::now().time_since_epoch()).count();
	}
	int g_deadlineDepth = 0; // reentrancy depth (nesting-aware watchdog)
	bool g_ranTooLong = false; // the deadline cut off the call that is ending
	void setDeadline(long long budgetMs) { if ( g_deadlineDepth++ == 0 ) { g_deadlineMs = nowMs() + budgetMs; g_ranTooLong = false; } }
	void clearDeadline() { if ( --g_deadlineDepth <= 0 ) { g_deadlineDepth = 0; g_deadlineMs = 0; } }

	int js_interrupt(JSRuntime* /*rt*/, void* /*opaque*/)
	{
		if ( g_deadlineMs == 0 || nowMs() <= g_deadlineMs ) { return 0; }
		g_ranTooLong = true;
		return 1; // nonzero = abort
	}

	// ---- small fs helpers -----------------------------------------------------
	bool readFile(const std::string& path, std::string& out)
	{
		std::ifstream f(path, std::ios::binary);
		if ( !f ) { return false; }
		std::ostringstream ss;
		ss << f.rdbuf();
		out = ss.str();
		return true;
	}
	std::string hashKey(const std::string& src)
	{
		// FNV-1a 64 over the source + a salt that encodes transpiler id/opts so a
		// compiler/option change auto-invalidates every cache entry.
		uint64_t h = 1469598103934665603ULL;
		const std::string salt = "|ts5.8.3|target=ES2020|isolatedModules|fmt1";
		auto mix = [&](const std::string& s) {
			for ( unsigned char c : s ) { h ^= c; h *= 1099511628211ULL; }
		};
		mix(src);
		mix(salt);
		// 16-hex-digit key. Built by hand (not snprintf) because Barony's headers
		// macro-remap snprintf -> _snprintf, which breaks std::snprintf.
		static const char* const HEX = "0123456789abcdef";
		std::string out(16, '0');
		for ( int i = 15; i >= 0; --i ) { out[(std::size_t)i] = HEX[h & 0xFULL]; h >>= 4; }
		return out;
	}

	// ---- JS value helpers -----------------------------------------------------
	std::string exceptionToString(JSContext* ctx)
	{
		JSValue exc = JS_GetException(ctx);
		std::string out = "(unknown JS error)";
		const char* s = JS_ToCString(ctx, exc);
		if ( s ) { out = s; JS_FreeCString(ctx, s); }
		if ( JS_IsObject(exc) )
		{
			JSValue stack = JS_GetPropertyStr(ctx, exc, "stack");
			const char* st = JS_ToCString(ctx, stack);
			if ( st )
			{
				std::string sstr(st);
				if ( !sstr.empty() && sstr != "undefined" ) { out += " | "; out += sstr; }
				JS_FreeCString(ctx, st);
			}
			JS_FreeValue(ctx, stack);
		}
		JS_FreeValue(ctx, exc);
		return out;
	}

	JSValue makeEventObject(JSContext* ctx, const SAMJs::Event& ev)
	{
		JSValue obj = JS_NewObject(ctx);
		JS_SetPropertyStr(ctx, obj, "name", JS_NewString(ctx, ev.name.c_str()));
		// Seed from the SHARED write-back store, exactly as the Lua side does. Building this
		// from the raw engine event instead was a real bug: a Lua mod would set damage to 5,
		// then any JS script at all -- including one whose on_event is empty -- would be
		// handed the original 10 and record it straight back over the 5. In practice that
		// meant a single JS mod anywhere in the load order silently reverted every Lua mod's
		// change, and two JS mods could never chain either.
		for ( const auto& kv : ev.ints )
		{
			const double v = SAMLua::lastEventNumber(kv.first.c_str(), (double)kv.second);
			JS_SetPropertyStr(ctx, obj, kv.first.c_str(), SAMLua::isWhole(kv.second) ? JS_NewInt64(ctx, (int64_t)v) : JS_NewFloat64(ctx, v));
		}
		for ( const auto& kv : ev.strings )
		{
			const std::string v = SAMLua::lastEventString(kv.first.c_str(), kv.second);
			JS_SetPropertyStr(ctx, obj, kv.first.c_str(), JS_NewStringLen(ctx, v.data(), v.size()));   // with its length
		}
		return obj;
	}
	// ---- the sam_* functions ------------------------------------------------------------------
	//
	// Every function is written once, for Lua, in sam_lua_runtime.cpp, together with its
	// multiplayer rules. A call from JavaScript turns its arguments into Lua values, makes that
	// same call and turns the answer back. What JavaScript sees differently is all in this section:
	//
	//   * An argument a function cannot use is reported in the log and the call answers what a
	//     refused call answers. In Lua the same mistake raises an error in the script.
	//   * "Nothing" is undefined and not null, because null < 10 is true: a refused read would
	//     pass for a small number. ANSWERS_NULL lists the few that have always said null.
	//   * Several answers at once (x, y) come back as an array.
	//   * A function given as a callback becomes a Lua function that calls it, so timers and
	//     behaviours need nothing of their own here.

	const std::set<std::string> ANSWERS_NULL = {
		"sam_get_entity_color", "sam_get_pointer", "sam_get_room", "sam_spawn_exit", "sam_world_to_screen",
	};

	// The argument (from 0) a function stores as it is. It crosses as the text JSON.stringify
	// writes, so {} stays an object, keys keep their order and toJSON is honoured.
	const std::map<std::string, int> STORED_ARGUMENT = {
		{ "sam_save_data", 1 }, { "sam_world_save", 1 },
		{ "sam_set_monster_data", 2 }, { "sam_set_player_data", 2 }, { "sam_set_item_data", 2 },
	};

	constexpr int MAX_VALUE_DEPTH = 16;   // an object that holds itself would never end

	struct JsCallback { JSContext* ctx; JSValue fn; };

	int samJsCallbackFree(lua_State* Ls)
	{
		JsCallback* cb = (JsCallback*)lua_touserdata(Ls, 1);
		if ( cb && cb->ctx )
		{
			JS_FreeValue(cb->ctx, cb->fn);
			JS_FreeContext(cb->ctx);
			cb->ctx = nullptr;
		}
		return 0;
	}

	// The Lua function that stands for a JavaScript one. Only whole numbers are ever passed to a
	// callback (a behaviour gets its entity's uid), and nothing reads what it returns.
	int samJsCallbackCall(lua_State* Ls)
	{
		const JsCallback* cb = (const JsCallback*)lua_touserdata(Ls, lua_upvalueindex(1));
		JSValue arg = JS_NewInt64(cb->ctx, (int64_t)lua_tointeger(Ls, 1));
		setDeadline(g_cfg.callbackBudgetMs);
		JSValue ret = JS_Call(cb->ctx, cb->fn, JS_UNDEFINED, lua_gettop(Ls) > 0 ? 1 : 0, &arg);
		clearDeadline();
		const bool failed = JS_IsException(ret);
		if ( failed ) { lua_pushstring(Ls, exceptionToString(cb->ctx).c_str()); }
		JS_FreeValue(cb->ctx, ret);
		return failed ? lua_error(Ls) : 0;
	}

	// Push one JavaScript value. False, with nothing pushed, for a value that has no Lua form.
	bool samJsPush(lua_State* Ls, JSContext* ctx, JSValueConst v, int depth, const char*& why)
	{
		if ( depth > MAX_VALUE_DEPTH || !lua_checkstack(Ls, 6) ) { why = "is nested too deep"; return false; }
		if ( JS_IsUndefined(v) || JS_IsNull(v) ) { lua_pushnil(Ls); return true; }
		if ( JS_IsBool(v) ) { lua_pushboolean(Ls, JS_ToBool(ctx, v)); return true; }
		if ( JS_IsNumber(v) )
		{
			double d = 0.0;
			JS_ToFloat64(ctx, &d, v);
			if ( d == std::floor(d) && std::fabs(d) <= 9007199254740991.0 ) { lua_pushinteger(Ls, (lua_Integer)d); }
			else { lua_pushnumber(Ls, (lua_Number)d); }
			return true;
		}
		if ( JS_IsString(v) )
		{
			std::size_t n = 0;
			const char* s = JS_ToCStringLen(ctx, &n, v);
			if ( !s ) { JS_FreeValue(ctx, JS_GetException(ctx)); why = "is text that could not be read"; return false; }
			lua_pushlstring(Ls, s, n);
			JS_FreeCString(ctx, s);
			return true;
		}
		if ( JS_IsFunction(ctx, v) )
		{
			JsCallback* cb = (JsCallback*)lua_newuserdatauv(Ls, sizeof(JsCallback), 0);
			cb->ctx = JS_DupContext(ctx);
			cb->fn = JS_DupValue(ctx, v);
			if ( luaL_newmetatable(Ls, "sam.js_function") )
			{
				lua_pushcfunction(Ls, samJsCallbackFree);
				lua_setfield(Ls, -2, "__gc");
			}
			lua_setmetatable(Ls, -2);
			lua_pushcclosure(Ls, samJsCallbackCall, 1);
			return true;
		}
		if ( JS_IsArray(v) )
		{
			JSValue length = JS_GetPropertyStr(ctx, v, "length");
			std::uint32_t n = 0;
			JS_ToUint32(ctx, &n, length);
			JS_FreeValue(ctx, length);
			lua_newtable(Ls);
			for ( std::uint32_t i = 0; i < n; ++i )
			{
				JSValue e = JS_GetPropertyUint32(ctx, v, i);
				const bool ok = samJsPush(Ls, ctx, e, depth + 1, why);
				JS_FreeValue(ctx, e);
				if ( !ok ) { lua_pop(Ls, 1); return false; }
				lua_rawseti(Ls, -2, (lua_Integer)i + 1);
			}
			return true;
		}
		if ( JS_IsObject(v) )
		{
			JSPropertyEnum* props = nullptr;
			std::uint32_t n = 0;
			if ( JS_GetOwnPropertyNames(ctx, &props, &n, v, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) < 0 )
			{
				JS_FreeValue(ctx, JS_GetException(ctx));
				why = "is an object that could not be read";
				return false;
			}
			lua_newtable(Ls);
			bool ok = true;
			for ( std::uint32_t i = 0; i < n && ok; ++i )
			{
				const char* key = JS_AtomToCString(ctx, props[i].atom);
				lua_pushstring(Ls, key ? key : "");
				if ( key ) { JS_FreeCString(ctx, key); }
				JSValue e = JS_GetProperty(ctx, v, props[i].atom);
				ok = samJsPush(Ls, ctx, e, depth + 1, why);
				JS_FreeValue(ctx, e);
				if ( ok ) { lua_rawset(Ls, -3); }
			}
			JS_FreePropertyEnum(ctx, props, n);
			if ( !ok ) { lua_pop(Ls, 2); }
			return ok;
		}
		why = "is a value S.A.M cannot take";
		return false;
	}

	// Read one Lua value as a JavaScript one. Raises no Lua error.
	JSValue samJsRead(lua_State* Ls, int idx, JSContext* ctx)
	{
		idx = lua_absindex(Ls, idx);
		switch ( lua_type(Ls, idx) )
		{
			case LUA_TBOOLEAN: return JS_NewBool(ctx, lua_toboolean(Ls, idx));
			case LUA_TNUMBER:
				return lua_isinteger(Ls, idx) ? JS_NewInt64(ctx, (int64_t)lua_tointeger(Ls, idx)) : JS_NewFloat64(ctx, (double)lua_tonumber(Ls, idx));
			case LUA_TSTRING:
			{
				std::size_t n = 0;
				const char* s = lua_tolstring(Ls, idx, &n);
				return JS_NewStringLen(ctx, s, n);
			}
			case LUA_TUSERDATA:   // a stored value, as text (SAMLua::pushStoredText)
			{
				const char* text = (const char*)lua_touserdata(Ls, idx);
				JSValue v = JS_ParseJSON(ctx, text, std::strlen(text), "stored value");
				if ( !JS_IsException(v) ) { return v; }
				JS_FreeValue(ctx, JS_GetException(ctx));
				return JS_UNDEFINED;
			}
			case LUA_TTABLE: break;
			default: return JS_UNDEFINED;
		}
		if ( !lua_checkstack(Ls, 4) ) { return JS_UNDEFINED; }
		if ( const lua_Integer n = (lua_Integer)lua_rawlen(Ls, idx) )
		{
			JSValue a = JS_NewArray(ctx);
			for ( lua_Integer i = 1; i <= n; ++i )
			{
				lua_rawgeti(Ls, idx, i);
				JS_SetPropertyUint32(ctx, a, (std::uint32_t)(i - 1), samJsRead(Ls, -1, ctx));
				lua_pop(Ls, 1);
			}
			return a;
		}
		// In the order of the keys' names: a Lua table has no order of its own, and one that
		// differed from machine to machine would send a script that walks it different ways.
		std::map<std::string, JSValue> fields;
		lua_pushnil(Ls);
		while ( lua_next(Ls, idx) != 0 )
		{
			if ( lua_type(Ls, -2) == LUA_TSTRING ) { fields[lua_tostring(Ls, -2)] = samJsRead(Ls, -1, ctx); }
			else if ( lua_isinteger(Ls, -2) ) { fields[std::to_string((long long)lua_tointeger(Ls, -2))] = samJsRead(Ls, -1, ctx); }
			lua_pop(Ls, 1);
		}
		if ( fields.empty() )
		{
			if ( !lua_getmetatable(Ls, idx) ) { return JS_NewArray(ctx); }   // an object with nothing in it is marked by one
			lua_pop(Ls, 1);
		}
		JSValue o = JS_NewObject(ctx);
		for ( const auto& f : fields ) { JS_SetPropertyStr(ctx, o, f.first.c_str(), f.second); }
		return o;
	}

	struct JsCall { JSContext* ctx; int argc; JSValueConst* argv; const std::string* name; int function; JSValue answer; };
	JsCall* g_call = nullptr;   // the one being answered

	// Give the function its argument as String() writes it: "2.5", "true", "1,2".
	void samJsArgumentAsText(lua_State* Ls, int arg)
	{
		if ( arg > g_call->argc ) { return; }
		if ( lua_isnil(Ls, arg) && *g_call->name != "sam_log" ) { return; }   // nothing was given
		std::size_t n = 0;
		const char* s = JS_ToCStringLen(g_call->ctx, &n, g_call->argv[arg - 1]);
		if ( !s ) { JS_FreeValue(g_call->ctx, JS_GetException(g_call->ctx)); return; }
		if ( lua_gettop(Ls) < arg ) { lua_settop(Ls, arg); }
		lua_pushlstring(Ls, s, n);
		lua_replace(Ls, arg);
		JS_FreeCString(g_call->ctx, s);
	}

	// Inside lua_pcall, because running out of the scripts' memory raises an error at any push.
	int samJsCallInside(lua_State* Ls)
	{
		JsCall& c = *(JsCall*)lua_touserdata(Ls, 1);
		lua_settop(Ls, 0);
		luaL_checkstack(Ls, c.argc + 8, "too many arguments");
		SAMLua::pushFunction(c.function);
		// JavaScript gets back the very element it put in the list, so only its place is drawn.
		const bool picks = c.argc > 1 && *c.name == "sam_random_from_list" && JS_IsArray(c.argv[1]);
		const auto stored = STORED_ARGUMENT.find(*c.name);
		for ( int i = 0; i < c.argc; ++i )
		{
			const char* why = nullptr;
			if ( i == 1 && picks )
			{
				JSValue length = JS_GetPropertyStr(c.ctx, c.argv[1], "length");
				std::uint32_t n = 0;
				JS_ToUint32(c.ctx, &n, length);
				JS_FreeValue(c.ctx, length);
				lua_newtable(Ls);
				for ( std::uint32_t k = 1; k <= n; ++k ) { lua_pushinteger(Ls, k); lua_rawseti(Ls, -2, k); }
			}
			else if ( stored != STORED_ARGUMENT.end() && i == stored->second && !JS_IsUndefined(c.argv[i]) )
			{
				JSValue text = JS_JSONStringify(c.ctx, c.argv[i], JS_UNDEFINED, JS_UNDEFINED);
				if ( JS_IsException(text) )
				{
					lua_pushstring(Ls, ( "the value cannot be stored, so nothing was: " + exceptionToString(c.ctx) ).c_str());
					return lua_error(Ls);
				}
				const char* s = JS_IsUndefined(text) ? nullptr : JS_ToCString(c.ctx, text);
				JS_FreeValue(c.ctx, text);
				if ( !s ) { return luaL_error(Ls, "a function cannot be stored, so nothing was"); }
				SAMLua::pushStoredText(s);
				JS_FreeCString(c.ctx, s);
			}
			else if ( !samJsPush(Ls, c.ctx, c.argv[i], 0, why) ) { return luaL_error(Ls, "argument %d %s", i + 1, why); }
		}
		lua_call(Ls, c.argc, LUA_MULTRET);

		const int answers = lua_gettop(Ls);
		if ( answers == 0 ) { return 0; }
		if ( *c.name == "sam_line_of_sight" && answers == 3 )
		{
			c.answer = JS_NewObject(c.ctx);
			JS_SetPropertyStr(c.ctx, c.answer, "visible", samJsRead(Ls, 1, c.ctx));
			JS_SetPropertyStr(c.ctx, c.answer, "blocked_x", samJsRead(Ls, 2, c.ctx));
			JS_SetPropertyStr(c.ctx, c.answer, "blocked_y", samJsRead(Ls, 3, c.ctx));
		}
		else if ( answers > 1 )
		{
			c.answer = JS_NewArray(c.ctx);
			for ( int i = 1; i <= answers; ++i ) { JS_SetPropertyUint32(c.ctx, c.answer, (std::uint32_t)(i - 1), samJsRead(Ls, i, c.ctx)); }
		}
		else if ( picks && lua_isinteger(Ls, 1) ) { c.answer = JS_GetPropertyUint32(c.ctx, c.argv[1], (std::uint32_t)lua_tointeger(Ls, 1) - 1); }
		else if ( lua_isnil(Ls, 1) && ANSWERS_NULL.count(*c.name) ) { c.answer = JS_NULL; }
		else { c.answer = samJsRead(Ls, 1, c.ctx); }
		return 0;
	}

	// "bad argument #2 to 'sam_x' (string expected, got nil)" as "argument 2: string expected, got nil".
	std::string plainArgumentError(const std::string& e)
	{
		const std::string bad = "bad argument #";
		const std::size_t open = e.find('(');
		if ( e.compare(0, bad.size(), bad) != 0 || open == std::string::npos || e.back() != ')' ) { return e; }
		return "argument " + std::to_string(std::atoi(e.c_str() + bad.size())) + ": " + e.substr(open + 1, e.size() - open - 2);
	}

	JSValue samJsCall(JSContext* ctx, JSValueConst /*this_val*/, int argc, JSValueConst* argv, int function)
	{
		lua_State* Ls = SAMLua::state();
		if ( !Ls || !lua_checkstack(Ls, 4) ) { return JS_UNDEFINED; }
		const std::string& name = SAMLua::functionName(function);
		JsCall call = { ctx, argc, argv, &name, function, JS_UNDEFINED };
		JsCall* const enclosing = g_call;   // a function can fire an event whose handlers call another
		g_call = &call;
		SAMLua::CallerScope caller({ name.c_str(), samJsArgumentAsText });
		lua_pushcfunction(Ls, samJsCallInside);
		lua_pushlightuserdata(Ls, &call);
		const int rc = lua_pcall(Ls, 1, 0, 0);
		g_call = enclosing;
		if ( rc == LUA_OK ) { return call.answer; }

		const char* e = lua_tostring(Ls, -1);
		SAM_ERROR("JS", name + ": " + plainArgumentError(e ? e : "failed"));
		lua_pop(Ls, 1);
		if ( ANSWERS_NULL.count(name) ) { return JS_NULL; }
		const SAMNet::Contract* contract = SAMNet::contractFor(name);
		switch ( contract ? contract->refusal : SAMNet::Refusal::None )
		{
			case SAMNet::Refusal::False: return JS_FALSE;
			case SAMNet::Refusal::Empty: return JS_NewArray(ctx);
			default:                     return JS_UNDEFINED;   // no 0 either: after a mistake it would pass for a reading
		}
	}

	void registerHostApi(JSContext* ctx)
	{
		JSValue g = JS_GetGlobalObject(ctx);
		for ( int i = 0; i < SAMLua::functionCount(); ++i )
		{
			const char* name = SAMLua::functionName(i).c_str();
			JS_SetPropertyStr(ctx, g, name, JS_NewCFunctionMagic(ctx, samJsCall, name, 0, JS_CFUNC_generic_magic, i));
		}
		JS_FreeValue(ctx, g);
	}

	// ---- sandbox construction -------------------------------------------------
	JSContext* newSandboxContext(JSRuntime* rt)
	{
		// JS_NewContext adds ONLY the standard ECMAScript intrinsics (Object/Array/
		// String/Math/JSON/Map/Promise/RegExp/TypedArrays/BigInt/eval/...). It does
		// NOT add quickjs-libc's std/os modules -- those require an explicit
		// js_init_module_std/os call, which we never make and never link. So the
		// sandbox is complete by default: no fs/net/os, no print/console/require.
		// (We use the standard JS_NewContext rather than JS_NewContextRaw + hand-
		// picked intrinsics: same sandbox surface, but the well-trodden teardown
		// path that leaves gc_obj_list empty at JS_FreeRuntime.)
		return JS_NewContext(rt);
	}

	// Run a JS source string in a fresh hardened context; capture its on_event.
	bool loadJSSource(const std::string& source, const std::string& label, const std::string& ns)
	{
		JSContext* ctx = newSandboxContext(g_rt);
		if ( !ctx ) { SAM_ERROR("JS", "failed to create sandbox context for " + label); return false; }
		registerHostApi(ctx);

		g_currentNs = ns; // live during eval so a script may sam_load_data() at startup
		setDeadline(g_cfg.callbackBudgetMs); // bound the top-level eval (kills a top-level infinite loop)
		JSValue res = JS_Eval(ctx, source.c_str(), source.size(), label.c_str(), JS_EVAL_TYPE_GLOBAL);
		clearDeadline();
		g_currentNs.clear();
		if ( JS_IsException(res) )
		{
			SAM_ERROR("JS", "error running '" + label + "': " + exceptionToString(ctx));
			JS_FreeValue(ctx, res);
			JS_FreeContext(ctx);
			return false;
		}
		JS_FreeValue(ctx, res);

		JSValue g = JS_GetGlobalObject(ctx);
		JSValue fn     = JS_GetPropertyStr(ctx, g, "on_event");
		JSValue tickFn = JS_GetPropertyStr(ctx, g, "on_tick"); // v0.7.0
		JS_FreeValue(ctx, g);

		const bool hasEvent = JS_IsFunction(ctx, fn);
		const bool hasTick  = JS_IsFunction(ctx, tickFn);
		if ( !hasEvent ) { JS_FreeValue(ctx, fn);     fn = JS_UNDEFINED; }
		if ( !hasTick )  { JS_FreeValue(ctx, tickFn); tickFn = JS_UNDEFINED; }

		Script sc; sc.ctx = ctx; sc.onEvent = fn; sc.onTick = tickFn; sc.path = label; sc.ns = ns;
		sc.enabled = ( hasEvent || hasTick );
		g_scripts.push_back(sc);

		if ( !sc.enabled )
		{
			// Mirror of the Lua diagnostic: name the mistake. Defining a function after an
			// EVENT name (on_action_pressed, on_hit, ...) registers nothing, because only
			// on_event/on_tick are ever called. See the Lua note for why this trips people.
			std::string strays;
			JSValue gobj = JS_GetGlobalObject(ctx);
			JSPropertyEnum* props = nullptr;
			uint32_t count = 0;
			if ( JS_GetOwnPropertyNames(ctx, &props, &count, gobj, JS_GPN_STRING_MASK | JS_GPN_ENUM_ONLY) == 0 )
			{
				for ( uint32_t i = 0; i < count; ++i )
				{
					const char* n = JS_AtomToCString(ctx, props[i].atom);
					if ( n && strncmp(n, "on_", 3) == 0 && strcmp(n, "on_event") != 0 && strcmp(n, "on_tick") != 0 )
					{
						JSValue v = JS_GetProperty(ctx, gobj, props[i].atom);
						if ( JS_IsFunction(ctx, v) )
						{
							if ( !strays.empty() ) { strays += ", "; }
							strays += std::string(n) + "()";
						}
						JS_FreeValue(ctx, v);
					}
					if ( n ) { JS_FreeCString(ctx, n); }
					JS_FreeAtom(ctx, props[i].atom);
				}
				js_free(ctx, props);
			}
			JS_FreeValue(ctx, gobj);

			if ( !strays.empty() )
			{
				SAM_WARN("JS", "script '" + label + "' defines " + strays + " -- that is an EVENT NAME, not a handler, "
					"so S.A.M never calls it and this script does nothing. S.A.M only calls on_event(event) and "
					"on_tick(event). Write it as: function on_event(event) { if (event.name === \"<the event>\") { ... } }");
			}
			else
			{
				SAM_WARN("JS", "script '" + label + "' defines neither on_event(event) nor on_tick(event) -- no handler registered.");
			}
		}
		else
		{
			std::string handlers = hasEvent ? "on_event" : "";
			if ( hasTick ) { handlers += (handlers.empty() ? "" : " + ") + std::string("on_tick"); }
			SAM_INFO("JS", "Loaded script '" + label + "' (" + handlers + " registered).");
		}
		return true;
	}

	// ---- transpiler (typescript.js under a privileged QuickJS context) --------
	bool ensureTranspiler(const std::string& tsLibPath)
	{
		if ( g_tsCtx ) { return true; }
		std::string tsLib;
		if ( !readFile(tsLibPath, tsLib) )
		{
			SAM_ERROR("JS", "cannot read typescript.js at: " + tsLibPath);
			return false;
		}
		g_tsRt = JS_NewRuntime();
		if ( !g_tsRt ) { SAM_ERROR("JS", "transpile runtime alloc failed"); return false; }
		JS_SetMemoryLimit(g_tsRt, 256u * 1024u * 1024u); // generous but bounded (untrusted .ts input)
		JS_SetMaxStackSize(g_tsRt, 4u * 1024u * 1024u);  // typescript.js recurses deeply
		JS_SetInterruptHandler(g_tsRt, js_interrupt, nullptr);
		g_tsCtx = JS_NewContext(g_tsRt); // full standard context (still no libc/os -- never linked)
		if ( !g_tsCtx )
		{
			// Free the runtime we just allocated, else the next call re-runs
			// JS_NewRuntime() (the g_tsCtx guard above is still null) and leaks it.
			SAM_ERROR("JS", "transpile context alloc failed");
			JS_FreeRuntime(g_tsRt); g_tsRt = nullptr;
			return false;
		}

		setDeadline(g_cfg.transpileBudgetMs);
		JSValue r = JS_Eval(g_tsCtx, tsLib.c_str(), tsLib.size(), "typescript.js", JS_EVAL_TYPE_GLOBAL);
		clearDeadline();
		if ( JS_IsException(r) )
		{
			// Tear down fully: leaving g_tsCtx/g_tsRt set would make the `if (g_tsCtx)`
			// fast-path above wrongly report the (broken) transpiler as ready, so every
			// later transpile() would run against a context where `ts` never attached.
			SAM_ERROR("JS", "failed to load typescript.js: " + exceptionToString(g_tsCtx));
			JS_FreeValue(g_tsCtx, r);
			JS_FreeContext(g_tsCtx); g_tsCtx = nullptr;
			JS_FreeRuntime(g_tsRt);  g_tsRt = nullptr;
			return false;
		}
		JS_FreeValue(g_tsCtx, r);

		JSValue g = JS_GetGlobalObject(g_tsCtx);
		JSValue tsv = JS_GetPropertyStr(g_tsCtx, g, "ts");
		const bool ok = JS_IsObject(tsv);
		JS_FreeValue(g_tsCtx, tsv);
		JS_FreeValue(g_tsCtx, g);
		if ( !ok )
		{
			SAM_ERROR("JS", "typescript.js loaded but global 'ts' is missing (UMD did not attach).");
			JS_FreeContext(g_tsCtx); g_tsCtx = nullptr;
			JS_FreeRuntime(g_tsRt);  g_tsRt = nullptr;
			return false;
		}
		SAM_INFO("JS", "TypeScript compiler loaded under QuickJS (" + std::to_string(tsLib.size() / 1024) + " KB).");
		return true;
	}

	bool transpile(const std::string& src, std::string& out)
	{
		JSValue g = JS_GetGlobalObject(g_tsCtx);
		JS_SetPropertyStr(g_tsCtx, g, "__sam_src", JS_NewStringLen(g_tsCtx, src.data(), src.size()));
		JS_FreeValue(g_tsCtx, g);

		static const char* EXPR =
			"ts.transpileModule(__sam_src, { compilerOptions: { target: ts.ScriptTarget.ES2020, "
			"isolatedModules: true } }).outputText";
		setDeadline(g_cfg.transpileBudgetMs);
		JSValue r = JS_Eval(g_tsCtx, EXPR, std::strlen(EXPR), "<transpile>", JS_EVAL_TYPE_GLOBAL);
		clearDeadline();
		if ( JS_IsException(r) )
		{
			SAM_ERROR("JS", "transpileModule threw: " + exceptionToString(g_tsCtx));
			JS_FreeValue(g_tsCtx, r);
			return false;
		}
		bool ok = false;
		const char* s = JS_ToCString(g_tsCtx, r);
		if ( s ) { out = s; JS_FreeCString(g_tsCtx, s); ok = !out.empty(); }
		JS_FreeValue(g_tsCtx, r);
		return ok;
	}

} // anonymous namespace

// ---------------------------------------------------------------------------
namespace SAMJs
{
	bool init(const SandboxConfig& cfg)
	{
		if ( g_rt ) { SAM_WARN("JS", "init() called twice -- ignoring."); return true; }
		g_cfg = cfg;
		g_rt = JS_NewRuntime();
		if ( !g_rt ) { SAM_ERROR("JS", "JS_NewRuntime failed"); return false; }
		JS_SetMemoryLimit(g_rt, cfg.memoryCapBytes);
		JS_SetMaxStackSize(g_rt, cfg.maxStackBytes);
		JS_SetInterruptHandler(g_rt, js_interrupt, nullptr);
		SAM_INFO("JS", "QuickJS runtime initialized (mem cap "
			+ std::to_string(cfg.memoryCapBytes / (1024u * 1024u)) + "MB, callback budget "
			+ std::to_string(cfg.callbackBudgetMs) + "ms, watchdog on).");
		return true;
	}

	bool loadScriptJS(const std::string& path, const std::string& ns)
	{
		if ( !g_rt ) { SAM_ERROR("JS", "loadScriptJS before init()"); return false; }
		SAMClasses::noteScript(ns, path);
		std::string src;
		if ( !readFile(path, src) ) { SAM_ERROR("JS", "cannot read JS file: " + path); return false; }
		return loadJSSource(src, path, ns);
	}

	bool loadScriptTS(const std::string& path, const std::string& cacheDir, const std::string& tsCompilerJsPath, const std::string& ns)
	{
		if ( !g_rt ) { SAM_ERROR("JS", "loadScriptTS before init()"); return false; }
		SAMClasses::noteScript(ns, path);
		std::string src;
		if ( !readFile(path, src) ) { SAM_ERROR("JS", "cannot read TS file: " + path); return false; }

		const std::string key = hashKey(src);
		const std::string cachePath = cacheDir + "/" + key + ".js";

		std::string js;
		if ( readFile(cachePath, js) )
		{
			SAM_INFO("JS", "TS cache HIT for '" + path + "' -> " + key + ".js");
			return loadJSSource(js, path, ns);
		}

		SAM_INFO("JS", "TS cache miss for '" + path + "' -- transpiling...");
		if ( !ensureTranspiler(tsCompilerJsPath) ) { return false; }
		if ( !transpile(src, js) ) { SAM_ERROR("JS", "TypeScript transpile failed for: " + path); return false; }
		if ( !SAMErrors::writeFileAtomic(cachePath, js) )
		{
			SAM_WARN("JS", "could not write TS cache to " + cachePath + " (continuing without cache).");
		}
		SAM_INFO("JS", "Transpiled '" + path + "' -> " + std::to_string(js.size()) + " bytes JS (cached " + key + ".js).");
		return loadJSSource(js, path, ns);
	}


// Set by the most recent dispatchEvent: did any handler return false? Mirrors the Lua
// runtime's flag so an engine site can ask one question and get both runtimes' answer.
bool g_lastDispatchCancelled = false;

	// A handler raised: say what, then skip this call, or stop the script when it was cut off.
	static void handlerFailed(Script& sc, const std::string& event)
	{
		const std::string error = exceptionToString(sc.ctx);
		SAM_ERROR("JS", event + " error in '" + sc.path + "': " + error);
		const char* killed = g_ranTooLong ? "it ran too long" : error.find("out of memory") != std::string::npos ? "it used too much memory" : nullptr;
		if ( killed ) { sc.enabled = false; SAMProblems::stopped(sc.ns, sc.path, killed); }
		else { SAMProblems::strike(sc.ns, sc.path, event); }
	}

	int dispatchEvent(const Event& ev)
	{
		SAMLua::EventFields enclosing = SAMLua::openFields(ev.ints, ev.strings);
		const int delivered = deliverEvent(ev);
		SAMLua::closeFields(std::move(enclosing));
		return delivered;
	}

	int deliverEvent(const Event& ev)
	{
		// Reset BEFORE the early-out guard below. Doing it after meant a shutdown or a
		// pre-init dispatch left a stale `true` latched: every later veto-capable site
		// (itemPickup, castSpell, useItem) then saw a cancel nobody asked for, in a
		// session with no mods loaded at all.
		g_lastDispatchCancelled = false;

		if ( !g_rt )
		{
			// Expected during the pre-mod menu/char-select carousel (equips fire before
			// mods load). Drop harmlessly; log ONCE at info instead of spamming ERROR.
			static bool warnedBeforeInit = false;
			if ( !warnedBeforeInit )
			{
				warnedBeforeInit = true;
				SAM_INFO("JS", "dispatchEvent('" + ev.name + "') before init() -- ignored (pre-mod menu; suppressing further notices).");
			}
			return 0;
		}
		int delivered = 0;
		g_lastDispatchCancelled = false;
		bool cancelled = false;
		// Preserve the caller's namespace across a possibly RE-ENTRANT dispatch (a script's
		// on_event may call a host API that fires another hook). Restore, don't clear, so an
		// outer script's sam_save_data still resolves its owning mod. See the Lua mirror.
		const std::string savedNs = g_currentNs;
		// A screen function called with no player inside a handler shows to the player this
		// event is about (sam_net.hpp).
		long long evPlayer = -1;
		for ( const auto& kv : ev.ints ) { if ( kv.first == "player" ) { if ( SAMLua::isWhole(kv.second) ) { evPlayer = (long long)kv.second; } break; } }
		SAMNet::ContextPlayerScope evWho(evPlayer);
		for ( auto& sc : g_scripts )
		{
			if ( !sc.enabled || SAMProblems::isOff(sc.path, ev.name) ) { continue; }
			// A script may define only on_tick (no on_event); its onEvent is
			// JS_UNDEFINED. Calling JS_Call on undefined throws a TypeError that the
			// catch below would treat as a script error and permanently disable the
			// script (killing its on_tick too). Skip it here, mirroring the Lua
			// dispatchEvent's `callbackRef == LUA_NOREF` guard.
			if ( JS_IsUndefined(sc.onEvent) ) { continue; }
			JSValue evObj = makeEventObject(sc.ctx, ev);
			JSValue argv[1] = { evObj };
			g_currentNs = sc.ns;
			setDeadline(g_cfg.callbackBudgetMs);
			JSValue ret = JS_Call(sc.ctx, sc.onEvent, JS_UNDEFINED, 1, argv);
			clearDeadline();
			g_currentNs = savedNs;

			// Read back what the handler CHANGED before the object is freed. The event
			// object is an in/out parameter in JS exactly as it is in Lua: assigning to one
			// of the event's own fields proposes a new value to the engine site. Only keys
			// the engine supplied are considered, so a script cannot invent a field name.
			// Both runtimes write into the same store (SAMLua's), and JS dispatch runs after
			// Lua's, so a change made in either language reaches the site.
			if ( !JS_IsException(ret) )
			{
				for ( const auto& kv : ev.ints )
				{
					JSValue f = JS_GetPropertyStr(sc.ctx, evObj, kv.first.c_str());
					double d = 0;
					if ( JS_IsNumber(f) && JS_ToFloat64(sc.ctx, &d, f) == 0 )
					{
						// Record only a real CHANGE. Re-recording an untouched field would let
						// a script that merely reads the event overwrite an earlier script's
						// edit with the value it happened to be handed.
						const double seen = SAMLua::lastEventNumber(kv.first.c_str(), (double)kv.second);
						if ( d != seen ) { SAMLua::recordEventWriteBackNumber(kv.first.c_str(), d); }
					}
					JS_FreeValue(sc.ctx, f);
				}
				for ( const auto& kv : ev.strings )
				{
					JSValue f = JS_GetPropertyStr(sc.ctx, evObj, kv.first.c_str());
					if ( JS_IsString(f) )
					{
						size_t cLen = 0;
						const char* c = JS_ToCStringLen(sc.ctx, &cLen, f);
						if ( c )
						{
							const std::string cs(c, cLen);   // with its length, as the Lua side
							const std::string seen = SAMLua::lastEventString(kv.first.c_str(), kv.second);
							if ( seen != cs ) { SAMLua::recordEventWriteBackString(kv.first.c_str(), cs); }
							JS_FreeCString(sc.ctx, c);
						}
					}
					JS_FreeValue(sc.ctx, f);
				}
			}

			JS_FreeValue(sc.ctx, evObj);
			if ( JS_IsException(ret) )
			{
				handlerFailed(sc, ev.name);
			}
			else
			{
				// A host-API argument conversion (e.g. a throwing valueOf on a passed
				// object) can leave an exception pending even though the callback
				// returned a normal value. Surface + clear it so it neither lingers on
				// the shared runtime nor is silently swallowed.
				JSValue pend = JS_GetException(sc.ctx);
				// JS_GetException returns JS_UNINITIALIZED -- not JS_NULL -- when nothing is
				// pending; QuickJS's own JS_HasException is literally
				// !JS_IsUninitialized(current_exception). Testing for null alone was never
				// true, so this warned on EVERY dispatch of every JS script and printed the
				// sentinel itself as the message ("[uninitialized]"). 1169 lines in a
				// five-minute session, none of them a real error.
				if ( !JS_IsNull(pend) && !JS_IsUninitialized(pend) )
				{
					const char* pc = JS_ToCString(sc.ctx, pend);
					SAM_WARN("JS", "on_event in '" + sc.path + "' left a pending host-API error: "
						+ std::string(pc ? pc : "?"));
					if ( pc ) { JS_FreeCString(sc.ctx, pc); }
				}
				JS_FreeValue(sc.ctx, pend);
				// A handler returning exactly `false` asks the game not to do what it was
				// about to do. Strict check: undefined (no return, what every existing
				// script does) and null must NOT cancel, so this stays compatible.
				if ( JS_IsBool(ret) && !JS_ToBool(sc.ctx, ret) ) { cancelled = true; }
				++delivered;
			}
			JS_FreeValue(sc.ctx, ret);
		}
		SAMLogger::noteHookFired(delivered, ev.name.c_str()); // count + open the GAMEPLAY section on the first hook
		g_lastDispatchCancelled = cancelled;
		// A dispatch that reached NOBODY carries no information -- half a real session's
		// log was "Dispatched 'X' to 0 script(s)". Keep it at DEBUG so it is still there
		// with SAM_DEBUG set when you are working out why a hook is not firing.
		// Routine: counted in the SESSION SUMMARY rather than one line each. See the Lua side.
		SAM_DEBUG("JS", "Dispatched '" + ev.name + "' to " + std::to_string(delivered) + " script(s).");
		return delivered;
	}

	// v0.7.0: fire on_tick(event) for every script defining it, once per game tick
	// (host-only). Silent -- no per-tick log, no hook count -- since this runs ~50x/sec.
	void dispatchTick(long long tickCount)
	{
		if ( !g_rt ) { return; }
		const std::string savedNs = g_currentNs;
		for ( auto& sc : g_scripts )
		{
			if ( !sc.enabled || JS_IsUndefined(sc.onTick) || SAMProblems::isOff(sc.path, "on_tick") ) { continue; }
			JSValue ev = JS_NewObject(sc.ctx);
			JS_SetPropertyStr(sc.ctx, ev, "tick_count", JS_NewInt64(sc.ctx, tickCount));
			JS_SetPropertyStr(sc.ctx, ev, "delta_ticks", JS_NewInt32(sc.ctx, 1));
			JSValue argv[1] = { ev };
			g_currentNs = sc.ns;
			setDeadline(g_cfg.callbackBudgetMs);
			JSValue ret = JS_Call(sc.ctx, sc.onTick, JS_UNDEFINED, 1, argv);
			clearDeadline();
			g_currentNs = savedNs;
			JS_FreeValue(sc.ctx, ev);
			if ( JS_IsException(ret) )
			{
				handlerFailed(sc, "on_tick");
			}
			else
			{
				// Clear any exception a host-API conversion left pending (see
				// dispatchEvent). Silent here -- this runs ~50x/sec.
				JSValue pend = JS_GetException(sc.ctx);
				JS_FreeValue(sc.ctx, pend);
			}
			JS_FreeValue(sc.ctx, ret);
		}
	}

	void releaseTranspiler()
	{
		if ( g_tsCtx ) { JS_FreeContext(g_tsCtx); g_tsCtx = nullptr; }
		if ( g_tsRt )  { JS_FreeRuntime(g_tsRt);  g_tsRt = nullptr; }
	}

	void shutdown()
	{
		for ( auto& sc : g_scripts )
		{
			if ( sc.ctx )
			{
				JS_FreeValue(sc.ctx, sc.onEvent);
				JS_FreeValue(sc.ctx, sc.onTick);
				JS_FreeContext(sc.ctx);
			}
		}
		g_scripts.clear();
		if ( g_tsCtx ) { JS_FreeContext(g_tsCtx); g_tsCtx = nullptr; }
		if ( g_tsRt )  { JS_FreeRuntime(g_tsRt); g_tsRt = nullptr; }
		if ( g_rt )    { JS_FreeRuntime(g_rt);   g_rt = nullptr; }
		SAM_INFO("JS", "runtime shut down.");
	}

	std::size_t scriptCount() { return g_scripts.size(); }
	std::size_t enabledScriptCount()
	{
		std::size_t n = 0;
		for ( const auto& sc : g_scripts ) { if ( sc.enabled ) { ++n; } }
		return n;
	}
	bool isInitialized() { return g_rt != nullptr; }

	bool getGlobalInt(const std::string& name, long long& out)
	{
		for ( auto& sc : g_scripts )
		{
			if ( !sc.ctx ) { continue; }
			JSValue g = JS_GetGlobalObject(sc.ctx);
			JSValue v = JS_GetPropertyStr(sc.ctx, g, name.c_str());
			JS_FreeValue(sc.ctx, g);
			bool got = false;
			if ( JS_IsNumber(v) )
			{
				int64_t i = 0;
				if ( JS_ToInt64(sc.ctx, &i, v) == 0 ) { out = (long long)i; got = true; }
			}
			JS_FreeValue(sc.ctx, v);
			if ( got ) { return true; }
		}
		return false;
	}

	bool getGlobalString(const std::string& name, std::string& out)
	{
		for ( auto& sc : g_scripts )
		{
			if ( !sc.ctx ) { continue; }
			JSValue g = JS_GetGlobalObject(sc.ctx);
			JSValue v = JS_GetPropertyStr(sc.ctx, g, name.c_str());
			JS_FreeValue(sc.ctx, g);
			bool got = false;
			if ( JS_IsString(v) )
			{
				const char* s = JS_ToCString(sc.ctx, v);
				if ( s ) { out = s; JS_FreeCString(sc.ctx, s); got = true; }
			}
			JS_FreeValue(sc.ctx, v);
			if ( got ) { return true; }
		}
		return false;
	}


	bool lastDispatchCancelled() { return g_lastDispatchCancelled; }

} // namespace SAMJs
