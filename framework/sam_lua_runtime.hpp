/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_lua_runtime.hpp
	Desc: sandboxed Lua 5.4 scripting runtime for S.A.M behavior scripts.

	DESIGN CONTRACT (non-negotiable):
	  1. Lua library is vanilla Lua 5.4 (vendored, no vcpkg DLL).
	  2. Lua NEVER receives a raw Entity or Item pointer. Events carry only
	     copied primitives — numeric UIDs, integers, strings. This is what
	     makes the runtime immune to use-after-free from freed game objects.
	  3. Every Lua state is sandboxed: hard memory cap, per-callback
	     instruction budget enforced by a count watchdog, dangerous stdlib
	     functions stripped, and a script error only disables THAT script —
	     it never crashes the host.
	  4. (Integration-time) hooks fire host-authoritative only; this PoC file
	     is engine-agnostic and only knows about the Event struct.

	This header has no dependency on Barony — only the C++ std lib and (in the
	.cpp) the vendored Lua headers and SAMLogger. It is drop-in for the real
	SAM build later.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>
#include <map>
#include <vector>
#include <utility>
#include <cstddef>
#include <cstdint>

// Forward declaration only. This header is deliberately dependency-light -- it must not
// drag the engine in -- and a pointer to an incomplete type is all the resolver exports need.
class Entity;
class Stat;   // batch 4: the combat readers hand one back rather than making JS re-fetch it

class SamValue;

namespace SAMLua
{
	// An event handed from C++ to a Lua script. It is a bag of COPIED primitives
	// only — there is deliberately no way to store an Entity/Item pointer here. When
	// dispatched it becomes a plain Lua table: { name = <name>, <k> = <v>, ... }.
	struct Event
	{
		std::string name; // e.g. "player.on_level_up"
		std::vector<std::pair<std::string, double>>      ints;    // number fields (UIDs, amounts, ...): whole, but for a mod's own events
		std::vector<std::pair<std::string, std::string>> strings; // string fields

		Event& setName(const std::string& n) { name = n; return *this; }
		Event& i(const std::string& key, long long v) { ints.emplace_back(key, (double)v); return *this; }
		Event& n(const std::string& key, double v) { ints.emplace_back(key, v); return *this; }
		Event& s(const std::string& key, const std::string& v) { strings.emplace_back(key, v); return *this; }
	};

	// Sandbox limits — enforced per Lua state and (for the instruction budget)
	// reset per callback invocation.
	struct SandboxConfig
	{
		std::size_t memoryCapBytes   = 10u * 1024u * 1024u; // 10 MB hard allocator cap
		long long   instructionBudget = 500000;             // per-callback instruction budget
		int         watchdogInterval  = 1000;               // count hook fires every N instructions
	};

	// Create the VM and install the sandbox. Returns false on failure (e.g. OOM).
	bool init(const SandboxConfig& cfg = SandboxConfig{});

	// Parse + run a script file, then capture its global on_event function (if
	// any). A top-level infinite loop / error here is caught by the sandbox and
	// the script is simply not enabled — the host is never harmed. Returns true
	// if the script loaded and ran to completion (regardless of whether it
	// defined on_event).
	bool loadScript(const std::string& path, const std::string& modNamespace = "");

	// Call every enabled script's on_event(event) with a fresh Lua table built
	// from `ev`. A script that errors (or blows its instruction/memory budget)
	// is disabled; the others still run. Returns the number of scripts the event
	// was successfully delivered to. For an event nobody reads back; a site that wants
	// an answer uses SamEvent.
	int dispatchEvent(const Event& ev);

	// The fields of ONE event as its handlers left them. Events nest (a handler that deals damage
	// fires another event inside the first), so each has its own: openFields() puts `ev`'s in place
	// and returns the enclosing event's, closeFields() puts those back and returns this one's.
	// Does this fit a script's integer? The game's own events only ever carry whole numbers.
	inline bool isWhole(double v) { return v >= -9.2e18 && v <= 9.2e18 && v == (double)(long long)v; }
	struct EventFields { std::map<std::string, double> numbers; std::map<std::string, std::string> strings; };
	EventFields openFields(const std::vector<std::pair<std::string, double>>& ints,
		const std::vector<std::pair<std::string, std::string>>& strings);
	EventFields closeFields(EventFields enclosing);
	// dispatchEvent without the open and close, for SamEvent, which does both languages in one pair.
	int deliverEvent(const Event& ev);

	// ---- reading back what a handler CHANGED --------------------------------------------
	//
	// The event table is an in/out parameter. A handler that assigns to one of the event's
	// own numeric or string fields is proposing a new value, and the engine site decides
	// whether to honour it:
	//
	//     SamEvent e("player.on_x"); e.i("damage", dmg);
	//     dmg = e.fire() ? (int)e.get("damage", dmg) : 0;
	//
	// Only fields the engine PUT on the event are read back, so a script cannot invent a
	// field and have it mean something. The fallback is returned when the handler left the
	// field alone, made it a non-number, or when no script is loaded -- so a site that adopts
	// this reads exactly as it did before whenever nothing is listening.
	//
	// Both runtimes write into the same store and the JS pass runs after the Lua one, so a
	// value changed in either language is visible here.
	// ---- script-registered entity behaviours ---------------------------------------------
	//
	// Barony runs every entity through a function pointer once per frame. registerBehavior
	// puts a SCRIPT function behind one of those pointers, so a mod can define what a thing
	// does rather than choosing from what the framework exposes.
	//
	// Returns a registry index, or -1. The index -- not the name -- is what an entity carries,
	// so the per-frame path is an array lookup rather than a string compare.
	int  registerBehavior(const std::string& fullName, const std::string& ns, int luaFnRef);
	int  registerBehaviorJs(const std::string& fullName, const std::string& ns, void* jsFn);
	int  behaviorIndexFor(const std::string& fullName);
	// Invoked by the trampoline every frame for one entity. Runs ONLY the owning script.
	void runBehavior(int index, unsigned long long uid);

	// ---- additive per-monster behaviours (sam_attach_behavior) ---------------------
	// A LIVING monster keeps its own actMonster; the script runs after it. The engine
	// calls anyMonsterBehaviours() once per monster per tick, so it must stay trivial.
	extern bool g_anyMonsterBehaviors;
	inline bool anyMonsterBehaviors() { return g_anyMonsterBehaviors; }
	// -1 when nothing is attached to this uid.
	int  monsterBehaviorIndexFor(unsigned long long uid);
	void attachMonsterBehavior(unsigned long long uid, int index);
	void detachMonsterBehavior(unsigned long long uid);
	void clearMonsterBehaviors();
	// Dropped when mods reload, so a behaviour cannot outlive the script that defined it.
	void clearBehaviors();
	// Turn an entity. Shared by both runtimes. `radians` is the same convention
	// sam_get_facing returns and sam_spawn_projectile takes. Returns false for an unknown
	// uid, a player (their facing is theirs), or a non-finite angle.
	bool setEntityFacing(unsigned long long uid, double radians);
	// Turn `uid` to face `targetUid`. Returns false if either is unknown.
	bool lookAt(unsigned long long uid, unsigned long long targetUid);
	// Read an entity's facing, or a negative number if the uid is unknown.
	double entityFacing(unsigned long long uid);
	// One body part of a player or a humanoid creature, as sam_get_limb reports it. Shared by both
	// runtimes so they cannot disagree about which child entity is which part.
	struct LimbInfo
	{
		int sprite = 0;
		std::string model; // the mod model id when the part wears a mod's model, "" for a vanilla one
		bool visible = false;
		double x = 0, y = 0, z = 0, yaw = 0, pitch = 0, roll = 0;
		double focalx = 0, focaly = 0, focalz = 0, scalex = 0, scaley = 0, scalez = 0;
	};
	// False when the owner is unknown, has no humanoid body, has not built that part yet, or the
	// part is not one of the names sam_get_limb takes (that case logs one warning per name).
	bool limbInfo(long long ownerUid, const std::string& part, LimbInfo& out);

	// Shared by both runtimes' sam_spawn_entity. Returns the new uid, or 0.
	unsigned long long spawnScriptedEntity(double tileX, double tileY,
		const std::string& behaviourName, const std::string& modelId, const std::string& ns);

	// Used by the JS runtime to feed the same store, so a value changed in either language
	// is visible to the engine site. The event being delivered NOW; engine sites ask SamEvent.
	void recordEventWriteBackNumber(const char* field, double v);
	void recordEventWriteBackString(const char* field, const std::string& v);

	double      lastEventNumber(const char* field, double fallback);
	std::string lastEventString(const char* field, const std::string& fallback);

	// Did any handler of the LAST dispatchEvent return false, i.e. ask the game not to do
	// what it was about to do? Call this immediately after dispatchEvent at a site that
	// offers the mod a decision. Always false when no script cancels, which is every script
	// written before this existed -- so an engine arm guarded on it is a no-op for them.
	bool lastDispatchCancelled();

	// A short list of valid effect names, for error messages in both runtimes.
	std::string effectNameHint();

	// v0.7.0: call on_tick(event) for every script that defines it, once per game
	// tick (host-authoritative, silent — no per-tick logging). `tickCount` is the
	// current per-game tick.
	void dispatchTick(long long tickCount);

	// v0.7.0 Feature 2 — damage interception. Entity::modHP brackets the
	// on_before_damage dispatch with beforeDamageBegin/End; scripts rewrite the
	// incoming value via beforeDamageModify (sam_modify_damage). One shared latch is
	// used by both runtimes and the engine, so these live on SAMLua.
	void beforeDamageBegin(int player, long long damage);
	void beforeDamageModify(int player, long long newValue);
	long long beforeDamageEnd();
	bool beforeDamageActive();

	// The same idea for MONSTER damage. A separate latch rather than reusing the player one:
	// that is keyed on a player INDEX (0..3) and a monster would have to be identified by
	// uid, which is a Uint32 and does not fit that key safely. Only one monster is ever mid
	// -dispatch at a time, so this latch needs no key at all.
	void beforeMonsterDamageBegin(long long damage);
	void beforeMonsterDamageModify(long long newValue);
	long long beforeMonsterDamageEnd();
	bool beforeMonsterDamageActive();

	// GENERIC value-rewrite latch. The two damage latches above are one-offs from before
	// this existed; every hook added from here uses this instead, so a new "let a script
	// rewrite this number" costs ~6 lines at the engine site and no new binding.
	//
	// The engine brackets a dispatch with begin()/end() and a script rewrites the number
	// with sam_modify_value(). Only ONE may be open at a time: a nested begin() is refused
	// and warns, so a hook fired from inside another hook's handler cannot overwrite the
	// outer hook's value. hookValueName() reports which one is open, for error messages.
	void hookValueBegin(const char* hookName, long long value);
	void hookValueModify(long long newValue);
	long long hookValueEnd();
	bool hookValueActive();
	const char* hookValueName();

	// v0.7.0 Feature 3 — input hooks. pollInput() is called once per game tick (host +
	// gameplay) to fire on_key_pressed / on_key_released on key-state transitions;
	// isKeyHeld backs sam_is_key_held. Supported keys: A-Z, 0-9, F1-F12.
	void pollInput();
	bool isKeyHeld(const std::string& name);

	// Bound-ACTION hooks. Unlike pollInput above (which reads raw SDL keycodes and so
	// ignores the player's keybinds entirely), these read Barony's own named actions —
	// "Attack", "Defend", "Use" — so a script reacting to "Use" automatically follows
	// whatever the player rebound it to, and can never collide with a binding because it
	// claims none of its own. Mouse buttons work here; the raw-key path can't see them.
	//
	// STRICTLY READ-ONLY: we only ever call the const Input::binary()/binding(). The
	// consume* calls are non-const and are what would starve vanilla's own readers
	// (blocking, attacking, the hotbar), so they must never appear in this framework.
	//
	// pollActions() is called on EVERY machine (input only exists locally — Input::inputs[]
	// holds live data for local players only). The host and singleplayer fire the hooks for
	// every local seat, each with its own edges and binding (SAMMpInput::pollLocalActions). A
	// client does nothing here: its buttons reach the host on SAMNet's ordered channel
	// (SAMMpInput), so the hooks fire host-side, where host-only APIs like sam_cast_spell work.
	void pollActions();
	// Fire on_action_pressed/on_action_released for a player. Now called only for an OLDER S.A.M
	// client's 'SAMA' packet (SAMMpInput::onLegacyAction); the host's own seats fire from
	// SAMMpInput::pollLocalActions.
	void dispatchAction(int player, int actionIndex, bool pressed);

	// ---- v2.4 toolkit: shared between the two runtimes -----------------------------
	// These live here rather than being duplicated per runtime so Lua and JS cannot drift.
	// randomDraw in particular MUST be shared: two runtimes with their own counters would
	// return different numbers for the same stream name, which is the exact desync the
	// deterministic stream exists to prevent.
	long long randomDraw(const std::string& ns, const std::string& stream, long long lo, long long hi);
	int lobbyFlag(const std::string& name, bool& ok);   // ok=false for an unknown name
	const char* lobbyFlagNames();
	std::string modDataDir(const std::string& ns);      // dir holding this ns's save_data
	// The entity resolver every WRITER goes through: refuses a client, a shared sentinel uid
	// (0/-2/-3/-4, which dozens of gibs and sparks hold at once) and a limb (rewritten from its
	// owner every frame). Shared so the two runtimes cannot drift apart, which is how six other
	// resolvers in this project did.
	Entity* resolveWritableEntity(long long uid, const char* who);
	// A named entity flag -> its index in Entity::flags, or -1 (already warned) for an unknown
	// name or, when forWrite, for a flag the engine or another function owns. Shared so both
	// runtimes accept exactly the same names and give exactly the same reasons.
	int resolveEntityFlag(const char* name, bool forWrite, const char* who);
	// Is this one of OUR companions? Its act function rewrites z every tick, so sam_set_elevation
	// has to refuse it for the same reason it refuses players and monsters. Tested by behaviour
	// pointer, never by the skill[19] marker, which is a general vanilla slot.
	bool isCompanionEntity(const Entity* e);
	// The shove itself. Shared because WHERE a shove goes differs by target -- a player takes it
	// as monsterKnockbackVelocity, a monster as a real vel_x/vel_y with a separate recovery rate,
	// and both discard it entirely without EFF_KNOCKBACK first. Not knowledge worth two copies of.
	bool applyForceTo(Entity* e, double force, double angle, int ticks);
	// Damage immunity a script declared (sam_set_damage_immune). isDamageImmune is called from
	// Entity::modHP and answers false instantly when no mod has asked for anything.
	// clearDamageImmune runs on every floor change and on a new run, and clears the pending-removal
	// queue with it. Entity uids are NOT per-level -- the counter runs for the whole game -- but
	// the engine rolls it back for throwaway particles, so a remembered uid can come to name
	// something else. Clearing on each boundary bounds how long a stale entry can do damage.
	bool isDamageImmune(unsigned int uid);
	void setDamageImmune(unsigned int uid, bool on);
	void clearDamageImmune();
	// Carry out entity removals a script asked for. Called once per frame from the main loop,
	// beside SAMItems::drainDestroyQueue, for the same reason: by then no engine hook is on the
	// stack holding a pointer we are about to free.
	void drainRemoveQueue();
	// Ask for an entity to be removed on the next frame. Shared with the JS runtime so there is
	// ONE queue and one drain, not two that can disagree about ordering.
	bool queueRemoveEntity(unsigned int uid, const char* who);
	// sam_make_follower, for both runtimes. `leader` is a player index (0..MAXPLAYERS-1) or the
	// uid of a player's entity. Shared because "who may be recruited, and how many" is one decision:
	// two copies would drift, and the refusals are the part a script author has to be able to trust.
	bool recruitFollower(long long leader, long long monsterUid, const char* who);
	Entity* resolveReadableEntity(long long uid, const char* who);
	// ---- batch 4, combat ----------------------------------------------------------------
	// The combat readers' resolver: an entity that HAS a Stat. Shared because "what counts as a
	// creature" is one decision, and getting it wrong is silent -- Entity::getStats() answers
	// nullptr for everything except a monster, a player and a player's limb, and Entity::getHP()
	// then answers 0 rather than -1, so a reader that skipped the check would report a door at
	// zero health rather than saying a door has none.
	Entity* resolveCombatant(long long uid, Stat** outStats);
	// The writer's twin: refuses a client, a sentinel uid and a limb first, then says out loud
	// that this uid has no health to change.
	Entity* resolveCombatantWritable(long long uid, const char* who, Stat** outStats);
	// Damage from a script. With a player (0..) it is that player's hit: the creature turns on them, their
	// enemy bar shows it, a kill is theirs with its XP, and doors, chests, furniture and other
	// breakable things break. -1: nobody's, and only a creature is hurt. False when nothing was hit.
	bool dealDamage(Entity* e, int damage, int player);
	// The optional player argument of the two damage functions: false, said in the log, for a bad one.
	bool damagePlayerOk(int player, const char* who);
	// A damage-type name -> its DamageTableType value. Shared so both runtimes accept exactly
	// the same seven words and refuse an eighth with the same sentence.
	bool damageTypeFromName(const char* name, const char* who, int* out);
	// The reader's resolver: nullptr for a shared sentinel uid (0, -2, -3, -4), and SILENT about
	// it, because 0 is the value this API itself returns for "no entity".
	Entity* resolveEntityQuiet(long long uid);
	// The mod-data key codec, shared so both runtimes cannot disagree about what file a key
	// maps to. Percent-encoded, one-to-one, decodable -- see samEncodeKey in the .cpp for why
	// the old lossy '_' substitution both hid keys from sam_list_data_keys and let two keys
	// destroy each other.
	// Rename a data file an older build wrote under the previous key-to-filename scheme, so a mod
	// that saved "high.score" on 2.6.1 can still read it back. Shared, so the JS runtime -- which
	// builds the same path from its own copy of the code -- cannot forget to do it.
	void migrateLegacyDataFile(const std::string& dir, const std::string& key);
	// Resolve a bare asset id ("ship", not "mymod:ship") in a NAMED namespace. The JS runtime keeps
	// its own current-namespace global, so it has to say whose id this is; without that its mods
	// never got the bare-id fallback at all, and a JS handler fired from a Lua event resolved its
	// id inside the Lua mod's namespace.
	int resolveModelAssetIn(const std::string& id, const std::string& ns);
	int resolveSoundAssetIn(const std::string& id, const std::string& ns);
	std::string encodeDataKey(const std::string& key);
	std::string decodeDataKey(const std::string& fileStem);

	// Clears every named RNG stream's draw counter. MUST run when a run starts, or two
	// machines that have been running for different lengths of time draw different numbers
	// from the same stream and the determinism guarantee is a lie.
	void resetRandomStreams();

	// ---- mod-defined networking (SAMNet::Op::Packet) -------------------------------
	// One generic envelope so a mod can send its own data between host and clients.
	// Bounded to a single datagram: NET_PACKET_SIZE is 512, and the 4-byte id, the sender
	// index and the tag length take 6 of it. Oversize is REFUSED, never truncated.
	static const size_t SAM_PACKET_MAX_TAG = 32;
	static const size_t SAM_PACKET_MAX_PAYLOAD = 400;

	// Send a mod packet. On the host, target is a player index or -1 for all clients;
	// on a client the target is ignored and it always goes to the host.
	bool sendModPacket(int target, const std::string& tag, const std::string& payload);

	// Deliver a received mod packet to every script as an "on_packet" event.
	// Called when one arrives, on both sides. Dispatches to JS too.
	void dispatchModPacket(int fromPlayer, const std::string& tag, const std::string& payload);
	// Wire format for 'SAMA' — index into the action table. Returns "" if out of range.
	const char* actionNameForIndex(int index);
	// Backs sam_is_action_held / sam_get_action_binding.
	bool isActionHeld(int player, const std::string& action);
	const char* actionBinding(int player, const std::string& action);

	// Per-player move-speed multiplier (sam_set_move_speed / sam_get_move_speed).
	//
	// Movement is computed by the machine that OWNS the player, so a host-set multiplier
	// for a remote player has to travel to that client's exe or it does nothing at all.
	// setMoveSpeedMult is host-only and reaches every S.A.M client on SAMNet's ordered channel
	// (SAMRules::syncMoveSpeed; net.cpp still accepts an older host's 'SAMS'); applyMoveSpeedMult is
	// the receive side (it stores without re-sending, so there is no echo).
	//
	// Range is [0.1, 3.0]. The ceiling is not a safety limit: the engine already clamps
	// final velocity magnitude to 5.0 unconditionally (actplayer.cpp ~4809), so a
	// multiplier physically cannot carry a player past a speed vanilla itself allows.
	// 3.0 is where the useful range ends — a max-speed character's terminal velocity is
	// ~1.75, so the engine's clamp starts swallowing the difference around 2.8x, while a
	// slow or heavily-laden character still gains the full amount.
	double getMoveSpeedMult(int player);
	void setMoveSpeedMult(int player, double mult);
	void applyMoveSpeedMult(int player, double mult);
	// Drop every multiplier back to 1.0 (call on a new game, so a prior run's speed
	// effects don't leak into the next). Safe before init.
	void resetMoveSpeed();

	// Resolve a status-effect name to its engine id, or -1 if there's no such effect.
	// Accepts any of the engine's named effects ("PARALYZED", "STUNNED", ...), plus a
	// custom slot as a raw number ("135") or "CUSTOM:135".
	//
	// Lives here so the JS runtime shares it instead of keeping a second table. The two
	// WERE separate copies, and they drifted to the same wrong place: 14 names out of the
	// engine's 135, so most real effects were unreachable from either language.
	int effectIdFromName(const char* name);
	std::string effectNameFromId(int id); // reverse: id -> canonical name ("CUSTOM:<id>" for 135..)

	// ---- scripted stat writes: making them real on the client -------------------
	//
	// A raw write to stats[player] only exists on the host. Vanilla never factored its
	// stat-sync packet out — entity.cpp hand-inlines the same 21 bytes at five sites — so
	// there is no engine helper to call and S.A.M has to carry its own. These live here,
	// rather than once per runtime, precisely so the Lua and JS paths cannot drift apart.
	// Both are host-only and no-op for local/splitscreen players, who read stats[] direct.
	void flushStatToClient(int player);   // ATTR: STR/DEX/CON/INT/PER/CHR/EXP/LVL/HP/MAXHP/MP/MAXMP
	void flushGoldToClient(int player);   // GOLD rides its own packet; ATTR has no field for it

	// Bounds a scripted stat write must respect to survive the wire. These are protocol
	// limits, not design choices — see the definitions in the .cpp for why.
	//   STAT_WIRE_MAX: MAXHP/MAXMP go over ATTR as Sint16, so >32767 desyncs permanently.
	//   ATTR_WIRE_MIN: attributes get one byte, and the stock receiver's decode hack reads
	//                  raw 128..248 as positive — so only -7..-1 survive as negatives.
	constexpr int STAT_WIRE_MAX = 32767;
	constexpr int ATTR_WIRE_MIN = -7;

	// v0.7.0 Feature 4 — per-monster scratch data (JSON-string values), shared with the
	// JS runtime through these accessors. Cleared on shutdown.
	void monsterDataSet(unsigned uid, const std::string& key, const std::string& jsonValue);
	std::string monsterDataGet(unsigned uid, const std::string& key);
	void monsterDataClear();

	// v1.2.9 — per-player scratch data (cooldowns/flags/stacks), shared with the JS runtime.
	// In-memory, per session, cleared on new game/shutdown.
	void playerDataSet(int player, const std::string& key, const std::string& jsonValue);
	std::string playerDataGet(int player, const std::string& key);
	void playerDataClear();

	// Advance + fire any due per-script timers (Part 4). Call once per game tick,
	// host-authoritative only.
	void tickTimers();

	// Drop all pending timers (call on a new game so a prior run's timers don't leak
	// into the next). Safe before init.
	void resetTimers();

	// Part 5 session kill counter (Barony has no per-player one). noteKill is called
	// from the on_kill hook; resetKills on a new game; getKills backs sam_get_kills.
	void noteKill(int player);
	long long getKills(int player);
	void resetKills();

	// v1.4.0 — floating "companion" entity (a JoJo-style Stand / familiar). A decorative
	// follower that renders a registered custom .vox model, trails its owner player a short
	// distance behind with a gentle hover, and thrusts forward on demand (the punch motion).
	// Backs sam_spawn_companion / sam_companion_punch and lives here (rather than once per
	// runtime) so the Lua and JS paths share ONE behavior pointer and cannot drift.
	//
	// Host-authoritative: only the host runs entity behaviors, and it moves the companion
	// every frame so its position replicates to clients like any mover. All calls no-op
	// (return 0/false) off-host, on an invalid player, for an unregistered model, or in the
	// standalone sandbox that has no engine linked. A companion adds a brand-new behavior
	// function and touches no vanilla code path — pure no-op unless a mod spawns one.
	//   spawnCompanion(player 0..3, "ns:model", scale>0) -> new entity uid, or 0 on failure.
	//   companionPunch(uid) -> false unless uid is a live companion; else starts a thrust.
	// assetNs: whose bare model id ("ship", not "mymod:ship") this is. Defaults to empty,
	// meaning "the Lua runtime's current mod" -- which is right for every Lua caller and
	// WRONG for a JavaScript one, because that runtime keeps a separate current-namespace
	// global. Without it a JS mod never got the bare-id fallback at all, and a JS handler
	// fired from a Lua event resolved its own id inside the firing Lua mod's namespace.
	unsigned long long spawnCompanion(int player, const std::string& modelId, double scale,
		const std::string& assetNs = std::string());
	bool companionPunch(unsigned long long uid);

	// v1.4.0 — sam_get_facing(player) reader. Returns the player's facing yaw in radians,
	// wrapped to [0, 2*PI): 0 = +x (east), increasing toward +y (so the forward unit vector
	// is (cos yaw, sin yaw)). Returns a negative sentinel for an invalid/absent player.
	// Host-authoritative for remote players; a client always sees its own facing correctly.
	double getFacing(int player);

	// v1.6.0 — "impact frame" juice: sam_screen_flash / sam_camera_shake / sam_hitstop.
	// These let a script punctuate a moment (classically player.on_block — a shield block)
	// with the anime "impact frame" look: a full-screen colour flash that fades, a camera
	// shake, and a brief freeze-frame. The state lives here (not per runtime) so the Lua and
	// JS paths drive ONE set of per-player values and cannot drift, and the engine's draw /
	// camera / logic loops read it every frame.
	//
	// Inert until a script triggers it — this is the whole no-op guarantee. No active flash
	// draws nothing; no shake leaves cameravars untouched; no hitstop and the entity-freeze
	// condition is byte-identical to vanilla. All three are also cleared on a new game.
	//
	// Owner-machine model, exactly like move-speed: the flash is drawn by the machine the
	// player lives on (in singleplayer/splitscreen every player is local, so it just works;
	// the host forwards a remote client's shake over the existing 'SHAK' packet). Hitstop is
	// singleplayer-only — freezing host logic in a netgame would desync clients.
	//   triggerScreenFlash: r/g/b 0..255, intensity 0..1 (peak opacity), durationMs the fade.
	//                       style 0 = plain colour fill (sam_screen_flash); style 1 = manga
	//                       "impact burst" (sam_impact_frame): the colour pop PLUS radial
	//                       speed lines converging on screen centre PLUS a bright core flare.
	//                       `lines` is the speed-line count for style 1 (ignored for style 0).
	//   screenFlashState:   engine draw reads once per frame per local player; true + current
	//                       rgba (0..255) + style + line count + progress (0..1 through the
	//                       fade, for animating the burst) while active, false when idle.
	//   triggerCameraShake: magnitude ~1..20 (mapped to Barony's shakex/shakey impulses).
	//   triggerHitstop:     freeze non-player entity logic for durationMs (capped; SINGLE only).
	//   hitstopActive:      the engine logic loop ORs this into its freeze condition.
	//   resetImpact:        drop all impact state (call on a new game).
	void triggerScreenFlash(int player, int r, int g, int b, double intensity, int durationMs, int style, int lines);
	bool screenFlashState(int player, int& r, int& g, int& b, int& alpha, int& style, int& lines, double& progress);
	void triggerCameraShake(int player, double magnitude);
	void triggerHitstop(int durationMs);
	bool hitstopActive();
	void resetImpact();

	// v1.11.0 -- a mod panel was clicked. Called from the ONE C callback every S.A.M button
	// shares (sam_ui.cpp), because Button::setCallback takes a bare function pointer with no
	// user data. Dispatches ui.on_click to Lua and JS alike, so a panel behaves the same in
	// either runtime.
	// `value` is the payload the event carries in .value: the clicked row's id for
	// ui.on_select, the committed text for ui.on_submit, empty for ui.on_click.
	void dispatchUiEvent(const std::string& eventName, const std::string& ns,
		const std::string& panel, const std::string& widget, const std::string& value);

	// v1.11.0 -- custom projectiles. The only thing a script could previously launch was a
	// fixed vanilla spell, which ruled out ranged attack patterns, telegraphed boss volleys,
	// weapons that fire anything but an arrow, and traps.
	//   owner: player index that fired it, or -1 for an unowned shot
	//   angle: radians, same convention as sam_get_facing
	//   speed: world pixels per tick (a vanilla arrow is around 8)
	// Returns the projectile's uid, or 0 on failure. Host only.
	// assetNs: whose bare model id ("ship", not "mymod:ship") this is. Defaults to empty,
	// meaning "the Lua runtime's current mod" -- which is right for every Lua caller and
	// WRONG for a JavaScript one, because that runtime keeps a separate current-namespace
	// global. Without it a JS mod never got the bare-id fallback at all, and a JS handler
	// fired from a Lua event resolved its own id inside the firing Lua mod's namespace.
	unsigned long long spawnProjectile(int owner, double tileX, double tileY, double angle,
		double speed, int damage, int lifetimeTicks, const std::string& modelId,
		const std::string& assetNs = std::string(), const SamValue* opts = nullptr);
	// Change a shot in the air. False, with why, for a uid that is not one or a bad table.
	bool setProjectile(unsigned long long uid, const SamValue& opts, std::string& why);

	// Fired by the projectile behavior on contact, to Lua and JS alike. fliesOn: it bounced,
	// went through or turned back rather than stopping.
	void dispatchProjectileHit(unsigned long long projectile, unsigned long long target,
		int x, int y, int damage, bool fliesOn = false);

	// Tear down the VM and release all script references.
	void shutdown();

	// ---- introspection (for tests / diagnostics) -------------------------------
	std::size_t scriptCount();          // total scripts loaded
	std::size_t enabledScriptCount();   // scripts still enabled (not disabled by an error)
	std::size_t memoryUsedBytes();      // current Lua allocation
	std::size_t memoryPeakBytes();      // high-water mark
	bool isInitialized();

	// Read back a global set by a script — used by the test harness to confirm a
	// script actually observed an event. Safe: only copies primitives out.
	bool getGlobalInt(const std::string& name, long long& out);
	bool getGlobalString(const std::string& name, std::string& out);

} // namespace SAMLua
