/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_classes.cpp
	Desc: implementation of the custom class registry + application.

	Two halves:
	  * Registry/parsing (loadFromManifest/clear/getClass/count) -- decoupled
	    from Barony; compiled into both the game and the editor.
	  * Application (applyStats/applyLoadout/applySpells) -- touches Barony
	    internals; compiled only into the game (#ifndef EDITOR).

-------------------------------------------------------------------------------*/

// Barony headers pull in <windows.h>; stop it defining min()/max() macros that
// would break nlohmann/std. Must come before any include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_classes.hpp"
#include "sam_workshop.hpp"
#include "sam_items.hpp"     // SAMItems::itemIdForIdString (custom-item validation)
#include "sam_models.hpp"    // SAMModels::modelIndexForId (resolve a class appearance head)
#include "sam_logger.hpp"
#include "sam_errors.hpp"
#include "nlohmann/json.hpp"

#include <fstream>
#include <sstream>
#include <map>
#include <set>
#include <cstdint>

#ifndef EDITOR
#include "main.hpp"          // MAXPLAYERS, CLIENT, multiplayer
#include "game.hpp"          // client_classes, intro
#include "stat.hpp"          // Stat, PRO_* constants
#include "items.hpp"         // ItemType, Status, newItem, itemPickup, useItem
#include "player.hpp"        // players[], hotbar, NUM_HOTBAR_SLOTS
#include "net.hpp"
#include "mod_tools.hpp"     // ItemTooltips (itemNameStringToItemID, spellItems)
#include "magic/magic.hpp"   // addSpell
#include "sam_spells.hpp"    // SAMSpells::getSpellByName (custom starting spells)
#include "monster.hpp"       // Monster enum (samRaceKey maps the drawn body to a race key)
#include "sam_races.hpp"     // noteClassHeadSprite: a class head has to tell the engine which body it belongs to
#include <cctype>
#include <cstdlib>           // free
#include <system_error>
#include <filesystem>
#endif

using nlohmann::json;

static const char* MOD = "CLASSES";

/*-------------------------------------------------------------------------------
	Registry storage (game-decoupled)
-------------------------------------------------------------------------------*/
static std::map<int, SAMClassDef> s_registry;
static int s_nextClassId = SAM_CLASS_ID_BASE;

// v0.7.0 Feature 5 overlays (game-decoupled storage -- reverted in clear()). Keyed by
// classnum so vanilla (0..25) and custom (>=1000) share one path.
static std::map<int, SAMClassStatPatch> s_classPatches;
static std::map<int, std::set<int>> s_classPassives;

// Hotbar pins a class asked for (player -> [{slot, item uid}]), recorded as applyLoadout
// grants them. Barony's own ClassHotbarConfig_t::assignHotbarSlots() runs a few frames
// LATER and zeroes every hotbar slot, so the pins have to be re-applied after it -- see
// reapplyHotbarPins(), called at the end of assignHotbarSlots.
// uint32_t rather than SDL's Uint32: this declaration is at file scope, but Uint32 only
// arrives with main.hpp, which is included under #ifndef EDITOR below. The editor build
// therefore failed to compile this file at all. The two types are the same width and
// the same type on every platform we build for, so nothing else changes.
static std::map<int, std::vector<std::pair<int, uint32_t>>> s_hotbarPins;
// (3.15.0) The same for a custom race's own starting_items, kept apart because their freshness
// follows the race, not the class: applyRaceLoadout rebuilds them for every character of a custom race.
static std::map<int, std::vector<std::pair<int, uint32_t>>> s_racePins;

static bool readWholeFile(const std::string& path, std::string& out)
{
	std::ifstream f(path.c_str(), std::ios::binary);
	if ( !f.is_open() )
	{
		return false;
	}
	std::ostringstream ss;
	ss << f.rdbuf();
	out = ss.str();
	return true;
}

static std::string joinPath(const std::string& dir, const std::string& file)
{
	if ( dir.empty() )
	{
		return file;
	}
	const char back = dir.back();
	return (back == '/' || back == '\\') ? (dir + file) : (dir + "/" + file);
}

// Normalize backslashes to forward slashes. SDL_image's IMG_Load accepts '/' on
// every platform; keeping one separator style also makes log lines readable and
// avoids any confusion when the path is later handed to the UI Image loader.
static std::string toForwardSlashes(std::string s)
{
	for ( char& c : s )
	{
		if ( c == '\\' )
		{
			c = '/';
		}
	}
	return s;
}

static bool fileExists(const std::string& path)
{
	std::ifstream f(path.c_str(), std::ios::binary);
	return f.is_open();
}

// The keys appearance.races accepts. Must stay in step with samRaceKey below, which is
// what the draw-time lookup is matched against; "default" is the catch-all entry.
static bool isKnownAppearanceRace(const std::string& key)
{
	static const std::set<std::string> kNames = {
		"default", "HUMAN", "SKELETON", "VAMPIRE", "SUCCUBUS", "GOATMAN", "AUTOMATON",
		"INCUBUS", "GOBLIN", "INSECTOID", "RAT", "TROLL", "SPIDER", "IMP", "GNOME",
		"GREMLIN", "DRYAD", "MYCONID", "SALAMANDER",
	};
	return kNames.count(key) > 0;
}

/*-------------------------------------------------------------------------------
	SAMClasses::loadFromManifest
-------------------------------------------------------------------------------*/
#ifndef EDITOR
// Game-only: validate a parsed class's enum-name references (item types, skills,
// spells, statuses, stat rolls) against the real game data, emitting rich
// "did you mean?" diagnostics. Defined below, near the other game helpers.
static void validateClassSemantics(const SAMClassDef& def, const std::string& fileLabel);
#endif

void SAMClasses::loadFromManifest(const SAMModManifest& manifest)
{
	// The number-one reason a modder's class never appears: mod.json has no "classes"
	// array, or an empty one, or it simply does not list the file. Nothing in the framework
	// ever looked at what was actually on disk, so a folder of perfectly good class JSON was
	// invisible and completely silent -- the load summary just said "0 classes" and a new
	// modder has no reason to read that as an error.
	//
	// So when a mod declares no classes, look in its classes/ folder and say what we found.
	// Omitting the array is legitimate (plenty of mods ship no classes at all), which is why
	// this only speaks up when there are real files being ignored.
#ifndef EDITOR
	if ( manifest.classes.empty() )
	{
		std::error_code ec;
		std::vector<std::string> found;
		const std::string dir = joinPath(manifest.modPath, "classes");
		for ( const auto& entry : std::filesystem::directory_iterator(dir, ec) )
		{
			if ( ec ) { break; }
			std::error_code ec2;
			if ( entry.is_regular_file(ec2) && entry.path().extension() == ".json" )
			{
				found.push_back("classes/" + entry.path().filename().string());
			}
		}
		if ( !found.empty() )
		{
			std::string list;
			for ( const std::string& f : found )
			{
				if ( !list.empty() ) { list += ", "; }
				list += "\"" + f + "\"";
			}
			SAM_WARN(MOD, "Mod [" + manifest.ns + "] declares no classes in mod.json, but "
				+ std::to_string(found.size()) + " class file(s) exist on disk and are being IGNORED.");
			SAM_WARN(MOD, "  fix:      add them to mod.json ->  \"classes\": [" + list + "]");
			SAM_WARN(MOD, "  -> until then these classes will NOT appear in character select.");
		}
	}
#endif

	for ( const std::string& relPath : manifest.classes )
	{
		const std::string path = joinPath(manifest.modPath, relPath);
		const std::string fileLabel = SAMErrors::displayFile(manifest.ns, relPath);
		std::string text;
		if ( !readWholeFile(path, text) )
		{
			SAM_ERROR(MOD, "Class file not found: " + path + " (declared by [" + manifest.ns + "]) -- class not loaded.");
			continue;
		}

		json j;
		try
		{
			j = json::parse(text);
		}
		catch ( const json::parse_error& e )
		{
			SAMErrors::reportSyntax(MOD, fileLabel, text, e.what(), e.byte, "class not loaded.");
			continue;
		}
		if ( !j.is_object() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "(root)", "", "not a JSON object",
				"a JSON object: { ... }", "wrap the file contents in { }", "class not loaded.");
			continue;
		}

		// Small typed accessors that never throw.
		auto getStr = [&](const json& o, const char* k) -> std::string {
			auto it = o.find(k);
			return (it != o.end() && it->is_string()) ? it->get<std::string>() : std::string();
		};
		auto getInt = [&](const json& o, const char* k, int dv) -> int {
			auto it = o.find(k);
			return (it != o.end() && it->is_number()) ? it->get<int>() : dv;
		};
		auto getBool = [&](const json& o, const char* k, bool dv) -> bool {
			auto it = o.find(k);
			return (it != o.end() && it->is_boolean()) ? it->get<bool>() : dv;
		};
		auto getReal = [&](const json& o, const char* k, double dv) -> double {
			auto it = o.find(k);
			return (it != o.end() && it->is_number()) ? it->get<double>() : dv;
		};

		SAMClassDef def;
		def.id = getStr(j, "id");
		def.name = getStr(j, "name");
		def.description = getStr(j, "description");
		def.modNamespace = manifest.ns;

		if ( def.id.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/id", "", "missing (required)",
				"an id in \"namespace:class\" form, e.g. \"" + manifest.ns + ":assassin\"",
				"add an \"id\" field", "class not loaded.");
			continue;
		}
		if ( def.name.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/name", "", "missing (required)",
				"the class's display name, e.g. \"Assassin\"", "add a \"name\" field",
				"class [" + def.id + "] not loaded.");
			continue;
		}

		// Optional custom portrait: resolve to an absolute file path and confirm it
		// exists NOW (load time). If it's missing we log a warning and leave
		// portraitPath empty so the carousel uses the placeholder -- a bad portrait
		// must never block the class or crash. The actual image decode happens
		// lazily in the UI (Image::get); a corrupt-but-present file simply draws
		// no icon there, which is likewise non-fatal.
		def.portrait = getStr(j, "portrait");
		// Path-traversal guard: def.portrait is untrusted mod JSON joined onto
		// modPath and later handed to the UI image loader. Drop it if it escapes.
		if ( !def.portrait.empty() && SAMErrors::relPathEscapes(def.portrait) )
		{
			SAM_WARN(MOD, "Class [" + def.id + "] portrait path '" + def.portrait + "' escapes the mod folder -- ignoring it.");
			def.portrait.clear();
		}
		if ( !def.portrait.empty() )
		{
			const std::string abs = toForwardSlashes(joinPath(manifest.modPath, def.portrait));
			if ( fileExists(abs) )
			{
				def.portraitPath = abs;
				SAM_INFO(MOD, "Class [" + def.id + "] portrait -> " + abs);
			}
			else
			{
				SAM_WARN(MOD, "Class [" + def.id + "] portrait not found (using placeholder): " + abs);
			}
		}

		// Optional second icon for the selected/hovered state. Same rules as portrait:
		// traversal-guarded, existence-checked at load, and non-fatal when absent.
		def.portraitSelected = getStr(j, "portrait_selected");
		if ( !def.portraitSelected.empty() && SAMErrors::relPathEscapes(def.portraitSelected) )
		{
			SAM_WARN(MOD, "Class [" + def.id + "] portrait_selected path '" + def.portraitSelected
				+ "' escapes the mod folder -- ignoring it.");
			def.portraitSelected.clear();
		}
		if ( !def.portraitSelected.empty() )
		{
			const std::string absSel = toForwardSlashes(joinPath(manifest.modPath, def.portraitSelected));
			if ( fileExists(absSel) )
			{
				def.portraitSelectedPath = absSel;
				SAM_INFO(MOD, "Class [" + def.id + "] portrait_selected -> " + absSel);
			}
			else
			{
				SAM_WARN(MOD, "Class [" + def.id + "] portrait_selected not found (the normal "
					"portrait will be used in every state): " + absSel);
			}
		}

		if ( j.contains("stats") && j["stats"].is_object() )
		{
			const json& s = j["stats"];
			def.str = getInt(s, "STR", 0);
			def.dex = getInt(s, "DEX", 0);
			def.con = getInt(s, "CON", 0);
			def.intel = getInt(s, "INT", 0);
			def.per = getInt(s, "PER", 0);
			def.chr = getInt(s, "CHR", 0);
			def.hp = getInt(s, "HP", 0);
			def.mp = getInt(s, "MP", 0);
		}

		// Per-level HP/MP growth + regen (Barony's ClassBaseGrowths row). Named
		// "hp_mp_growth" to stay clearly distinct from "stat_growth" above, which is a
		// different thing entirely (which ATTRIBUTES roll high/low on level-up).
		// Defaults are the engine's "default" row, which is what custom classes silently
		// used before, so omitting this block is a no-op for existing mods.
		if ( j.contains("hp_mp_growth") && j["hp_mp_growth"].is_object() )
		{
			const json& g = j["hp_mp_growth"];
			def.growthHP      = getInt(g, "HP", 3);
			def.growthMP      = getInt(g, "MP", 3);
			def.growthRegenHP = getInt(g, "HP_REGEN", 3);
			def.growthRegenMP = getInt(g, "MP_REGEN", 3);
		}

		// Optional per-class look. Only the head is supported -- see SAMClassDef for why
		// the body limbs can't be forced (they're armour-gated).
		if ( j.contains("appearance") && j["appearance"].is_object() )
		{
			const json& a = j["appearance"];
			def.surviveShapeshift = getBool(a, "survive_shapeshift", false);
			if ( a.contains("races") && a["races"].is_object() )
			{
				for ( auto it = a["races"].begin(); it != a["races"].end(); ++it )
				{
					// The lookup at draw time is an exact match against samRaceKey's output,
					// which is upper case. A key that is merely close -- "human" for "HUMAN"
					// -- stored fine, matched nothing, and quietly fell back to "default", so
					// the class dressed every race instead of the one it named. Reject it here
					// where the file and the field can be pointed at.
					if ( !isKnownAppearanceRace(it.key()) )
					{
						SAMErrors::reportSemantic(MOD, fileLabel,
							"/appearance/races/" + it.key(), "", "not a race name",
							"\"default\", or one of HUMAN SKELETON VAMPIRE SUCCUBUS GOATMAN"
							" AUTOMATON INCUBUS GOBLIN INSECTOID RAT TROLL SPIDER IMP GNOME"
							" GREMLIN DRYAD MYCONID SALAMANDER (upper case)",
							"check the spelling and the case",
							"that entry ignored; the rest of the class loaded.", true);
						continue;
					}
					if ( !it.value().is_object() ) { continue; }
					const json& entry = it.value();
					const std::string head = getStr(entry, "head");
					if ( head.empty() ) { continue; }
					def.appearanceHeads[it.key()] = head;
				}
			}
			// Optional whole-body model (e.g. a jet): one custom .vox forced as the entire
			// body, race-independent. Resolved to an engine index in resolveAppearance().
			def.bodyModel = getStr(a, "body_model");
		}

		// Optional mana-regen tuning, applied on top of the engine's computed rate.
		// Unknown stat names are warned about and ignored rather than failing the load.
		if ( j.contains("mp_regen") && j["mp_regen"].is_object() )
		{
			const json& r = j["mp_regen"];
			def.hasMpRegen = true;
			def.mpRegenBase = getReal(r, "base", 0.0);
			def.mpRegenMultiplier = getReal(r, "multiplier", 1.0);
			if ( r.contains("stat_scaling") && r["stat_scaling"].is_object() )
			{
				static const std::set<std::string> kStatNames = { "STR", "DEX", "CON", "INT", "PER", "CHR" };
				for ( auto it = r["stat_scaling"].begin(); it != r["stat_scaling"].end(); ++it )
				{
					if ( !it.value().is_number() ) { continue; }
					if ( kStatNames.find(it.key()) == kStatNames.end() )
					{
						SAM_WARN(MOD, "Class [" + def.id + "] mp_regen.stat_scaling has unknown stat '"
							+ it.key() + "' (expected STR/DEX/CON/INT/PER/CHR) -- ignored.");
						continue;
					}
					def.mpRegenStatScaling[it.key()] = it.value().get<double>();
				}
			}
		}

		if ( j.contains("skills") && j["skills"].is_object() )
		{
			for ( auto it = j["skills"].begin(); it != j["skills"].end(); ++it )
			{
				if ( it.value().is_number() )
				{
					def.skills[it.key()] = it.value().get<int>();
				}
			}
		}

		if ( j.contains("starting_items") && j["starting_items"].is_array() )
		{
			for ( const json& e : j["starting_items"] )
			{
				if ( !e.is_object() )
				{
					continue;
				}
				SAMStartingItem si;
				si.type = getStr(e, "type");
				if ( si.type.empty() )
				{
					continue;
				}
				si.status = getStr(e, "status");
				if ( si.status.empty() ) { si.status = "SERVICABLE"; }
				si.beatitude = getInt(e, "beatitude", 0);
				si.count = getInt(e, "count", 1);
				si.appearance = getInt(e, "appearance", 0);
				si.identified = getBool(e, "identified", true);
				si.equip = getBool(e, "equip", false);
				si.hotbarSlot = getInt(e, "hotbar_slot", -1);
				def.startingItems.push_back(si);
			}
		}

		if ( j.contains("starting_spells") && j["starting_spells"].is_array() )
		{
			for ( const json& e : j["starting_spells"] )
			{
				if ( e.is_string() ) { def.startingSpells.push_back(e.get<std::string>()); }
			}
		}

		if ( j.contains("stat_growth") && j["stat_growth"].is_object() )
		{
			const json& g = j["stat_growth"];
			if ( g.contains("strong_rolls") && g["strong_rolls"].is_array() )
			{
				for ( const json& e : g["strong_rolls"] )
				{
					if ( e.is_string() ) { def.strongRolls.push_back(e.get<std::string>()); }
				}
			}
			if ( g.contains("weak_rolls") && g["weak_rolls"].is_array() )
			{
				for ( const json& e : g["weak_rolls"] )
				{
					if ( e.is_string() ) { def.weakRolls.push_back(e.get<std::string>()); }
				}
			}
			// Explicit per-attribute growth weights: { "STR": 6, "DEX": 1, ... }. Higher =
			// more likely to be one of the 3 stats raised on level-up. Clamped to 0..99
			// (0 = never). Overrides strong/weak for any attribute it names.
			if ( g.contains("weights") && g["weights"].is_object() )
			{
				for ( auto it = g["weights"].begin(); it != g["weights"].end(); ++it )
				{
					if ( it.value().is_number_integer() )
					{
						int w = it.value().get<int>();
						if ( w < 0 ) { w = 0; }
						if ( w > 99 ) { w = 99; }
						def.statGrowthWeights[it.key()] = w;
					}
				}
			}
		}

		def.gold = getInt(j, "gold", 0);
		def.bloodDiet = getBool(j, "blood_diet", false);
		def.defaultRace = getStr(j, "default_race");
		if ( j.contains("ratings") && j["ratings"].is_object() )
		{
			const json& r = j["ratings"];
			static const char* kOrder[6] = { "STR","DEX","CON","INT","PER","CHR" };
			static const std::set<std::string> kVocab = { "bad","poor","average","decent","good" };
			if ( r.contains("stats") && r["stats"].is_object() )
			{
				def.statRatings.assign(6, "average");   // always exactly 6
				for ( int i = 0; i < 6; ++i )
				{
					const std::string v = getStr(r["stats"], kOrder[i]);
					if ( kVocab.count(v) ) { def.statRatings[i] = v; }
				}
			}
			if ( r.contains("difficulty") && r["difficulty"].is_object() )
			{
				// Two star lines on the character-select card. The engine's own label (lang entry
				// 5428) is a two-line label reading "Survival:" then "Complexity:", but these
				// shipped as "attack" and "survival" -- names matching NEITHER line, so modders
				// reliably set the wrong one.
				//
				// The correct names are survival/complexity. The old pair still parses so nothing
				// already published breaks. Note "survival" is unfortunately in BOTH spellings and
				// means a different line in each, so which scheme is in use has to be decided before
				// reading it -- the presence of a partner key is what settles it:
				//   has "complexity"        -> new scheme: survival = line 0, complexity = line 1
				//   else has "attack"       -> old scheme: attack   = line 0, survival   = line 1
				//   else (lone "survival")  -> new scheme, and line 1 stays 0 so neither line draws
				const json& d = r["difficulty"];
				auto clamp15 = [](int v){ return (v < 1) ? 0 : (v > 5 ? 5 : v); };
				int line0 = 0, line1 = 0;
				if ( d.contains("complexity") )
				{
					line0 = clamp15(getInt(d, "survival", 0));
					line1 = clamp15(getInt(d, "complexity", 0));
					if ( d.contains("attack") )
					{
						SAM_WARN(MOD, "Class [" + def.id + "] ratings.difficulty mixes the old name "
							"'attack' with the new 'complexity'. Using survival/complexity and ignoring "
							"'attack'. Remove it.");
					}
				}
				else if ( d.contains("attack") )
				{
					line0 = clamp15(getInt(d, "attack", 0));
					line1 = clamp15(getInt(d, "survival", 0));
				}
				else
				{
					line0 = clamp15(getInt(d, "survival", 0));
				}
				def.difficultyAttack   = line0;   // legacy field name; drives the Survival line
				def.difficultySurvival = line1;   // ... and the Complexity line
			}
		}

#ifndef EDITOR
		// Load-time validation of enum-name references, with "did you mean?" hints.
		// Warns (never blocks) -- a bad reference just isn't applied at play time.
		validateClassSemantics(def, fileLabel);
#endif

		def.numericId = s_nextClassId++;
		s_registry[def.numericId] = def;

		SAM_INFO(MOD, "Registering class: " + def.name + " [" + def.id + "] -> runtime id "
			+ std::to_string(def.numericId));
		SAM_DEBUG(MOD, "  stats: STR " + std::to_string(def.str) + " DEX " + std::to_string(def.dex)
			+ " CON " + std::to_string(def.con) + " INT " + std::to_string(def.intel)
			+ " PER " + std::to_string(def.per) + " CHR " + std::to_string(def.chr)
			+ " HP " + std::to_string(def.hp) + " MP " + std::to_string(def.mp)
			+ " GOLD " + std::to_string(def.gold));
		SAM_DEBUG(MOD, "  " + std::to_string(def.skills.size()) + " skill(s), "
			+ std::to_string(def.startingItems.size()) + " starting item(s), "
			+ std::to_string(def.startingSpells.size()) + " starting spell(s)");
	}
}

namespace
{
	// Every head index this framework registered, so the engine's hardcoded
	// isPlayerHeadSprite switch can be widened to accept them.
	//
	// Declared up here rather than beside resolveAppearance because SAMClasses::clear() has
	// to empty it too -- leaving it further down made clear() a forward reference.
	std::set<int> s_customHeadSprites;
	std::map<std::string, std::vector<std::string>> s_scriptFiles;    // mod -> its script files
	std::map<std::pair<std::string, int>, bool> s_wantsDisplayName;   // (mod, class) -> nameForScript's answer
}

void SAMClasses::clear()
{
	// resolveAppearance() is the only other place this set is emptied, and the unload path
	// never calls it -- Mods::unloadMods -> SAMLoader::unload -> here. Without this, every
	// model index the last-loaded class registered stays in the set for the life of the
	// process, so Entity::isPlayerHeadSprite() keeps answering yes for vanilla content after
	// the player has turned mods off.
#ifndef EDITOR
	s_scriptFiles.clear();
	s_wantsDisplayName.clear();
	s_customHeadSprites.clear();
#endif
	s_registry.clear();
	s_nextClassId = SAM_CLASS_ID_BASE;
	// v0.7.0 Feature 5: emptying the overlays fully reverts sam_patch_class + class
	// passives (nothing vanilla is written at rest -- initClassStats recomputes each
	// creation, so subsequently created characters get vanilla stats again).
	s_classPatches.clear();
	s_classPassives.clear();
}

// --- v0.7.0 Feature 5: runtime class overrides (game-decoupled storage) ---------
bool SAMClasses::patchClass(int classnum, const SAMClassStatPatch& patch)
{
	if ( classnum >= SAM_CLASS_ID_BASE && !getClass(classnum) )
	{
		SAM_WARN(MOD, "patchClass: no custom class registered for id " + std::to_string(classnum));
		return false;
	}
	s_classPatches[classnum] = patch;
	SAM_INFO(MOD, "Patched class " + std::to_string(classnum) + " ("
		+ std::to_string(patch.stats.size()) + " stat override(s), "
		+ std::to_string(patch.skills.size()) + " skill(s))");
	return true;
}

void SAMClasses::unpatchClass(int classnum)
{
	if ( s_classPatches.erase(classnum) > 0 )
	{
		SAM_INFO(MOD, "Unpatched class " + std::to_string(classnum));
	}
}

bool SAMClasses::addClassPassive(int classnum, int effectId)
{
	if ( classnum >= SAM_CLASS_ID_BASE && !getClass(classnum) )
	{
		SAM_WARN(MOD, "addClassPassive: no custom class registered for id " + std::to_string(classnum));
		return false;
	}
	if ( effectId < 0 ) { return false; }
	s_classPassives[classnum].insert(effectId);
	SAM_INFO(MOD, "Added passive effect " + std::to_string(effectId) + " to class " + std::to_string(classnum));
	return true;
}

bool SAMClasses::removeClassPassive(int classnum, int effectId)
{
	auto it = s_classPassives.find(classnum);
	if ( it != s_classPassives.end() )
	{
		it->second.erase(effectId);
		if ( it->second.empty() ) { s_classPassives.erase(it); }
	}
	SAM_INFO(MOD, "Removed passive effect " + std::to_string(effectId) + " from class " + std::to_string(classnum));
	return true;
}

void SAMClasses::overlaySnapshot(std::map<int, SAMClassStatPatch>& patches, std::map<int, std::vector<int>>& passives)
{
	patches = s_classPatches;
	passives.clear();
	for ( const auto& kv : s_classPassives )
	{
		passives[kv.first] = std::vector<int>(kv.second.begin(), kv.second.end());
	}
}

void SAMClasses::overlayReplace(const std::map<int, SAMClassStatPatch>& patches, const std::map<int, std::vector<int>>& passives)
{
	// Wholesale, not merged: a class this machine had patched and the host has not must lose
	// the patch, or the two would build that class differently the next time it is chosen.
	// Custom ids are checked against this machine's registry; the caller resolved them by name.
	s_classPatches.clear();
	for ( const auto& kv : patches )
	{
		if ( kv.first >= SAM_CLASS_ID_BASE && !getClass(kv.first) ) { continue; }
		s_classPatches[kv.first] = kv.second;
	}
	s_classPassives.clear();
	for ( const auto& kv : passives )
	{
		if ( kv.first >= SAM_CLASS_ID_BASE && !getClass(kv.first) ) { continue; }
		for ( int eff : kv.second )
		{
			if ( eff >= 0 ) { s_classPassives[kv.first].insert(eff); }
		}
	}
	SAM_INFO(MOD, "Took the host's class overlay: " + std::to_string(s_classPatches.size()) + " patched class(es), "
		+ std::to_string(s_classPassives.size()) + " with passives.");
}

const SAMClassDef* SAMClasses::getClass(int classId)
{
	auto it = s_registry.find(classId);
	if ( it != s_registry.end() ) { return &it->second; }
	if ( classId != SAM_CLASS_MISSING ) { return nullptr; }
	static const SAMClassDef missing = [] { SAMClassDef d; d.id = "sam:missing_class"; d.name = "Missing Class"; return d; }();
	return &missing;
}

bool SAMClasses::requiresBloodDiet(int classId)
{
	const SAMClassDef* def = getClass(classId);
	return def && def->bloodDiet;
}

int SAMClasses::numStartingSpells(int classId)
{
	const SAMClassDef* def = getClass(classId);
	return def ? (int)def->startingSpells.size() : 0;
}

int SAMClasses::count()
{
	return static_cast<int>(s_registry.size());
}

int SAMClasses::classIdAtIndex(int index)
{
	if ( index < 0 )
	{
		return -1;
	}
	int i = 0;
	for ( const auto& kv : s_registry )
	{
		if ( i == index )
		{
			return kv.first;
		}
		++i;
	}
	return -1;
}

std::string SAMClasses::canonicalName(int classId, int player)
{
	if ( classId >= SAM_CLASS_ID_BASE )
	{
		const SAMClassDef* def = getClass(classId);
		return def ? def->id : std::string();
	}
#ifndef EDITOR
	// Game build only. playerClassLangEntry lives behind main.hpp, which this file includes
	// under #ifndef EDITOR -- editor.exe links sam_classes.cpp but not the class-name tables,
	// so an unguarded call here is an editor build error. Same fence as everything else in
	// this file that reaches into engine internals.
	const char* n = playerClassLangEntry(classId, player);
	return n ? std::string(n) : std::string();
#else
	(void)player;
	return std::string();
#endif
}

static std::string samFoldCase(std::string v)
{
	for ( char& c : v ) { c = (char)std::tolower((unsigned char)c); }
	return v;
}

void SAMClasses::noteScript(const std::string& ns, const std::string& path)
{
	s_scriptFiles[ns].push_back(path);
	s_wantsDisplayName.clear();
}

std::string SAMClasses::nameForScript(int classId, int player, const std::string& ns)
{
	const SAMClassDef* def = getClass(classId);
	if ( !def || def->name.empty() || def->id.compare(0, ns.size() + 1, ns + ":") != 0 ) { return canonicalName(classId, player); }
	const auto key = std::make_pair(ns, classId);
	auto known = s_wantsDisplayName.find(key);
	if ( known == s_wantsDisplayName.end() )
	{
		// ":slug" and not the whole id, so a script that joins the id from two pieces counts as knowing it.
		const std::string slug = def->id.substr(ns.size());
		bool quotesName = false, knowsId = false;
		for ( const std::string& path : s_scriptFiles[ns] )
		{
			std::ifstream in(path, std::ios::binary);
			const std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
			for ( const char q : { '"', '\'' } )
			{
				quotesName = quotesName || text.find(q + def->name + q) != std::string::npos;
				knowsId = knowsId || text.find(slug + q) != std::string::npos;
			}
		}
		known = s_wantsDisplayName.emplace(key, quotesName && !knowsId).first;
		if ( known->second )
		{
			SAM_INFO("CLASS", "The scripts of '" + ns + "' compare sam_get_class with the class's display name \"" + def->name
				+ "\", as before 2.7.0, so they are given that name. New scripts: sam_is_class(player, \"" + def->id + "\").");
		}
	}
	return known->second ? def->name : def->id;
}

bool SAMClasses::matches(int classId, const std::string& nameOrId)
{
	const std::string want = samFoldCase(nameOrId);
	const SAMClassDef* def = getClass(classId);
	if ( def ? (samFoldCase(def->id) == want || samFoldCase(def->name) == want) : samFoldCase(canonicalName(classId, 0)) == want ) { return true; }
	// A name that is no class at all is a typo, and silence would look like "not that class".
	static std::set<std::string> warned;
	if ( classIdForIdString(nameOrId) < 0 && !warned.count(want) )
	{
		bool known = false;
		for ( const auto& kv : s_registry ) { known = known || samFoldCase(kv.second.name) == want; }
		if ( !known )
		{
			warned.insert(want);
			SAM_WARN("CLASS", "sam_is_class: there is no class \"" + nameOrId + "\" (an id like \"mymod:knight\", a display name, or a vanilla class like \"barbarian\").");
		}
	}
	return false;
}

int SAMClasses::classIdForIdString(const std::string& idString)
{
	for ( const auto& kv : s_registry )
	{
		// Case-INSENSITIVE. The vanilla-name branch beside every caller of this lowercases, so an
		// exact match here meant "MyMod:Sword" missed a declared "mymod:sword" while "Steel_Sword"
		// resolved fine. Ids are stored exactly as the mod wrote them, so the fold happens here.
		if ( samFoldCase(kv.second.id) == samFoldCase(idString) )
		{
			return kv.first;
		}
	}
	// Then the VANILLA class names, so what sam_get_class returns for a stock class resolves
	// too. Without this there was no path at all from a vanilla class name to its id, in either
	// runtime -- the producer and every consumer simply could not meet.
#ifndef EDITOR
	// Game build only, for the same reason as canonicalName above.
	{
		std::string want = idString;
		for ( char& c : want ) { c = (char)std::tolower((unsigned char)c); }
		for ( int c = 0; c < NUMCLASSES; ++c )
		{
			const char* n = playerClassLangEntry(c, 0);
			if ( !n || !n[0] ) { continue; }
			std::string have = n;
			for ( char& ch : have ) { ch = (char)std::tolower((unsigned char)ch); }
			if ( have == want ) { return c; }
		}
	}
#endif
	return -1;
}

/*-------------------------------------------------------------------------------
	Application into the running game (game build only)
-------------------------------------------------------------------------------*/
#ifndef EDITOR

static std::string toLower(std::string s)
{
	for ( char& c : s ) { c = static_cast<char>(std::tolower(static_cast<unsigned char>(c))); }
	return s;
}

// "PRO_SWORD" -> the proficiency index from stat.hpp, or -1 if unknown.
static int proIdFromName(const std::string& n)
{
	static const std::map<std::string, int> m = {
		{ "PRO_LOCKPICKING", PRO_LOCKPICKING }, { "PRO_STEALTH", PRO_STEALTH },
		{ "PRO_TRADING", PRO_TRADING }, { "PRO_APPRAISAL", PRO_APPRAISAL },
		{ "PRO_THAUMATURGY", PRO_THAUMATURGY }, { "PRO_LEADERSHIP", PRO_LEADERSHIP },
		{ "PRO_MYSTICISM", PRO_MYSTICISM }, { "PRO_SORCERY", PRO_SORCERY },
		{ "PRO_RANGED", PRO_RANGED }, { "PRO_SWORD", PRO_SWORD },
		{ "PRO_MACE", PRO_MACE }, { "PRO_AXE", PRO_AXE },
		{ "PRO_POLEARM", PRO_POLEARM }, { "PRO_SHIELD", PRO_SHIELD },
		{ "PRO_UNARMED", PRO_UNARMED }, { "PRO_ALCHEMY", PRO_ALCHEMY },
	};
	auto it = m.find(n);
	return (it != m.end()) ? it->second : -1;
}

int SAMClasses::skillIdFromName(const std::string& name) { return proIdFromName(name); }

static Status statusFromName(const std::string& n)
{
	if ( n == "BROKEN" ) { return BROKEN; }
	if ( n == "DECREPIT" ) { return DECREPIT; }
	if ( n == "WORN" ) { return WORN; }
	if ( n == "EXCELLENT" ) { return EXCELLENT; }
	return SERVICABLE; // Barony's spelling; also the default
}

// Map a schema item type name to a vanilla ItemType. Barony's itemNameStrings
// are lowercase ("iron_axe"); the schema uses the uppercase enum name
// ("IRON_AXE"), so we lowercase before looking up. Custom "namespace:item"
// references are not resolvable yet (the item loader is a later session).
static bool itemTypeFromName(const std::string& n, ItemType& out)
{
	if ( n.find(':') != std::string::npos )
	{
		return false; // custom item -- not loaded yet
	}
	auto it = ItemTooltips.itemNameStringToItemID.find(toLower(n));
	if ( it != ItemTooltips.itemNameStringToItemID.end() )
	{
		out = static_cast<ItemType>(it->second);
		return true;
	}
	return false;
}

// "SPELL_FORCEBOLT" -> spell id, via the lowercase spellItems internalName.
static int spellIdFromName(const std::string& n)
{
	const std::string lower = toLower(n);
	for ( const auto& kv : ItemTooltips.spellItems )
	{
		if ( kv.second.internalName == lower )
		{
			return kv.first;
		}
	}
	return -1;
}

/*-------------------------------------------------------------------------------
	Load-time enum validation + "did you mean?" diagnostics (game build only)
-------------------------------------------------------------------------------*/
static std::string toUpper(std::string s)
{
	for ( char& c : s ) { c = static_cast<char>(std::toupper(static_cast<unsigned char>(c))); }
	return s;
}

// Uppercased vanilla item names (schema convention), built once for suggestions.
static const std::vector<std::string>& validItemTypeNames()
{
	static std::vector<std::string> v;
	if ( v.empty() )
	{
		for ( const auto& kv : ItemTooltips.itemNameStringToItemID ) { v.push_back(toUpper(kv.first)); }
	}
	return v;
}
static const std::vector<std::string>& validSpellNames()
{
	static std::vector<std::string> v;
	if ( v.empty() )
	{
		for ( const auto& kv : ItemTooltips.spellItems ) { v.push_back(toUpper(kv.second.internalName)); }
	}
	return v;
}
static const std::vector<std::string> kSkillNames = {
	"PRO_LOCKPICKING", "PRO_STEALTH", "PRO_TRADING", "PRO_APPRAISAL", "PRO_THAUMATURGY",
	"PRO_LEADERSHIP", "PRO_MYSTICISM", "PRO_SORCERY", "PRO_RANGED", "PRO_SWORD", "PRO_MACE",
	"PRO_AXE", "PRO_POLEARM", "PRO_SHIELD", "PRO_UNARMED", "PRO_ALCHEMY"
};
static const std::vector<std::string> kStatusNames = { "BROKEN", "DECREPIT", "WORN", "SERVICABLE", "EXCELLENT" };
static const std::vector<std::string> kRollNames = { "STR", "DEX", "CON", "INT", "PER", "CHR" };

static bool listHas(const std::vector<std::string>& v, const std::string& s)
{
	for ( const std::string& x : v ) { if ( x == s ) { return true; } }
	return false;
}

static void validateClassSemantics(const SAMClassDef& def, const std::string& fileLabel)
{
	// Skills -- must be a PRO_ name.
	for ( const auto& kv : def.skills )
	{
		if ( proIdFromName(kv.first) < 0 )
		{
			const std::string sug = SAMErrors::suggest(kv.first, kSkillNames);
			SAMErrors::reportSemantic(MOD, fileLabel, "/skills/" + kv.first, kv.first, "not a known skill",
				"a PRO_ skill name (16 total; see class.schema.json)",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"class [" + def.id + "] skips this skill.", /*warn=*/true);
		}
	}
	// Starting items -- must be a vanilla ItemType or a loaded custom "ns:item".
	for ( size_t i = 0; i < def.startingItems.size(); ++i )
	{
		const SAMStartingItem& si = def.startingItems[i];
		ItemType t;
		const bool isCustomRef = si.type.find(':') != std::string::npos;
		// A mod's own items register after its classes, so a "ns:item" is not known yet: granting
		// it says so if it really is missing, as with the spells below.
		if ( !isCustomRef && !itemTypeFromName(si.type, t) )
		{
			const std::string sug = SAMErrors::suggest(si.type, validItemTypeNames());
			SAMErrors::reportSemantic(MOD, fileLabel,
				"/starting_items/" + std::to_string(i) + "/type", si.type, "not a known ItemType",
				"a vanilla ItemType (e.g. \"IRON_SWORD\") or a \"namespace:item\" id",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"class [" + def.id + "] skips this starting item.", /*warn=*/true);
		}
		if ( !si.status.empty() && !listHas(kStatusNames, si.status) )
		{
			const std::string sug = SAMErrors::suggest(si.status, kStatusNames);
			SAMErrors::reportSemantic(MOD, fileLabel,
				"/starting_items/" + std::to_string(i) + "/status", si.status, "not a known status",
				"one of BROKEN, DECREPIT, WORN, SERVICABLE, EXCELLENT",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"? (note Barony's spelling: SERVICABLE)"),
				"treated as SERVICABLE.", /*warn=*/true);
		}
	}
	// Starting spells -- either a vanilla SPELL_ name or a custom "namespace:spell" id.
	// Custom spells register AFTER classes in the load loop, so we accept them by shape
	// (contains ':') here and resolve them at grant time.
	for ( const std::string& sp : def.startingSpells )
	{
		const bool looksCustom = sp.find(':') != std::string::npos;
		if ( !looksCustom && spellIdFromName(sp) < 0 )
		{
			const std::string sug = SAMErrors::suggest(sp, validSpellNames());
			SAMErrors::reportSemantic(MOD, fileLabel, "/starting_spells", sp, "not a known spell",
				"a SPELL_ name (e.g. \"SPELL_FORCEBOLT\") or a custom \"namespace:spell\" id",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"class [" + def.id + "] skips this spell.", /*warn=*/true);
		}
	}
	// Stat-growth rolls -- must be a stat name.
	auto checkRolls = [&](const std::vector<std::string>& rolls, const char* which) {
		for ( const std::string& r : rolls )
		{
			if ( !listHas(kRollNames, r) )
			{
				const std::string sug = SAMErrors::suggest(r, kRollNames);
				SAMErrors::reportSemantic(MOD, fileLabel, std::string("/stat_growth/") + which, r,
					"not a known stat", "one of STR, DEX, CON, INT, PER, CHR",
					sug.empty() ? "" : ("did you mean \"" + sug + "\"?"), "ignored.", /*warn=*/true);
			}
		}
	};
	checkRolls(def.strongRolls, "strong_rolls");
	checkRolls(def.weakRolls, "weak_rolls");
	// weights uses the same six names, but as KEYS. It was the one growth field with no
	// validation: a typo like "Int" or "INTEL" is dropped by the engine's name lookup and the
	// attribute silently falls back to neutral, so a class quietly grows nothing like its JSON
	// reads. Same check, same "did you mean" hint as the roll lists.
	for ( const auto& kv : def.statGrowthWeights )
	{
		if ( !listHas(kRollNames, kv.first) )
		{
			const std::string sug = SAMErrors::suggest(kv.first, kRollNames);
			SAMErrors::reportSemantic(MOD, fileLabel, "/stat_growth/weights", kv.first,
				"not a known stat", "one of STR, DEX, CON, INT, PER, CHR",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"that attribute keeps neutral growth.", /*warn=*/true);
		}
	}
}

void SAMClasses::applyStats(int classnum, Stat* stat)
{
	if ( !stat ) { return; }
	const SAMClassDef* def = getClass(classnum);
	if ( !def )
	{
		SAM_WARN(MOD, "applyStats: no custom class registered for id " + std::to_string(classnum));
		return;
	}

	stat->STR += def->str;
	stat->DEX += def->dex;
	stat->CON += def->con;
	stat->INT += def->intel;
	stat->PER += def->per;
	stat->CHR += def->chr;
	stat->MAXHP += def->hp;  stat->HP += def->hp;
	stat->MAXMP += def->mp;  stat->MP += def->mp;
	stat->GOLD += def->gold;

	for ( const auto& kv : def->skills )
	{
		const int pro = proIdFromName(kv.first);
		if ( pro >= 0 )
		{
			stat->setProficiency(pro, kv.second);
		}
		else
		{
			SAM_WARN(MOD, "class [" + def->id + "] unknown skill '" + kv.first + "' -- ignored.");
		}
	}

	SAM_INFO(MOD, "Applied stats for [" + def->id + "] (STR " + std::to_string(def->str)
		+ " DEX " + std::to_string(def->dex) + " CON " + std::to_string(def->con)
		+ " INT " + std::to_string(def->intel) + " PER " + std::to_string(def->per)
		+ " CHR " + std::to_string(def->chr) + " HP " + std::to_string(def->hp)
		+ " MP " + std::to_string(def->mp) + " GOLD " + std::to_string(def->gold) + "), "
		+ std::to_string(def->skills.size()) + " skill(s).");
	// NOTE: HP/MP clamping is intentionally left to initClassStats' unconditional
	// clamp block (charclass.cpp ~635-690), which runs after this returns.
}

// v0.7.0 Feature 5: apply sam_patch_class ABSOLUTE stat overrides. Runs at the end of
// initClassStats (after all vanilla/SAM/challenge-run deltas), so the override is the
// final word; the caller's HP/MP clamp + OLDHP recompute still runs afterwards.
void SAMClasses::applyStatOverrides(int classnum, Stat* stat)
{
	if ( !stat ) { return; }
	auto it = s_classPatches.find(classnum);
	if ( it == s_classPatches.end() ) { return; }
	const SAMClassStatPatch& p = it->second;

	auto clampI = [](int v, int lo, int hi) { return v < lo ? lo : (v > hi ? hi : v); };
	for ( const auto& kv : p.stats )
	{
		const std::string& k = kv.first;
		const int v = kv.second;
		if      ( k == "STR" ) { stat->STR = clampI(v, -128, MAX_PLAYER_STAT_VALUE); }
		else if ( k == "DEX" ) { stat->DEX = clampI(v, -128, MAX_PLAYER_STAT_VALUE); }
		else if ( k == "CON" ) { stat->CON = clampI(v, -128, MAX_PLAYER_STAT_VALUE); }
		else if ( k == "INT" ) { stat->INT = clampI(v, -128, MAX_PLAYER_STAT_VALUE); }
		else if ( k == "PER" ) { stat->PER = clampI(v, -128, MAX_PLAYER_STAT_VALUE); }
		else if ( k == "CHR" ) { stat->CHR = clampI(v, -128, MAX_PLAYER_STAT_VALUE); }
		else if ( k == "HP" )    { stat->HP = v; }              // clamped >=1 by caller
		else if ( k == "MAXHP" ) { stat->MAXHP = (v < 1 ? 1 : v); }
		else if ( k == "MP" )    { stat->MP = v; }
		else if ( k == "MAXMP" ) { stat->MAXMP = (v < 0 ? 0 : v); }
		else if ( k == "GOLD" )  { stat->GOLD = (v < 0 ? 0 : v); }
		else if ( k == "LVL" || k == "LEVEL" ) { stat->LVL = clampI(v, 1, 255); }
		else if ( k == "EXP" )   { stat->EXP = clampI(v, 0, 99); }
		else { SAM_WARN(MOD, "sam_patch_class: unknown stat '" + k + "' -- ignored."); }
	}
	for ( const auto& kv : p.skills )
	{
		const int pro = proIdFromName(kv.first);
		if ( pro >= 0 ) { stat->setProficiency(pro, clampI(kv.second, 0, 100)); }
		else { SAM_WARN(MOD, "sam_patch_class: unknown skill '" + kv.first + "' -- ignored."); }
	}
	SAM_INFO(MOD, "Applied class override for id " + std::to_string(classnum) + " ("
		+ std::to_string(p.stats.size()) + " stat(s), " + std::to_string(p.skills.size()) + " skill(s))");
}

namespace
{
	// Barony's RACE_* -> the Monster enum name a modder writes in "races". Kept local so
	// this file doesn't depend on the engine's race tables; an unknown key simply never
	// matches and falls through to "default", which is the safe outcome.
	// The character-select "race" a class appearance entry is keyed by, from the MONSTER
	// the player is drawn as.
	//
	// Takes a Monster, not a PlayerRaces id, because a Monster is what the call site has:
	// actPlayer resolves playerRace through getMonsterFromPlayerRace long before the head
	// is set. It used to switch on 0-17 as though those were PlayerRaces constants, which
	// silently mapped a human (Monster HUMAN == 1) to "SKELETON" and a goatman (29) to
	// nothing at all -- so a per-race head landed on the wrong race or vanished.
	//
	// Reading the MONSTER also makes S.A.M custom races work with no extra arm: they reach
	// here already resolved to the body they wear, so a head authored for GOATMAN applies
	// to a goatman-bodied custom race. That is the correct key as well as the convenient
	// one -- the limb offset table is indexed by monster type, so the head lands on the
	// focal point it was drawn for.
	const char* samRaceKey(int playerRace)
	{
		switch ( playerRace )
		{
			case HUMAN:        return "HUMAN";
			case SKELETON:     return "SKELETON";
			case VAMPIRE:      return "VAMPIRE";
			case SUCCUBUS:     return "SUCCUBUS";
			case GOATMAN:      return "GOATMAN";
			case AUTOMATON:    return "AUTOMATON";
			case INCUBUS:      return "INCUBUS";
			case GOBLIN:       return "GOBLIN";
			case INSECTOID:    return "INSECTOID";
			case RAT:          return "RAT";
			case TROLL:        return "TROLL";
			case SPIDER:       return "SPIDER";
			case CREATURE_IMP: return "IMP";
			case GNOME:        return "GNOME";
			case GREMLIN:      return "GREMLIN";
			case DRYAD:        return "DRYAD";
			case MYCONID:      return "MYCONID";
			case SALAMANDER:   return "SALAMANDER";
			default:           return "";
		}
	}

	// The inverse: which host body an appearance.races key names. "default" names none.
	int monsterForRaceKey(const std::string& key)
	{
		static const struct { const char* k; int m; } kMap[] = {
			{ "HUMAN", HUMAN }, { "SKELETON", SKELETON }, { "VAMPIRE", VAMPIRE }, { "SUCCUBUS", SUCCUBUS },
			{ "GOATMAN", GOATMAN }, { "AUTOMATON", AUTOMATON }, { "INCUBUS", INCUBUS }, { "GOBLIN", GOBLIN },
			{ "INSECTOID", INSECTOID }, { "RAT", RAT }, { "TROLL", TROLL }, { "SPIDER", SPIDER },
			{ "IMP", CREATURE_IMP }, { "GNOME", GNOME }, { "GREMLIN", GREMLIN }, { "DRYAD", DRYAD },
			{ "MYCONID", MYCONID }, { "SALAMANDER", SALAMANDER },
		};
		for ( const auto& e : kMap ) { if ( key == e.k ) { return e.m; } }
		return 0;
	}
}

void SAMClasses::resolveAppearance()
{
	s_customHeadSprites.clear();
	SAMRaces::clearClassHeadNotes();
	for ( auto& kv : s_registry )
	{
		SAMClassDef& def = kv.second;
		def.appearanceHeadIdx.clear();
		for ( const auto& hv : def.appearanceHeads )
		{
			// A custom .vox registered by SAMModels wins; then a VANILLA model named by
			// its models.txt path, which is the readable form; then a raw index, kept so
			// every class written before this keeps working.
			int idx = SAMModels::modelIndexForId(hv.second);
			bool headExplained = false;   // a precise message was already emitted below
			if ( idx < 0 )
			{
				bool ambiguous = false;
				idx = SAMModels::vanillaModelIndexForPath(hv.second, &ambiguous);
				if ( ambiguous )
				{
					SAM_ERROR(MOD, "Class [" + def.id + "] head for " + hv.first + " '"
						+ hv.second + "' matches more than one model -- several creatures ship"
						" a file with that name. Give the folder too.");
					headExplained = true;
				}
			}
			if ( idx < 0 && !headExplained )
			{
				char* end = nullptr;
				const long n = std::strtol(hv.second.c_str(), &end, 10);
				// Same bounds as body_model below. class.schema.json advertises the raw
				// numeric form for heads as well, and an out-of-range or zero index here has
				// the identical failure mode: opengl.cpp silently draws nothing, so the head
				// vanishes with no log line and /sam_models shows nothing, because no model
				// was ever registered.
				if ( end && *end == '\0' && n > 0 && n < (long)nummodels )
				{
					idx = (int)n;
				}
				else if ( end && *end == '\0' )
				{
					SAM_ERROR(MOD, "Class [" + def.id + "] head for " + hv.first + " is model index "
						+ std::to_string(n) + ", which is "
						+ ( n == 0 ? std::string("models/system/null.vox, the engine's EMPTY model")
						            : std::string("past the end of the table (this game has ")
						              + std::to_string((long long)nummodels) + " models, 1.."
						              + std::to_string((long long)nummodels - 1) + ")" )
						+ ". The head would draw as nothing, so it is ignored."
						" Remember models.txt line N is index N-1.");
					headExplained = true;
				}
			}
			if ( idx < 0 && !headExplained )
			{
				SAM_WARN(MOD, "Class [" + def.id + "] appearance head '" + hv.second
					+ "' for race '" + hv.first + "' is not a registered model -- ignoring it "
					+ "(that race keeps its normal head).");
			}
			if ( idx < 0 ) { continue; }
			def.appearanceHeadIdx[hv.first] = idx;
			// Widen isPlayerHeadSprite for whatever this resolved to, ours or vanilla.
			// It used to widen only for our own .vox on the theory that "a vanilla index is
			// already in the engine's switch" -- but that switch lists the vanilla PLAYER
			// heads, and the interesting vanilla indices to point a class at are monster
			// limbs (Gharbad's head, say), which are not in it. Leaving those unwidened
			// broke the client's player-entity binding in multiplayer.
			s_customHeadSprites.insert(idx);
			// And tell the engine which BODY this head belongs to, or getMonsterTypeFromSprite
			// answers NOTHING for a player wearing it and every limb that derives its focal
			// point from the race lands on limbs[0]. "default" names no single body; a head
			// under it keeps whatever the vanilla lookup says.
			if ( const int host = monsterForRaceKey(hv.first) ) { SAMRaces::noteClassHeadSprite(idx, host); }
			SAM_DEBUG(MOD, "  [" + def.id + "] head for " + hv.first + " -> model " + std::to_string(idx));
		}

		// Whole-body model (jet etc.): resolve its path to an index, and register it as a
		// "custom head sprite" -- actPlayer draws it as my->sprite, the slot the engine
		// otherwise treats as the head, so isPlayerHeadSprite must accept it.
		def.bodyModelIdx = -1;
		if ( !def.bodyModel.empty() )
		{
			int bidx = SAMModels::modelIndexForId(def.bodyModel);
			const bool wasRegistered = ( bidx >= 0 );
			// Set when we have already said something specific about why this failed, so the
			// generic "here are the three accepted forms" note below stays quiet. Saying both
			// makes the precise message look like boilerplate.
			bool alreadyExplained = false;
			if ( bidx < 0 )
			{
				char* end = nullptr;
				const long n = std::strtol(def.bodyModel.c_str(), &end, 10);
				if ( end && *end == '\0' && n >= 0 )
				{
					// A raw vanilla model index. Two things bite people here.
					//
					// (1) It was completely unbounded, so a number past the end of the table was
					// accepted and the player rendered as NOTHING -- invisible, no log line, and no
					// way to guess why.
					//
					// (2) models.txt is 1-based when you read it and 0-based when you index it
					// (init.cpp prints "listed at line %d" as c + 1). Someone greps the file,
					// sees line 1026, writes 1026, and silently gets the model on line 1027. We
					// cannot detect that one, so the message says it out loud.
					// Index 0 is models/system/null.vox, the engine's EMPTY model. It passes
					// every bound and then draws nothing -- the exact outcome this check was
					// added to prevent, except now with a success line in the log claiming it
					// resolved, which is worse to diagnose than silence.
					if ( n == 0 )
					{
						SAM_ERROR(MOD, "Class [" + def.id + "] body_model '0' is model index 0, which is"
							" models/system/null.vox -- the engine's EMPTY model. The class would render as"
							" nothing at all, so this is ignored. Model indices start at 1 for real content.");
						alreadyExplained = true;
					}
					else if ( n >= (long)nummodels )
					{
						SAM_ERROR(MOD, "Class [" + def.id + "] body_model '" + def.bodyModel
							+ "' is model index " + std::to_string(n) + ", but this game only has "
							+ std::to_string((long long)nummodels) + " models, and index 0 is the empty"
							" model, so the usable range is 1.."
							+ std::to_string((long long)nummodels - 1) + ". Ignoring it, or the class"
							" would render as nothing at all. Remember models.txt line N is index N-1.");
						alreadyExplained = true;
					}
					else
					{
						bidx = (int)n;
					}
				}
			}
			if ( bidx >= 0 )
			{
				def.bodyModelIdx = bidx;
				s_customHeadSprites.insert(bidx);
				// INFO, not DEBUG. When a class body does not appear this is the line that says
				// whether it resolved at all, and DEBUG needs an environment variable that no
				// player and almost no modder has ever set -- so nobody has ever read it.
				const std::string from = wasRegistered ? SAMModels::pathForId(def.bodyModel) : std::string();
				SAM_INFO(MOD, "  [" + def.id + "] body_model '" + def.bodyModel + "' -> model index "
					+ std::to_string(bidx) + (from.empty() ? "" : "  (" + from + ")"));
			}
			else if ( !alreadyExplained )
			{
				SAM_WARN(MOD, "Class [" + def.id + "] body_model '" + def.bodyModel
					+ "' did not resolve - the class keeps its normal body. body_model takes a path"
					" to a .vox your mod ships (e.g. models/mymod/jet.vox), an id you declared in"
					" mod.json \"models\", or a raw vanilla model index. A bare name is none of"
					" those. Run /sam_models to see what is registered.");
			}
		}
	}
}

int SAMClasses::bodyModelFor(int classnum)
{
	const SAMClassDef* def = getClass(classnum);
	return def ? def->bodyModelIdx : -1;
}

std::vector<std::string> SAMClasses::appearanceModelPaths()
{
	std::vector<std::string> out;
	auto looksLikeFile = [](const std::string& s) {
		return !s.empty() && (s.find('/') != std::string::npos || s.find(".vox") != std::string::npos);
	};
	for ( const auto& kv : s_registry )
	{
		if ( looksLikeFile(kv.second.bodyModel) ) { out.push_back(kv.second.bodyModel); }
		for ( const auto& hv : kv.second.appearanceHeads )
		{
			if ( looksLikeFile(hv.second) ) { out.push_back(hv.second); }
		}
	}
	return out;
}

int SAMClasses::headSpriteFor(int classnum, int playerRace)
{
	const SAMClassDef* def = getClass(classnum);
	if ( !def || def->appearanceHeadIdx.empty() ) { return -1; }

	const char* key = samRaceKey(playerRace);
	if ( key && key[0] )
	{
		auto it = def->appearanceHeadIdx.find(key);
		if ( it != def->appearanceHeadIdx.end() ) { return it->second; }
	}
	// No entry for this race -- fall back to "default" if the author wrote one, else
	// leave the player alone entirely. Never force a look onto a race nobody authored
	// for: the limb offset table is indexed BY RACE, so a mismatched head would sit at
	// the wrong focal point.
	auto def_it = def->appearanceHeadIdx.find("default");
	return ( def_it != def->appearanceHeadIdx.end() ) ? def_it->second : -1;
}

int SAMClasses::defaultRaceFor(int classId)
{
	const SAMClassDef* def = getClass(classId);
	if ( !def || def->defaultRace.empty() ) { return -1; }
	if ( def->defaultRace.find(':') != std::string::npos )
	{
		const int id = SAMRaces::raceIdForIdString(def->defaultRace);
		if ( id < 0 ) { SAM_WARN(MOD, "Class [" + def->id + "] default_race '" + def->defaultRace + "': no loaded mod has that race."); }
		return id;
	}
	std::string want = def->defaultRace;
	for ( char& ch : want ) { ch = (char)std::toupper((unsigned char)ch); }
	for ( int r = RACE_HUMAN; r < RACE_ENUM_END; ++r )
	{
		const char* key = ( r >= RACE_RAT && r <= RACE_IMP ) ? nullptr : samRaceKey((int)getMonsterFromPlayerRace(r));   // those four are shapeshifts, not races
		if ( key && want == key ) { return r; }
	}
	SAM_WARN(MOD, "Class [" + def->id + "] default_race '" + def->defaultRace + "' is not a race a player can pick.");
	return -1;
}

bool SAMClasses::isCustomHeadSprite(int sprite)
{
	return s_customHeadSprites.find(sprite) != s_customHeadSprites.end();
}

void SAMClasses::applyManaRegen(int classnum, const int* statValues, int numStats, double& regenPerMinute)
{
	const SAMClassDef* def = getClass(classnum);
	if ( !def || !def->hasMpRegen ) { return; } // vanilla class, or no mp_regen block

	regenPerMinute += def->mpRegenBase;

	if ( statValues && numStats > 0 )
	{
		// Barony's STAT_* order. Kept local so this file stays free of stat.hpp.
		static const char* const kStatOrder[] = { "STR", "DEX", "CON", "INT", "PER", "CHR" };
		const int kStatOrderCount = (int)(sizeof(kStatOrder) / sizeof(kStatOrder[0]));
		for ( const auto& kv : def->mpRegenStatScaling )
		{
			for ( int i = 0; i < kStatOrderCount && i < numStats; ++i )
			{
				if ( kv.first == kStatOrder[i] )
				{
					regenPerMinute += statValues[i] * kv.second;
					break;
				}
			}
		}
	}

	regenPerMinute *= def->mpRegenMultiplier;
}

// v0.7.0 Feature 5: grant a class's registered passive effects (EFF_* ids) to a Stat
// at creation. Written straight onto the Stat's EFFECTS array with an indefinite (-1)
// timer so it never expires; Entity may not exist yet, so Entity::setEffect is avoided.
void SAMClasses::applyPassives(int classnum, Stat* stat)
{
	if ( !stat ) { return; }
	auto it = s_classPassives.find(classnum);
	if ( it == s_classPassives.end() ) { return; }
	for ( int eff : it->second )
	{
		if ( eff >= 0 && eff < NUMEFFECTS )
		{
			stat->setEffectActive(eff, 1);
			stat->EFFECTS_TIMERS[eff] = -1; // indefinite (positive timers decrement + expire)
		}
	}
	SAM_INFO(MOD, "Applied " + std::to_string(it->second.size()) + " passive effect(s) to class " + std::to_string(classnum));
}

// One loadout's items into a player's hands: a class's (applyLoadout) or a custom race's
// (applyRaceLoadout). `owner` names it in the log ("class [ns:x]"); each hotbar_slot is recorded
// in `pins`, re-applied after assignHotbarSlots wipes the bar. Returns the stacks given.
static int grantStartingItems(int player, const std::vector<SAMStartingItem>& list, const std::string& owner,
	std::vector<std::pair<int, uint32_t>>& pins)
{
	const bool isLocalPlayer = players[player]->isLocalPlayer();
	auto& hotbar = players[player]->hotbar.slots();
	int given = 0;
	for ( const SAMStartingItem& si : list )
	{
		ItemType type;
		const bool isCustomRef = si.type.find(':') != std::string::npos;
		bool resolved = false;
		if ( isCustomRef )
		{
			// "namespace:item" -- resolve to the runtime slot (>= SAM_ITEM_ID_BASE)
			// that SAMItems registered this custom item into. Custom items are
			// registered at mod-load, which is before any game starts, so the
			// lookup is populated by the time a class grants its loadout.
			const int customId = SAMItems::itemIdForIdString(si.type);
			if ( customId >= 0 ) { type = static_cast<ItemType>(customId); resolved = true; }
		}
		else
		{
			resolved = itemTypeFromName(si.type, type);
		}
		if ( !resolved )
		{
			SAM_ERROR(MOD, owner + " references item '" + si.type + "' -- "
				+ (isCustomRef ? "custom item not registered (is that mod loaded?)"
				               : "not a known item type") + " -- skipping.");
			continue;
		}
		const Status status = statusFromName(si.status);
		Item* item = newItem(type, status, static_cast<Sint16>(si.beatitude),
			static_cast<Sint16>(si.count), static_cast<Uint32>(si.appearance), si.identified, nullptr);
		if ( !item ) { continue; }
		if ( isCustomRef )
		{
			SAM_INFO(MOD, owner + " granted CUSTOM starting item '" + si.type
				+ "' (runtime slot " + std::to_string(static_cast<int>(type)) + ").");
		}
		else
		{
			SAM_DEBUG(MOD, owner + " granted starting item '" + si.type + "'.");
		}

		if ( isLocalPlayer )
		{
			Item* item2 = itemPickup(player, item);
			if ( item2 )
			{
				// useItem() drinks/reads consumables and can free item2 via
				// consumeItem() (count -> 0), leaving item2 dangling. Capture the
				// uid BEFORE useItem so the hotbar write never touches freed memory.
				const Uint32 pickedUid = item2->uid;
				if ( si.equip ) { useItem(item2, player); }
				if ( si.hotbarSlot >= 0 && si.hotbarSlot < static_cast<int>(NUM_HOTBAR_SLOTS) )
				{
					hotbar[si.hotbarSlot].item = pickedUid;
					pins.push_back({ si.hotbarSlot, pickedUid }); // re-applied later
				}
			}
			free(item);
		}
		else
		{
			// Host applying to another player: equip if requested, else discard
			// the temp (consumables are only granted to local players, as vanilla).
			if ( si.equip ) { useItem(item, player); }
			else { free(item); }
		}
		++given;
		SAM_DEBUG(MOD, "  gave " + si.type + " x" + std::to_string(si.count)
			+ (si.equip ? " (equipped)" : "")
			+ (si.hotbarSlot >= 0 ? (" -> hotbar " + std::to_string(si.hotbarSlot)) : std::string()));
	}
	return given;
}

void SAMClasses::applyLoadout(int player)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] ) { return; }
	const SAMClassDef* def = getClass(client_classes[player]);
	if ( !def ) { return; }

	const bool isLocalPlayer = players[player]->isLocalPlayer();
	// Defensive multiplayer guard (the charclass.cpp hook also returns before
	// calling us for players we don't own).
	if ( !isLocalPlayer && multiplayer == CLIENT && intro == false ) { return; }

	s_hotbarPins[player].clear(); // rebuilt below; re-applied after assignHotbarSlots wipes the bar
	const int given = grantStartingItems(player, def->startingItems, "class [" + def->id + "]", s_hotbarPins[player]);
	SAM_INFO(MOD, "Applied loadout for [" + def->id + "]: " + std::to_string(given) + " item stack(s).");
}

// Whether this character's race is a custom one with its abilities on (stat_appearance 0), the
// only case whose starting_items are given: an "appearance only" pick keeps the race's look alone.
static const SAMRaceDef* raceWithAbilities(int player)
{
	if ( !stats[player] || stats[player]->stat_appearance != 0 ) { return nullptr; }
	return SAMRaces::get(stats[player]->playerRace);
}

void SAMClasses::applyRaceLoadout(int player)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] ) { return; }
	const SAMRaceDef* race = raceWithAbilities(player);
	if ( !race ) { return; }
	if ( !players[player]->isLocalPlayer() && multiplayer == CLIENT && intro == false ) { return; }

	s_racePins[player].clear(); // rebuilt for every character of a custom race, items or not
	if ( race->startingItems.empty() ) { return; }
	const int given = grantStartingItems(player, race->startingItems, "race [" + race->id + "]", s_racePins[player]);
	SAM_INFO(MOD, "Applied race loadout for [" + race->id + "]: " + std::to_string(given) + " item stack(s).");
}

// Innate spells on the hotbar. initClass puts every spell a character starts with on the first free
// slot, and then assignHotbarSlots zeroes the bar and refills it from data/class_hotbars.json, which
// can name only vanilla classes and vanilla spells. So the spells a custom race or class lists in
// starting_spells (and a vanilla spell a custom class lists) were in the spell list and never on the
// bar. Each one goes back on the first free slot, vanilla's own rule, after the layout and the class
// item pins, so it never takes a slot anything else holds. A spell the layout already placed stays.
// The bar is this machine's own, so only a player who plays here is touched. With nothing declared
// this returns at once.
static void samPlaceInnateSpells(int player)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || !stats[player] ) { return; }
	if ( !players[player]->isLocalPlayer() ) { return; }
	std::vector<std::string> declared;   // the race's first, then the class's: initClass's own order
	if ( const SAMRaceDef* r = SAMRaces::get(stats[player]->playerRace) )
	{
		if ( stats[player]->stat_appearance == 0 ) { declared.insert(declared.end(), r->startingSpells.begin(), r->startingSpells.end()); }
	}
	if ( const SAMClassDef* c = SAMClasses::getClass(client_classes[player]) )
	{
		declared.insert(declared.end(), c->startingSpells.begin(), c->startingSpells.end());
	}
	if ( declared.empty() ) { return; }
	auto& bar = players[player]->hotbar.slots();
	int placed = 0;
	for ( const std::string& name : declared )
	{
		const int id = SAMSpells::resolveSpellRef(name);
		if ( id < 0 ) { continue; }
		Item* spellItem = nullptr;
		for ( node_t* n = stats[player]->inventory.first; n; n = n->next )
		{
			Item* it = (Item*)n->element;
			if ( it && it->type == SPELL_ITEM && it->appearance == static_cast<Uint32>(id) ) { spellItem = it; break; }
		}
		if ( !spellItem ) { continue; }   // this character does not know it
		bool already = false;
		for ( int i = 0; i < static_cast<int>(NUM_HOTBAR_SLOTS); ++i ) { if ( bar[i].item == spellItem->uid ) { already = true; break; } }
		if ( already ) { continue; }
		for ( int i = 0; i < static_cast<int>(NUM_HOTBAR_SLOTS); ++i )
		{
			if ( bar[i].item == 0 || !uidToItem(bar[i].item) ) { bar[i].item = spellItem->uid; ++placed; break; }
		}
	}
	if ( placed > 0 )
	{
		SAM_DEBUG(MOD, "Put " + std::to_string(placed) + " innate spell(s) on the hotbar for player " + std::to_string(player) + ".");
	}
}

// Re-pin the class's hotbar items after Barony's ClassHotbarConfig_t::assignHotbarSlots()
// has zeroed and rebuilt the bar (it runs a few frames after applyLoadout and would
// otherwise erase every custom pin). Called at the end of assignHotbarSlots.
void SAMClasses::reapplyHotbarPins(int player)
{
	reapplyClassItemPins(player);
	samPlaceInnateSpells(player);
}

void SAMClasses::reapplyClassItemPins(int player)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] ) { return; }
	// Only a currently-custom class has fresh pins. applyLoadout isn't called for a vanilla
	// class, so without this guard a vanilla character following a custom-class game would
	// re-apply the previous game's stale uids and clobber its correct vanilla hotbar.
	if ( !getClass(client_classes[player]) ) { s_hotbarPins.erase(player); }
	// The same rule for a custom race's items (3.15.0): fresh only while the race still gives them.
	if ( !raceWithAbilities(player) ) { s_racePins.erase(player); }
	auto& hotbar = players[player]->hotbar.slots();
	int count = 0;
	for ( const auto* pins : { &s_hotbarPins, &s_racePins } )
	{
		auto it = pins->find(player);
		if ( it == pins->end() ) { continue; }
		count += static_cast<int>(it->second.size());
		for ( const auto& pin : it->second )
		{
			const int slot = pin.first;
			const Uint32 uid = pin.second;
			if ( slot < 0 || slot >= static_cast<int>(NUM_HOTBAR_SLOTS) ) { continue; }
			// The default-layout pass may have auto-placed this same item in another slot;
			// clear those so a pinned item isn't duplicated across the bar.
			for ( int i = 0; i < static_cast<int>(NUM_HOTBAR_SLOTS); ++i )
			{
				if ( i != slot && hotbar[i].item == uid ) { hotbar[i].item = 0; }
			}
			hotbar[slot].item = uid;
		}
	}
	if ( count > 0 )
	{
		SAM_DEBUG(MOD, "Re-applied " + std::to_string(count) + " hotbar pin(s) for player " + std::to_string(player) + ".");
	}
}

void SAMClasses::applySpells(int player)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] ) { return; }
	const SAMClassDef* def = getClass(client_classes[player]);
	if ( !def ) { return; }

	const bool isLocalPlayer = players[player]->isLocalPlayer();
	if ( !isLocalPlayer && multiplayer == CLIENT && intro == false ) { return; }

	int learned = 0;
	for ( const std::string& sp : def->startingSpells )
	{
		const int id = spellIdFromName(sp);
		if ( id < 0 )
		{
			// Not a vanilla spell. If it's a registered CUSTOM spell ("namespace:spell"),
			// grant it via the engine spell_t that SAMSpells built at load.
			if ( SAMSpells::getSpellByName(sp) )
			{
				if ( SAMSpells::grantCustomSpell(player, sp) ) { ++learned; }
			}
			else
			{
				SAM_ERROR(MOD, "class [" + def->id + "] references unknown spell '" + sp + "' -- skipping.");
			}
			continue;
		}
		addSpell(id, player, true);
		++learned;
		SAM_DEBUG(MOD, "  learned " + sp);
	}
	if ( learned > 0 )
	{
		SAM_INFO(MOD, "Applied " + std::to_string(learned) + " starting spell(s) for [" + def->id + "].");
	}
}

#endif // !EDITOR
