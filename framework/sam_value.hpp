/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_value.hpp
	Desc: a script value (a number, a text, a table) as plain C++, so that a function taking a
	      table can be written away from the script runtime.

	A function that takes a table reads it with samLuaToValue and hands it on:

	    SamValue spec; std::string err;
	    if ( samLuaToValue(Ls, 2, spec, err) ) { module.doTheThing(spec); }   // spec.str("name", ""), ...

	and one that answers with a table builds a SamValue and gives it to samLuaPushValue. In
	between it is SAMNet's tagged bytes, the form in which arguments also cross the network.

	THE RULES (the wire's, so nothing here is a new limit)

	  * nil, false/true, a whole number, a real, a string, an array, a keyed map.
	  * Nested at most SAMNet::MAX_DEPTH (4) deep, at most 4096 entries a level.
	  * Map keys are text. An integer key (Lua `{ [3] = "x" }`) reads back as "3",
	    as a property name does in JavaScript.
	  * Lookups by key ignore case, like every spec reader in the
	    project: `Name` and `name` are the same key.
	  * A Lua table that is a sequence 1..n arrives as an array, anything else as a
	    map, so `{}` is an empty ARRAY. Readers that want a map accept an empty array as
	    an empty map (see get()).

	No dependency on Barony: only sam_net.hpp's Writer and Reader.

-------------------------------------------------------------------------------*/

#pragma once

#include <initializer_list>
#include <string>
#include <utility>
#include <vector>

class SamValue
{
public:
	enum class Type : unsigned char { Nil, Bool, Int, Num, Str, Arr, Map };

	Type type = Type::Nil;
	bool b = false;
	long long i = 0;
	double n = 0.0;
	std::string s;
	std::vector<SamValue> arr;                              // Type::Arr
	std::vector<std::pair<std::string, SamValue>> map;      // Type::Map, in the order sent

	// ---- building
	static SamValue nil();
	static SamValue boolean(bool v);
	static SamValue integer(long long v);
	static SamValue number(double v);
	static SamValue string(const std::string& v);
	static SamValue array();
	static SamValue object();

	// Add to a map (replacing a key that is already there, ignoring case) or to an array.
	// Both turn a nil value into the container they need, so `SamValue v; v.set(...)` works.
	SamValue& set(const std::string& key, const SamValue& value);
	SamValue& push(const SamValue& value);

	// ---- the wire
	std::string encode() const;
	// False for bytes that are cut short, nested too deep, carry an unknown tag, or have
	// anything left over after the value. `out` is left nil on failure.
	static bool decode(const std::string& bytes, SamValue& out);

	// ---- reading
	bool isNil() const { return type == Type::Nil; }
	bool isNumber() const { return type == Type::Int || type == Type::Num; }
	bool isMap() const { return type == Type::Map || (type == Type::Arr && arr.empty()); }

	// The value under `key` in a map, ignoring case; nullptr for a missing key or when this
	// is not a map. A key that is present with a nil value is returned (it is nil).
	const SamValue* get(const std::string& key) const;

	// Typed reads with a fallback for a missing key, a nil, or a value of the wrong type.
	std::string str(const std::string& key, const std::string& fallback) const;
	long long whole(const std::string& key, long long fallback) const;   // a real truncates
	double real(const std::string& key, double fallback) const;
	bool flag(const std::string& key, bool fallback) const;

	// True when `key` holds a non-nil value that is not `want` (Int and Num both count as a
	// number). Lets a module say "name must be a string" instead of silently using its default.
	bool wrongType(const std::string& key, Type want) const;

	// True when every key is one of `known`. Otherwise `why` names the odd one and lists them, so a
	// misspelt option is said out loud instead of doing nothing.
	bool onlyKeys(std::initializer_list<const char*> known, std::string& why) const;

	// "string", "number", "table", ... as a modder would call it, for messages.
	static const char* typeName(Type t);
};
