/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_monsters.hpp
	Desc: custom monster/enemy support.

	Barony has a FIXED set of creature types (enum Monster, 48 usable species) --
	sprite, model, limbs, and AI are hard-coded, so brand-new types can't be added
	at runtime. What Barony DOES support is per-file VARIANTS of an existing type:
	a data/custom-monsters/<name>.json that overrides that base type's stats,
	equipment, inventory, name, proficiencies, and behaviour flags. Those files are
	read lazily (at spawn time) by MonsterStatCustomManager, and a monster variant
	is only ever loaded if something references its filename -- either another
	monster's follower list, a map-editor placement, or the level spawn table in
	data/monstercurve.json (which vanilla does not ship).

	SAMMonsters bridges a friendly, namespaced monster JSON (monster.schema.json)
	to that raw system. For every monster declared by a mod it:
	  * validates base_type / skills / slots / item names (turning Barony's silent
	    "unknown -> nothing" degradation into an actionable load error),
	  * translates to Barony's raw custom-monster key tree -- always emitting the
	    five sections MonsterStatCustomManager reads UNCONDITIONALLY (stats,
	    misc_stats, proficiencies, equipped_items, inventory_items) so a sparse mod
	    file can never crash the reader,
	  * namespaces the on-disk filename (<ns>_<slug>.json) and rewrites
	    "namespace:monster" follower references to match,
	  * merges every monster's `spawn` block into a single data/monstercurve.json,
	and writes it all into a private prepend-mounted overlay (mirroring sam_patcher)
	so Barony's own lazy reads pick it up. Nothing vanilla is modified; the overlay
	is wiped on every load/unload.

	Game build only (needs PhysFS mounting, Barony's outputdir, and the
	monstertypename[] / ItemTooltips tables). The call in sam_loader.cpp is
	#ifndef EDITOR-guarded and this .cpp is in GAME_SOURCES only.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>
#include <vector>

struct SAMModManifest;  // from sam_workshop.hpp (full type only needed in the .cpp)
class Entity;           // Barony entity.hpp -- the follower helpers take a live monster
class Stat;
class SamValue;        // sam_value.hpp

// Nominal id base for logging/count symmetry with classes (5000) and items
// (5000). The engine keys custom monsters by filename, not a numeric id -- this is
// only used to give each registered monster a stable ordinal in the log.
static const int SAM_MONSTER_ID_BASE = 9000;

class SAMMonsters
{
public:
	// Read + validate + translate every monster JSON declared by every mod (in
	// dependency load order), write the raw custom-monster files and a merged
	// monstercurve.json into the overlay, and prepend-mount it. Fully self-
	// cleaning: unmounts + wipes any previous overlay first. Call from
	// SAMLoader::load() alongside SAMPatcher::applyAll().
	static void applyAll(const std::vector<SAMModManifest>& mods);

	// Unmount + delete the overlay folder (call from SAMLoader::unload()).
	static void clear();

	// Once every mod's items are in: warn about a "ns:item" a monster file names that is none.
	static void checkItems();

	// Mod-declared traits for a monster VARIANT, looked up by the variant's display name.
	// A custom monster is a variant of a vanilla Monster type, so it shares that type and
	// has no id of its own -- the name is the only thing that identifies it at the moment
	// the engine stamps a variant onto a live Stat. Returns 0 for anything unknown, which
	// is every vanilla monster, so the engine's trait check is a no-op without a mod.
	// A declared variant, addressable by its "namespace:slug" id. Traits and bodies are
	// keyed by DISPLAY NAME (which is not unique); this is keyed by the id, which is, and
	// it is what lets a script summon a mod's own monster instead of only a vanilla one.
	struct VariantRef
	{
		std::string variantFile;  // on-disk stem under data/custom-monsters/ (no .json)
		std::string baseType;     // validated base species name
		std::string displayName;  // what the variant calls itself
	};
	// nullptr when the id was never declared, or when no mod is loaded.
	static const VariantRef* variantForId(const std::string& nsColonSlug);

	static unsigned long long traitsForName(const char* variantName);

	// A mod-declared custom BODY for a monster variant. Model IDS, not engine indices:
	// models are appended to the engine table AFTER monster JSON is parsed, and an index is
	// load-order dependent while the id is stable. SAMBodies resolves these lazily at draw.
	//
	// Barony has no skeletal animation -- vanilla creatures animate by swapping whole models
	// (the rat is two models alternating every 10 ticks). So do we: `fly` is a frame list
	// cycled while the creature moves, `attack` is shown while it is swinging.
	struct BodyDef
	{
		std::string model;                 // idle / fallback (required)
		std::vector<std::string> fly;      // movement cycle; empty = never animate
		std::string attack;                // shown while attacking; empty = use idle
		// v2.5 extra states. Each is optional and falls back to `attack`, then `model`.
		//   cast  -- while winding up or releasing a spell (MONSTER_ATTACK's magic poses,
		//            which already cross the wire, so every player sees it)
		//   death -- the corpse poof, carried through the gib path
		// A "hurt" state is NOT offered: it would need a per-entity was-just-hit marker,
		// every monster skill[] slot is already aliased, and a framework-side map would make
		// the flash host-only. Better absent than half-present.
		std::string cast;
		std::string death;
		int frameTicks = 10;               // ticks per fly frame (vanilla rat uses 10)
		// Slide the model relative to the creature's actual position, along its OWN facing.
		// The entity origin is where the engine spawns attacks and measures range from, and
		// on a long creature that origin sits mid-body -- so a dragon appears to bite from
		// its belly. Pushing the model BACKWARD (negative forward) puts its head on the
		// origin, so attacks read as coming from the head.
		double offsetForward = 0.0;        // +forward / -backward, in voxels
		double offsetSide = 0.0;
		double offsetUp = 0.0;
		// Half-extent of the creature's hitbox, in the engine's units (vanilla bat is 2, the
		// devil -- the biggest vanilla boss -- is 20). 0 = leave the base creature's box.
		// This is what you swing at AND what blocks movement, so a value near the model's
		// full size makes a big creature impassable in a corridor.
		int hitbox = 0;
		double yawOffsetDeg = 0.0;         // rotate the model this many degrees about Z, for a
		                                   // .vox authored facing a different way than Barony expects

		// "limb_models": instead of one whole model, the creature's own head, torso, legs and arms,
		// which the game goes on swinging as it does the base creature's (it still shows what it
		// holds and wears on its head and back). Spelt as a race's limb_models are. limb[] is in
		// LIMB_HUMANOID_* order from the torso; bent[] is the right then the left arm while that
		// hand holds something. Empty = that part stays the base creature's.
		std::string head;
		std::string limb[5];
		std::string bent[2];
		bool anyLimb() const
		{
			if ( !head.empty() || !bent[0].empty() || !bent[1].empty() ) { return true; }
			for ( const std::string& l : limb ) { if ( !l.empty() ) { return true; } }
			return false;
		}
	};

	// Whether this monster type is built from the LIMB_HUMANOID_* parts (torso, legs, arms).
	static bool hasHumanoidLimbs(int monsterType);

	// The body declared for a monster VARIANT, by the variant's display name, or nullptr.
	static const BodyDef* bodyForName(const char* variantName);

	// True if ANY loaded mod declared a monster body. The renderer's fast path checks this
	// so a game with no body-declaring mod never touches a monster's Stat while drawing.
	static bool anyBodyDeclared();

	// Log which declared body models resolved to a real .vox and which did not. A monster's
	// body is the one id a modder hand-writes with no editor, so an unresolvable one used to
	// be completely silent. Called once per load, after models are appended.
	static void reportBodyResolution();

	// One trait NAME ("undead") -> its bit, or 0 if the name isn't a trait. Shared by the
	// JSON parser and the script binding so there is a single table: a name accepted in
	// mod JSON is the same name a script may query, and neither can drift from the other.
	static unsigned long long traitBitForName(const char* name);

	// Stats from the most recent applyAll(), for the load summary.
	static int count();          // monster variant files written
	static int declared();       // monster entries declared across all mods
	static int curveLevels();    // distinct levels a spawn curve was written for

	// ---- a follower of a player on another machine ---------------------------------------
	//
	// The ally panel and the follower's nametag are drawn on the LEADER's machine, from a
	// copy the host sends: level, HP and max HP by the engine's 'NPCI'/'NPCU', the name only
	// once, by 'LEAD', when the monster was recruited. So a script that changed a follower's
	// max HP, level or name on the host changed nothing on its owner's screen until the next
	// natural level-up or floor change -- and the name never.
	//
	// syncFollowerSheet sends 'NPCI' (a vanilla packet, so a stock client is fixed too).
	// syncFollowerName uses S.A.M's channel, since vanilla has no rename packet and sending
	// 'LEAD' again would add the follower to the owner's list a second time; a stock owner
	// keeps the old name. Both are host-side, and do nothing for an enemy, for a follower of
	// the host's own player (whose screen reads the real Stat), or outside multiplayer.
	static void syncFollowerSheet(Entity* monster);
	static void syncFollowerName(Entity* monster);

	// ---- how a creature fights (3.16.0) ------------------------------------------------
	//
	// sam_set_monster_tactics: a creature keeps a distance, walks closer from too far, or retreats
	// when hurt, whoever it follows. Barony's attack walk asks tacticalMove once per tick. Kept per
	// creature on the host, where the AI runs; gone with the creature (~Entity) and not saved.
	struct Tactics
	{
		double keep = 0.0;          // tiles: steps back from a target closer than this (0: never)
		double approach = 0.0;      // tiles: walks closer to a target farther than this (0: its weapon's reach)
		double retreatBelow = 0.0;  // part of its health: backs away below this (0: as vanilla)
		bool attacks = true;        // false: never strikes by itself, its script does (sam_monster_attack still works)
		double turn = 0.0;          // the way round an obstacle it took last, and until when it keeps to it
		std::uint32_t turnUntil = 0;
	};
	// opts: nil, or any of { keep_distance, approach_to, retreat_below, attacks }; replaces what was set.
	static bool setTactics(std::uint32_t uid, const SamValue& opts, std::string& why);
	static void forgetTactics(std::uint32_t uid);
	static bool holdsBack(std::uint32_t uid);

	// sam_show_attack: the attack move without the attack, for a player or a creature. A creature winds up
	// first, so Entity::attack asks onlyShown when the blow would land, and that ends it.
	static bool showAttack(Entity* my, const std::string& move, std::string& why);
	static bool onlyShown(Entity* my);

	// What the attack walk does this tick. NONE: vanilla's own rules, which is the answer for every
	// creature no mod named, for one told to wait, and while Barony's own retreat is on (fear, hurt).
	enum class Move { NONE, BACK, HOLD, APPROACH };
	static Move tacticalMove(Entity* my, Stat* myStats, Entity* target, double weaponReach);
	// One step away from a target in direction `tangent`, round an obstacle if it can; with no way out
	// it stays and faces the target.
	static void stepBack(Entity* my, double tangent, double speed);
	static bool retreatsNow(Entity* my, Stat* myStats);

	// A shove from a script (sam_apply_force). Barony walks a creature it knocks back towards its enemy
	// again and never lets it go that way faster than it walks, so a pull that way did nothing.
	static void noteShove(std::uint32_t uid, int ticks);
	static bool shoved(std::uint32_t uid);

	// sam_set_monster_sneaking: enemies see the creature as they see a sneaking player. Asked by
	// Entity::entityLightAfterReductions. Barony clears Stat::sneaking for monsters every tick, so it is
	// kept here, by uid on the host, and is gone with the creature.
	static bool setSneaking(Entity* my, bool on);
	static bool sneaks(std::uint32_t uid);

	// sam_monster_defend: a creature holds its shield up for `forTicks` (0 lowers it) and does not begin
	// an attack meanwhile. False when it cannot; `why` says why.
	static bool raiseShield(Entity* my, long long forTicks, std::string& why);
	static bool holdsShield(std::uint32_t uid);
	// Once a tick from actMonster, before Barony decides whether the shield is up.
	static void holdShield(Entity* my);

	// The order a player gave a follower. Wait and move both end in ALLY_STATE_DEFEND, so which one it
	// was is remembered here; called at the end of Entity::monsterAllySendCommand.
	static void noteOrder(Entity* ally, int command, std::uint32_t target);
	static const char* orderOf(Entity* ally);              // "follow", "wait" or "move"
	static std::uint32_t orderedTarget(Entity* ally);      // what it was told to attack while that is its target, or 0
};
