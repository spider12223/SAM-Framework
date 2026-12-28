/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_spells.cpp
	Desc: implementation of the custom-spell registry (Session 1 — loader only).

	Parses + validates spell JSON (spell.schema.json) and assigns each a stable
	runtime id (>= SAM_SPELL_ID_BASE = 2000) + a "namespace:spell" lookup. This half
	is engine-decoupled — it touches no Barony types — but is compiled into the game
	build only (a later session adds the in-engine spell_t construction that needs
	magic.hpp). Nothing here builds a castable spell yet.

-------------------------------------------------------------------------------*/

// Barony headers (pulled in transitively via the shared logger) can drag in
// <windows.h>; stop it defining min()/max() macros that would break nlohmann/std.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_spells.hpp"
#include "sam_workshop.hpp"
#include "sam_logger.hpp"
#include "sam_errors.hpp"
#include "nlohmann/json.hpp"

// Session 2: the engine-spell builder needs Barony's magic system. sam_spells.cpp is
// GAME_SOURCES only, so these are always available.
#include "main.hpp"          // list_t/node_t, list_AddNodeLast/FreeAll/RemoveNode
#include "magic/magic.hpp"   // spell_t, spellConstructor, copySpellElement, allGameSpells, spellElement_* globals
#include "mod_tools.hpp"     // ItemTooltips.spellItems / spellNameStringToSpellID
#include "items.hpp"         // items[], NUM_ITEM_SLOTS, SPELLBOOK, WOODEN_SHIELD (reverse map)
#include "sam_items.hpp"     // SAM_ITEM_ID_BASE
#include "sam_classes.hpp"       // SAMClasses::skillIdFromName: a spell's learn_requirements skills
#include "sam_effects.hpp"       // v1.5.0: resolve on_hit_effect custom "ns:effect" -> slot
#include "sam_lua_runtime.hpp"   // v1.5.0: SAMLua::effectIdFromName (vanilla EFF_ names)
#include "sam_mp_inventory.hpp"  // noteOwnerRefusal: a carried grant/removal that failed here
#include "player.hpp"            // players[]->magic (spell list, selected spells) and the hotbar
#include "stat.hpp"              // stats[]->inventory (the spell items addSpell creates)
#include "entity.hpp"            // uidToEntity, actMonster: the polymorph queue (3.15.0)
#include "game.hpp"              // currentlevel, secretlevel
#include "collision.hpp"         // lineTrace: how far a creature's spell reaches
#include "sam_value.hpp"         // where a creature aims (sam_monster_cast_spell)

#include <fstream>
#include <sstream>
#include <vector>
#include <cstring>
#include <cstdlib>
#include <cctype>
#include <algorithm>

using nlohmann::json;

static const char* MOD = "SPELLS";

/*-------------------------------------------------------------------------------
	Registry storage (engine-decoupled)
-------------------------------------------------------------------------------*/
static std::map<int, SAMSpellDef> s_registry;
static int s_nextSpellId = SAM_SPELL_ID_BASE;

static bool readWholeFile(const std::string& path, std::string& out)
{
	std::ifstream f(path.c_str(), std::ios::binary);
	if ( !f.is_open() ) { return false; }
	std::ostringstream ss;
	ss << f.rdbuf();
	out = ss.str();
	return true;
}

static std::string joinPath(const std::string& dir, const std::string& file)
{
	if ( dir.empty() ) { return file; }
	const char back = dir.back();
	return ( back == '/' || back == '\\' ) ? (dir + file) : (dir + "/" + file);
}

// The spell.schema.json "payload" enum — used only to warn on an unknown value
// (Session 1 still registers it; the payload isn't consumed until casting lands).
static const std::vector<std::string>& payloadNames()
{
	static const std::vector<std::string> v = {
		"force", "fire", "lightning", "cold", "magic_missile", "poison", "slow",
		"confuse", "sleep", "dig", "dominate", "charm_monster", "acid_spray", "bleed",
		"ghost_bolt", "stoneblood", "locking", "opening", "tele_pull", "steal_weapon", "drain_soul"
	};
	return v;
}

static bool listHas(const std::vector<std::string>& v, const std::string& s)
{
	for ( const std::string& x : v ) { if ( x == s ) { return true; } }
	return false;
}

static std::string toLowerStr(std::string s)
{
	for ( char& c : s ) { c = (char)std::tolower((unsigned char)c); }
	return s;
}

// Map a schema payload string to the global spellElement_t template Barony copies into a
// spell's payload node (the engine matches on element_internal_name at cast time). Returns
// nullptr for an unknown payload (spell is still built, just with no payload = a dud bolt).
static spellElement_t* samPayloadElement(const std::string& payload)
{
	if ( payload == "force" )         { return &spellElement_force; }
	if ( payload == "fire" )          { return &spellElement_fire; }
	if ( payload == "lightning" )     { return &spellElement_lightning; }
	if ( payload == "cold" )          { return &spellElement_cold; }
	if ( payload == "magic_missile" ) { return &spellElement_magicmissile; }
	if ( payload == "poison" )        { return &spellElement_poison; }
	if ( payload == "slow" )          { return &spellElement_slow; }
	if ( payload == "confuse" )       { return &spellElement_confuse; }
	if ( payload == "sleep" )         { return &spellElement_sleep; }
	if ( payload == "dig" )           { return &spellElement_dig; }
	if ( payload == "dominate" )      { return &spellElement_dominate; }
	if ( payload == "charm_monster" ) { return &spellElement_charmMonster; }
	if ( payload == "acid_spray" )    { return &spellElement_acidSpray; }
	if ( payload == "bleed" )         { return &spellElement_bleed; }
	if ( payload == "ghost_bolt" )    { return &spellElement_ghostBolt; }
	if ( payload == "stoneblood" )    { return &spellElement_stoneblood; }
	if ( payload == "locking" )       { return &spellElement_locking; }
	if ( payload == "opening" )       { return &spellElement_opening; }
	if ( payload == "tele_pull" )     { return &spellElement_telePull; }
	if ( payload == "steal_weapon" )  { return &spellElement_stealWeapon; }
	if ( payload == "drain_soul" )    { return &spellElement_drainSoul; }
	return nullptr;
}

// "sam_test:shadow_bolt" -> "spell_sam_sam_test_shadow_bolt" (a unique <64-char internal
// name; the engine + tooltip templates key off spell_internal_name / spellItems internalName).
static std::string samSpellInternalName(const std::string& id)
{
	std::string s = "spell_sam_" + id;
	for ( char& c : s ) { if ( c == ':' || c == '/' || c == '\\' || c == '.' || c == ' ' ) { c = '_'; } }
	if ( s.size() > 63 ) { s.resize(63); }
	return s;
}

/*-------------------------------------------------------------------------------
	SAMSpells
-------------------------------------------------------------------------------*/
void SAMSpells::loadFromManifest(const SAMModManifest& manifest)
{
	for ( const std::string& relPath : manifest.spells )
	{
		const std::string path = joinPath(manifest.modPath, relPath);
		std::string text;
		if ( !readWholeFile(path, text) )
		{
			SAM_ERROR(MOD, "Spell file not found: " + path + " (declared by [" + manifest.ns + "])");
			continue;
		}

		const std::string fileLabel = SAMErrors::displayFile(manifest.ns, relPath);
		json j;
		try
		{
			j = json::parse(text);
		}
		catch ( const json::parse_error& e )
		{
			SAMErrors::reportSyntax(MOD, fileLabel, text, e.what(), e.byte, "spell not loaded.");
			continue;
		}
		if ( !j.is_object() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "(root)", "", "not a JSON object",
				"a JSON object: { ... }", "wrap the file contents in { }", "spell not loaded.");
			continue;
		}

		auto getStr = [&](const char* k) -> std::string {
			auto it = j.find(k);
			return (it != j.end() && it->is_string()) ? it->get<std::string>() : std::string();
		};
		auto getInt = [&](const char* k, int dv) -> int {
			auto it = j.find(k);
			return (it != j.end() && it->is_number()) ? it->get<int>() : dv;
		};
		auto getBool = [&](const char* k, bool dv) -> bool {
			auto it = j.find(k);
			return (it != j.end() && it->is_boolean()) ? it->get<bool>() : dv;
		};

		SAMSpellDef def;
		def.id = getStr("id");
		def.name = getStr("name");
		def.modNamespace = manifest.ns;
		def.modPath = manifest.modPath;

		if ( def.id.empty() || def.id.find(':') == std::string::npos )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/id", def.id, "missing or malformed (required)",
				"an id in \"namespace:spell\" form, e.g. \"" + manifest.ns + ":shadow_bolt\"",
				"add an \"id\" field", "spell not loaded.");
			continue;
		}
		if ( def.name.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/name", "", "missing (required)",
				"the display name, e.g. \"Shadow Bolt\"", "add a \"name\" field",
				"spell [" + def.id + "] not loaded.");
			continue;
		}

		def.description   = getStr("description");
		def.manaCost      = getInt("mana_cost", 1);
		def.difficulty    = getInt("difficulty", 0);
		def.projectileType = getStr("projectile_type"); if ( def.projectileType.empty() ) { def.projectileType = "missile"; }
		def.payload       = getStr("payload");
		def.damageMin     = getInt("damage_min", 0);
		def.damageMax     = getInt("damage_max", 0);
		def.damageMaxSet  = j.contains("damage_max") && j["damage_max"].is_number_integer();
		def.range         = getInt("range", 0);
		// `range` is the bolt's lifetime in game TICKS (50 per second; the engine default is
		// 75). A modder reading it as tiles and writing 6 gets a spell that dies on the
		// caster's fingertips, so say so at load rather than let it look like a dud spell.
		if ( def.range > 0 && def.range < 15 )
		{
			SAM_WARN(MOD, "Spell [" + def.id + "] range " + std::to_string(def.range)
				+ " is a lifetime in game ticks (50/sec, default 75): the bolt will vanish almost at once.");
		}
		def.speed         = getInt("speed", 0);
		def.onHitEffect   = getStr("on_hit_effect");
		def.onHitDuration = getInt("on_hit_duration", 0);
		def.onHitChance   = getInt("on_hit_chance", 0);
		def.icon          = getStr("icon");
		def.startingSpell = getBool("starting_spell", false);

		// school: which of the three schools of magic. An unknown word is reported and the spell stays
		// Sorcery, as it was before the field existed.
		def.school = getStr("school");
		if ( def.school.empty() ) { def.school = "sorcery"; }
		{
			static const std::vector<std::string> kSchools = { "sorcery", "mysticism", "thaumaturgy" };
			if ( !listHas(kSchools, def.school) )
			{
				const std::string sug = SAMErrors::suggest(def.school, kSchools);
				SAMErrors::reportSemantic(MOD, fileLabel, "/school", def.school, "not a school of magic",
					"\"sorcery\", \"mysticism\" or \"thaumaturgy\"",
					sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
					"treated as sorcery; the rest of the spell loaded.", /*warn=*/true);
				def.school = "sorcery";
			}
		}

		// learn_requirements: { "stats": { "CHR": 10 }, "skills": { "PRO_LEADERSHIP": 20 } }. A name the
		// game does not know is reported and dropped, so a typo cannot quietly turn into "no requirement".
		{
			auto lr = j.find("learn_requirements");
			if ( lr != j.end() && lr->is_object() )
			{
				static const std::vector<std::string> kStatNames = { "STR", "DEX", "CON", "INT", "PER", "CHR" };
				auto readMap = [&](const char* group, std::map<std::string, int>& out, bool isSkill) {
					auto g = lr->find(group);
					if ( g == lr->end() || !g->is_object() ) { return; }
					for ( auto it = g->begin(); it != g->end(); ++it )
					{
						const std::string key = it.key();
						const bool known = isSkill ? (SAMClasses::skillIdFromName(key) >= 0) : listHas(kStatNames, key);
						if ( !known || !it.value().is_number() )
						{
							SAMErrors::reportSemantic(MOD, fileLabel, std::string("/learn_requirements/") + group + "/" + key,
								it.value().dump(), known ? "not a number" : (isSkill ? "not a skill" : "not a stat"),
								isSkill ? "a skill name such as \"PRO_LEADERSHIP\"" : "STR, DEX, CON, INT, PER or CHR",
								"", "that requirement ignored; the rest of the spell loaded.", /*warn=*/true);
							continue;
						}
						const int need = it.value().get<int>();
						if ( need > 0 ) { out[key] = need; }
					}
				};
				readMap("stats", def.requireStats, false);
				readMap("skills", def.requireSkills, true);
			}
		}

		// Find the icon file once, here, where a mistake can be reported. A wrong path used to fall
		// back to the generic orb with nothing in the log, and the file was opened again on every
		// draw of every hotbar slot.
		if ( !def.icon.empty() )
		{
			if ( SAMErrors::relPathEscapes(def.icon) )
			{
				SAM_WARN(MOD, "Spell [" + def.id + "] icon path '" + def.icon + "' escapes the mod folder; "
					"ignoring it. The generic spell icon is used.");
			}
			else
			{
				def.iconResolved = SAMItems::resolveModImage(def.modPath, def.icon, "icon", def.id,
					"SPELLS", "spells/shadow_bolt.png", "the generic spell icon");
				if ( !def.iconResolved.empty() )
				{
					SAM_INFO(MOD, "Spell [" + def.id + "] custom icon -> " + def.iconResolved);
				}
			}
		}

		if ( def.payload.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/payload", "", "missing (required)",
				"a payload like \"force\" or \"fire\"", "add a \"payload\" field",
				"spell [" + def.id + "] not loaded.");
			continue;
		}
		if ( !listHas(payloadNames(), def.payload) )
		{
			const std::string sug = SAMErrors::suggest(def.payload, payloadNames());
			SAMErrors::reportSemantic(MOD, fileLabel, "/payload", def.payload, "not a known payload",
				"one of force/fire/lightning/cold/... (see spell.schema.json)",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"registered anyway; it will do nothing until casting is implemented.", /*warn=*/true);
		}

		const int id = s_nextSpellId++;
		def.numericId = id;
		s_registry[id] = def;

		SAM_INFO(MOD, "Registering spell: " + def.name + " [" + def.id + "] -> runtime id " + std::to_string(id));
		SAM_DEBUG(MOD, "  payload " + def.payload + ", projectile " + def.projectileType
			+ ", mana " + std::to_string(def.manaCost) + ", dmg " + std::to_string(def.damageMin)
			+ "-" + std::to_string(def.damageMax) + (def.startingSpell ? ", starting_spell" : ""));

		// Session 2: build the real in-engine spell so it's grantable + castable + in the UI.
		buildEngineSpell(s_registry[id]);
	}
}

void SAMSpells::clear()
{
	removeEngineSpells(); // free + unregister the engine spell_t's first (before we lose the ids)
	s_registry.clear();
	s_nextSpellId = SAM_SPELL_ID_BASE;
}

void SAMSpells::buildEngineSpell(const SAMSpellDef& def)
{
	const int id = def.numericId;
	if ( id < SAM_SPELL_ID_BASE ) { return; }
	if ( allGameSpells.find(id) != allGameSpells.end() ) { return; } // already built this cycle

	const std::string internalName = samSpellInternalName(def.id);

	// 1) Build the spell_t: a propulsion root element with one payload child (the shape
	//    castSpell/actmagic expect for a projectile spell).
	spell_t* spell = (spell_t*)malloc(sizeof(spell_t));
	if ( !spell ) { SAM_ERROR(MOD, "buildEngineSpell: malloc failed for " + def.id); return; }
	spellConstructor(spell, id); // zero-init + allGameSpells[id] = spell
	spell->needsDataFreed = 1;
	strncpy(spell->spell_internal_name, internalName.c_str(), sizeof(spell->spell_internal_name) - 1);
	spell->spell_internal_name[sizeof(spell->spell_internal_name) - 1] = '\0';
	spell->difficulty = (def.difficulty < 0 ? 0 : def.difficulty); // 0 = learnable by anyone (see below)
	spell->mana = (def.manaCost < 0 ? 0 : def.manaCost);
	spell->skillID = ( def.school == "mysticism" ) ? PRO_MYSTICISM
		: ( def.school == "thaumaturgy" ) ? PRO_THAUMATURGY : PRO_SORCERY;

	const bool trio = (def.projectileType == "missile_trio");
	const bool selfCast = (def.projectileType == "none");

	// Root (propulsion). A "none"/self spell gets a missile root too, so it casts like any other;
	// castSpell sees "none" and sends no bolt (from 3.14.1).
	spellElement_t* rootGlobal = trio ? &spellElement_missile_trio : &spellElement_missile;
	node_t* node = list_AddNodeLast(&spell->elements);
	node->element = copySpellElement(rootGlobal);
	node->size = sizeof(spellElement_t);
	node->deconstructor = &spellElementDeconstructor;
	spellElement_t* root = (spellElement_t*)node->element;
	root->node = node;
	if ( def.range > 0 ) { root->duration = def.range; } // v1.5.0: travel time in ticks = range (dead field until now)

	// Payload child (drives on-hit behavior + bolt sprite; damage overridden from the def).
	// A missile root MUST have a child element: actMagicMissile dereferences
	// elements.first->element on hit, so a childless bolt is a guaranteed crash. Every
	// schema payload maps in samPayloadElement(); if a future/unknown one doesn't, fall
	// back to 'force' so the bolt still casts safely instead of crashing on impact.
	spellElement_t* payloadGlobal = samPayloadElement(def.payload);
	if ( !payloadGlobal )
	{
		SAM_WARN(MOD, "buildEngineSpell: unknown payload '" + def.payload + "' for " + def.id
			+ " — falling back to 'force' so the bolt still casts.");
		payloadGlobal = samPayloadElement("force");
	}
	if ( payloadGlobal )
	{
		node = list_AddNodeLast(&root->elements);
		node->element = copySpellElement(payloadGlobal);
		node->size = sizeof(spellElement_t);
		node->deconstructor = &spellElementDeconstructor;
		spellElement_t* payload = (spellElement_t*)node->element;
		payload->node = node;
		// A written damage_max is the damage, 0 included (3.15.0): "damage_max": 0 used to keep the
		// payload's own damage, so a spell meant to do no harm hurt, and angered, what it hit.
		if ( def.damageMaxSet ) { payload->setDamage(std::max(0, def.damageMax)); }
	}
	else
	{
		SAM_ERROR(MOD, "buildEngineSpell: no payload element available for " + def.id
			+ " — leaving it inert (won't cast a working bolt) rather than crash on hit.");
	}
	(void)selfCast;

	// v1.5.0: resolve on_hit_effect to an engine effect slot so actMagicMissile can apply it on
	// impact (this revives the dead on_hit_* trio). A custom "ns:effect" resolves via SAMEffects;
	// a vanilla name (POISONED / EFF_POISONED) via SAMLua. Resolved here because buildAllEngineSpells
	// runs after every mod has loaded, so a spell can reference an effect from any mod.
	def.onHitEffectSlot = -1;
	if ( !def.onHitEffect.empty() )
	{
		int slot = SAMEffects::idForName(def.onHitEffect);
		if ( slot < 0 ) { slot = SAMLua::effectIdFromName(def.onHitEffect.c_str()); }
		if ( slot < 0 && def.onHitEffect.rfind("EFF_", 0) == 0 ) { slot = SAMLua::effectIdFromName(def.onHitEffect.c_str() + 4); }
		def.onHitEffectSlot = slot;
		if ( slot < 0 )
		{
			SAM_WARN(MOD, "spell '" + def.id + "' on_hit_effect '" + def.onHitEffect + "' is unknown — ignored. "
				"Use the effect's exact id (lowercase, with its namespace, e.g. \"mymod:plague\") or a vanilla name like EFF_POISONED.");
		}
		else
		{
			SAM_INFO(MOD, "spell '" + def.id + "' on_hit_effect '" + def.onHitEffect + "' -> effect slot " + std::to_string(slot));
		}
	}

	// 2) Tooltip/UI metadata so the spell lists with its name + a sane tooltip. spellItem_t
	//    is a private nested type, so we edit the map's default-inserted value in place.
	auto& si = ItemTooltips.spellItems[id];
	si.id = id;
	si.internalName = internalName;
	si.name = def.name;
	si.name_lowercase = toLowerStr(def.name);
	si.mana = spell->mana;
	si.skillID = spell->skillID; // the school the tooltip shows
	si.difficulty = 0;
	si.damage = def.damageMax;
	si.spellType = trio ? ItemTooltips_t::SPELL_TYPE_PROJECTILE_SHORT_X3
	                    : (selfCast ? ItemTooltips_t::SPELL_TYPE_SELF : ItemTooltips_t::SPELL_TYPE_PROJECTILE);
	si.spellTags.clear();
	if ( def.damageMax > 0 || def.damageMin > 0 ) { si.spellTags.insert(ItemTooltips_t::SPELL_TAG_DAMAGE); }
	if ( def.onHitEffectSlot >= 0 ) { si.spellTags.insert(ItemTooltips_t::SPELL_TAG_STATUS_EFFECT); }
	ItemTooltips.spellNameStringToSpellID[internalName] = id;

	// 3) Hover description. ItemTooltips_t::getSpellDescriptionText (mod_tools.cpp:2459)
	//    looks the text up as templates["template_desc_" + internalName], a vector of
	//    lines it joins with '\n', and falls back to the "no description" default when the
	//    key is absent. The `description` schema field was parsed but never reached that
	//    map, so custom spells always showed the fallback. Split on newlines to match the
	//    line-vector shape; erased again in removeEngineSpells() so a mod reload cannot
	//    leak stale entries.
	{
		const std::string descKey = "template_desc_" + internalName;
		if ( def.description.empty() )
		{
			ItemTooltips.templates.erase(descKey);
		}
		else
		{
			std::vector<std::string>& lines = ItemTooltips.templates[descKey];
			lines.clear();
			std::string line;
			std::istringstream descStream(def.description);
			while ( std::getline(descStream, line) )
			{
				if ( !line.empty() && line.back() == '\r' ) { line.pop_back(); }
				lines.push_back(line);
			}
		}
	}

	// School and learn requirements are in the line so a modder (and the test) can read what the game
	// took from the file; there is no other place either is shown outside a tooltip.
	std::string learnNote;
	for ( const auto& r : def.requireStats )  { learnNote += (learnNote.empty() ? "" : ", ") + r.first + " " + std::to_string(r.second); }
	for ( const auto& r : def.requireSkills ) { learnNote += (learnNote.empty() ? "" : ", ") + r.first + " " + std::to_string(r.second); }
	SAM_INFO(MOD, "Built spell_t for " + def.name + " -> allGameSpells[" + std::to_string(id) + "] (school " + def.school
		+ ", skill " + std::to_string(spell->skillID) + ", difficulty " + std::to_string(spell->difficulty)
		+ (learnNote.empty() ? std::string() : (", learn needs " + learnNote)) + ")");
}

void SAMSpells::buildAllEngineSpells()
{
	for ( const auto& kv : s_registry ) { buildEngineSpell(kv.second); }

#ifndef EDITOR
	// Roadmap #21 -- the REVERSE map. getSpellbookFromSpellID answers "which book teaches this
	// spell?" from ItemTooltips.spellItems[spellID].spellbookId, whose only vanilla writer is a
	// `for (i < NUMITEMS)` loop -- so it can never name a custom book. Derive it from the
	// spellbook_spell attribute the modder already declared, so the forward and reverse maps
	// cannot disagree. Runs here because by now custom items are resolved (loader) AND custom
	// spells are in spellItems (the loop above), and it re-runs on every data reload with them.
	//
	// Guard: claim a spell only if NOTHING already teaches it -- getSpellbookFromSpellID(id) ==
	// WOODEN_SHIELD is the engine's own "no book" sentinel, and it accounts for the vanilla
	// switch too, not just spellbookId. So a custom book can never displace a vanilla spell's
	// canonical book, and two custom books racing for one spell resolve first-registered-wins.
	for ( int itemId = SAM_ITEM_ID_BASE; itemId < NUM_ITEM_SLOTS; ++itemId )
	{
		if ( items[itemId].category != SPELLBOOK ) { continue; }
		if ( !items[itemId].hasAttribute("spellbook_spell") ) { continue; }
		const int spellId = items[itemId].attributes["spellbook_spell"];
		auto it = ItemTooltips.spellItems.find(spellId);
		if ( it == ItemTooltips.spellItems.end() ) { continue; }
		if ( getSpellbookFromSpellID(spellId) != WOODEN_SHIELD ) { continue; } // already taught
		it->second.spellbookId = itemId;
		SAM_INFO(MOD, "Reverse-mapped spell " + std::to_string(spellId)
			+ " -> custom spellbook item " + std::to_string(itemId) + ".");
	}
#endif
}

bool SAMSpells::grantCustomSpell(int player, const std::string& namespacedId)
{
	const SAMSpellDef* def = getSpellByName(namespacedId);
	if ( !def )
	{
		SAM_ERROR(MOD, "grant: unknown custom spell '" + namespacedId + "'.");
		return false;
	}
	if ( allGameSpells.find(def->numericId) == allGameSpells.end() )
	{
		SAM_ERROR(MOD, "grant: engine spell not built for '" + namespacedId + "' (id "
			+ std::to_string(def->numericId) + ") — cannot grant.");
		return false;
	}
	const bool ok = addSpell(def->numericId, player, true);
	if ( ok )
	{
		SAM_INFO(MOD, "Granted custom spell " + namespacedId + " to player " + std::to_string(player));
	}
	else
	{
		SAM_INFO(MOD, "Custom spell " + namespacedId + " not granted to player " + std::to_string(player)
			+ " (already known or non-local player).");
	}
	return ok;
}

/*-------------------------------------------------------------------------------
	The script API's spell operations. One copy for both runtimes: the Lua and JS twins of
	these used to drift (the numeric id path existed in the casters but not in the grant,
	custom spells came back under two different names).
-------------------------------------------------------------------------------*/
int SAMSpells::resolveSpellRef(const std::string& spell)
{
	// A numeric id as text. sam_get_tome_spell hands back a NUMBER and Lua turns it into "4"
	// on the way in, so "read what this book teaches, then grant it" needs this path.
	{
		bool digits = !spell.empty();
		for ( char c : spell ) { if ( c < '0' || c > '9' ) { digits = false; break; } }
		if ( digits )
		{
			if ( spell.size() > 9 ) { return -1; }   // past any id, and past what an int holds
			const int id = (int)strtol(spell.c_str(), nullptr, 10);
			return ( ItemTooltips.spellItems.find(id) != ItemTooltips.spellItems.end() ) ? id : -1;
		}
	}
	if ( spell.find(':') != std::string::npos )
	{
		const SAMSpellDef* def = getSpellByName(spell);
		return def ? def->numericId : -1;
	}
	const std::string lower = toLowerStr(spell);
	for ( const auto& kv : ItemTooltips.spellItems )
	{
		if ( kv.second.internalName == lower ) { return kv.first; }
	}
	return -1;
}

bool SAMSpells::hotbarOf(int player, std::vector<HotbarEntry>* out)
{
	if ( !out ) { return false; }
	out->clear();
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || !players[player]->isLocalPlayer() ) { return false; }
	auto& bar = players[player]->hotbar.slots();
	for ( int i = 0; i < static_cast<int>(NUM_HOTBAR_SLOTS); ++i )
	{
		const Uint32 uid = bar[i].item;
		if ( uid == 0 ) { continue; }
		const Item* it = uidToItem(uid);
		if ( !it ) { continue; }
		HotbarEntry e;
		e.slot = i;
		e.uid = static_cast<long long>(uid);
		if ( it->type == SPELL_ITEM )
		{
			int id = static_cast<int>(it->appearance);
			// the shapeshift twin of a vanilla spell carries 1000 + its id
			if ( id >= 1000 && id < 1000 + NUM_SPELLS ) { id -= 1000; }
			e.isSpell = true;
			e.type = id;
			e.name = scriptName(id);
		}
		else
		{
			const int type = static_cast<int>(it->type);
			e.isSpell = false;
			e.type = type;
			if ( type >= SAM_ITEM_ID_BASE )
			{
				const SAMItemDef* d = SAMItems::getItem(type);
				e.name = d ? d->id : std::string();
			}
			else if ( type >= 0 && type < NUMITEMS ) { e.name = itemNameStrings[type + 2]; }
		}
		out->push_back(e);
	}
	return true;
}

std::string SAMSpells::scriptName(int spellId)
{
	// A mod's spell answers with the id its JSON declared, so a script can compare it with its
	// own data instead of with the mangled internal name buildEngineSpell made up.
	if ( const SAMSpellDef* def = getSpell(spellId) )
	{
		if ( !def->id.empty() ) { return def->id; }
	}
	// allGameSpells, not getSpellFromID: that one asserts on an id nothing defines.
	auto it = allGameSpells.find(spellId);
	if ( it != allGameSpells.end() && it->second ) { return std::string(it->second->spell_internal_name); }
	return std::string();
}

namespace
{
	// The removal queue lives up here, above grantSpell, because a grant has to be able to
	// take an entry back off it: see the comment in grantSpell.
	struct SamPendingSpellRemoval { int player; int spellId; };
	std::vector<SamPendingSpellRemoval> s_pendingSpellRemovals;

	bool samPlayerKnowsSpell(int player, int spellId)
	{
		for ( node_t* node = players[player]->magic.spellList.first; node; node = node->next )
		{
			const spell_t* sp = (const spell_t*)node->element;
			if ( sp && sp->ID == spellId ) { return true; }
		}
		return false;
	}

	// Take a queued removal back off the queue, if one is waiting. True if there was one.
	bool samCancelPendingRemoval(int player, int spellId)
	{
		for ( auto it = s_pendingSpellRemovals.begin(); it != s_pendingSpellRemovals.end(); ++it )
		{
			if ( it->player == player && it->spellId == spellId )
			{
				s_pendingSpellRemovals.erase(it);
				return true;
			}
		}
		return false;
	}
}

bool SAMSpells::grantSpell(int player, int spellId)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || !stats[player] ) { return false; }
	// addSpell asserts on an id with no engine spell, so it is never handed one.
	if ( allGameSpells.find(spellId) == allGameSpells.end() )
	{
		SAM_ERROR(MOD, "grant: spell id " + std::to_string(spellId) + " has no engine spell; nothing granted.");
		return false;
	}
	const std::string name = scriptName(spellId);
	// addSpell only ever teaches a player who plays on this machine (spell.cpp:155-159): the
	// spell list and its spell item live there and nowhere else.
	if ( !players[player]->isLocalPlayer() )
	{
		SAMMpInventory::noteOwnerRefusal("sam_grant_spell", "player " + std::to_string(player)
			+ " does not play on this machine, so '" + name + "' cannot be taught here.", true, "notlocal");
		return false;
	}
	// A removal of this same spell is still waiting to be drained, so the player has not lost
	// it yet. Swapping a vanilla spell for a mod's own version is written as sam_remove_spell
	// then sam_grant_spell in one handler, and because the removal is only QUEUED (it has to
	// be: the engine frame the script is answering may be casting that very spell_t, see
	// queueRemoveSpell) addSpell below would refuse "already knows it" and the queued removal
	// would then take the spell away a frame later, leaving the player with neither. Taking
	// the removal back off the queue is the whole job: the spell is already in the list.
	// The queue is not drained here instead, because this is not the safe point for it.
	if ( samCancelPendingRemoval(player, spellId) && samPlayerKnowsSpell(player, spellId) )
	{
		SAM_INFO(MOD, "Granted spell " + name + " (id " + std::to_string(spellId) + ") to player "
			+ std::to_string(player) + " by cancelling the removal queued for it in the same frame.");
		return true;
	}
	// ignoreSkill: a script's grant is not a book being read, so no skill check. With that,
	// the only way addSpell says no is that the spell is already known (it tells the player so).
	if ( !addSpell(spellId, player, true) )
	{
		SAMMpInventory::noteOwnerRefusal("sam_grant_spell", "player " + std::to_string(player)
			+ " already knows '" + name + "'; nothing changed.", true, "known");
		return false;
	}
	SAM_INFO(MOD, "Granted spell " + name + " (id " + std::to_string(spellId) + ") to player " + std::to_string(player) + ".");
	return true;
}

namespace
{
	// A hotbar slot keeps an item uid plus a copy of the last item it held, which it uses to
	// re-bind a lookalike later. Clearing both is what the engine does when it takes a spell
	// off the bar (charclass.cpp:3882-3886).
	void samClearHotbarUid(int player, Uint32 uid)
	{
		auto& hotbar = players[player]->hotbar;
		for ( auto& slot : hotbar.slots() )
		{
			if ( slot.item == uid ) { slot.item = 0; slot.resetLastItem(); }
		}
		for ( auto& alternate : hotbar.slotsAlternate() )
		{
			for ( auto& slot : alternate )
			{
				if ( slot.item == uid ) { slot.item = 0; slot.resetLastItem(); }
			}
		}
	}
}

bool SAMSpells::queueRemoveSpell(int player, int spellId)
{
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || !stats[player] ) { return false; }
	const std::string name = scriptName(spellId);
	if ( !players[player]->isLocalPlayer() )
	{
		SAMMpInventory::noteOwnerRefusal("sam_remove_spell", "player " + std::to_string(player)
			+ " does not play on this machine, so '" + name + "' cannot be removed here.", true, "notlocal");
		return false;
	}
	if ( !samPlayerKnowsSpell(player, spellId) )
	{
		SAMMpInventory::noteOwnerRefusal("sam_remove_spell", "player " + std::to_string(player)
			+ " does not know '" + name + "'; nothing to remove.", true, "unknown");
		return false;
	}
	for ( const auto& q : s_pendingSpellRemovals )
	{
		if ( q.player == player && q.spellId == spellId ) { return true; }   // already queued; not an error
	}
	s_pendingSpellRemovals.push_back({ player, spellId });
	return true;
}

void SAMSpells::drainRemoveQueue()
{
	if ( s_pendingSpellRemovals.empty() ) { return; }

	// Swapped out first, like the item queue: anything a removal causes to be queued belongs
	// to the next frame.
	std::vector<SamPendingSpellRemoval> batch;
	batch.swap(s_pendingSpellRemovals);

	for ( const auto& q : batch )
	{
		const int p = q.player;
		if ( p < 0 || p >= MAXPLAYERS || !players[p] || !stats[p] || !players[p]->isLocalPlayer() ) { continue; }
		auto& magic = players[p]->magic;
		node_t* found = nullptr;
		for ( node_t* node = magic.spellList.first; node; node = node->next )
		{
			const spell_t* sp = (const spell_t*)node->element;
			if ( sp && sp->ID == q.spellId ) { found = node; break; }
		}
		if ( !found ) { continue; }   // ordinary play got there first
		spell_t* const sp = (spell_t*)found->element;

		// list_RemoveNode runs spellDeconstructor, which frees the spell_t (spell.cpp:612-650).
		// The player keeps three kinds of raw pointer to it outside the list: the selected
		// spell, the per-hotbar alternates and the quick-cast spell (player.hpp:1767-1771).
		// Casting through any of them after the free is a use-after-free, so they go first,
		// the way the engine itself drops a spell it takes away (charclass.cpp:4019-4027).
		if ( magic.selectedSpell() == sp )
		{
			magic.equipSpell(nullptr);
			magic.selected_spell_last_appearance = -1;
		}
		for ( unsigned c = 0; c < NUM_HOTBAR_ALTERNATES; ++c )
		{
			if ( magic.selected_spell_alternate[c] == sp ) { magic.selected_spell_alternate[c] = nullptr; }
		}
		if ( magic.quickCastSpell() == sp ) { magic.resetQuickCastSpell(); }

		// The spell item addSpell put in the backpack (spell.cpp:458), and its shapeshift twin,
		// whose appearance is 1000 + id for a vanilla spell (spell.cpp:375-377). Left behind,
		// either one sits in the bag and on the hotbar and casts nothing.
		std::vector<Uint32> itemUids;
		for ( node_t* node = stats[p]->inventory.first; node; node = node->next )
		{
			const Item* it = (const Item*)node->element;
			if ( !it || it->type != SPELL_ITEM ) { continue; }
			const bool plain = ( it->appearance == (Uint32)q.spellId );
			const bool shapeshift = ( q.spellId >= 0 && q.spellId < NUM_SPELLS
				&& it->appearance == (Uint32)(1000 + q.spellId) );
			if ( plain || shapeshift ) { itemUids.push_back(it->uid); }
		}
		for ( const Uint32 uid : itemUids )
		{
			samClearHotbarUid(p, uid);
			if ( Item* it = uidToItem(uid) ) { SAMItems::destroyNow(it, p); }
		}

		const std::string name = scriptName(q.spellId);
		list_RemoveNode(found);
		SAM_INFO(MOD, "Removed spell " + name + " from player " + std::to_string(p) + ".");
	}
}

namespace
{
	struct SamPendingPolymorph
	{
		unsigned int target;
		unsigned int caster;
		int duration;
		int level;        // a uid is only good on its own floor
		bool secret;
	};
	std::vector<SamPendingPolymorph> s_pendingPolymorphs;
}

void SAMSpells::queuePolymorph(unsigned int targetUid, unsigned int casterUid, int duration)
{
	if ( multiplayer == CLIENT || targetUid == 0 ) { return; }
	for ( const auto& q : s_pendingPolymorphs ) { if ( q.target == targetUid ) { return; } }   // one change per hit
	s_pendingPolymorphs.push_back({ targetUid, casterUid, duration, currentlevel, secretlevel });
}

void SAMSpells::drainPolymorphs()
{
	if ( s_pendingPolymorphs.empty() ) { return; }
	std::vector<SamPendingPolymorph> batch;
	batch.swap(s_pendingPolymorphs);
	if ( multiplayer == CLIENT ) { return; }
	for ( const auto& q : batch )
	{
		if ( q.level != currentlevel || q.secret != secretlevel ) { continue; }
		Entity* target = uidToEntity(q.target);
		if ( !target || (target->behavior != &actMonster && target->behavior != &actPlayer) ) { continue; }
		Stat* st = target->getStats();
		if ( !st || st->HP <= 0 ) { continue; }   // the hit itself killed it
		// The game's own rules from here: bosses, shopkeepers and the like are left alone ("had no
		// effect"), a monster's change is for good, a player's form lasts `duration`.
		spellEffectPolymorph(target, uidToEntity(q.caster), true, q.duration);
	}
}

void SAMSpells::clearRemoveQueue()
{
	s_pendingSpellRemovals.clear();
	s_pendingPolymorphs.clear();   // the same rule for a polymorph: a uid from the old run means nothing
}

void SAMSpells::removeEngineSpells()
{
	for ( const auto& kv : s_registry )
	{
		const int id = kv.first;
		auto it = allGameSpells.find(id);
		if ( it != allGameSpells.end() )
		{
			spell_t* spell = it->second;
			if ( spell )
			{
				if ( spell->sustain_node ) { list_RemoveNode(spell->sustain_node); }
				list_FreeAll(&spell->elements);
				if ( spell->needsDataFreed ) { free(spell); }
			}
			allGameSpells.erase(it);
		}
		ItemTooltips.spellItems.erase(id);
		ItemTooltips.spellNameStringToSpellID.erase(samSpellInternalName(kv.second.id));
		// Drop the hover-description template written by buildEngineSpell, so a mod
		// reload cannot leave a stale entry behind in the shared templates map.
		ItemTooltips.templates.erase("template_desc_" + samSpellInternalName(kv.second.id));
	}
}

int SAMSpells::count()
{
	return static_cast<int>(s_registry.size());
}

const SAMSpellDef* SAMSpells::getSpell(int spellId)
{
	auto it = s_registry.find(spellId);
	return (it != s_registry.end()) ? &it->second : nullptr;
}

const SAMSpellDef* SAMSpells::getSpellByName(const std::string& namespacedId)
{
	for ( const auto& kv : s_registry )
	{
		if ( kv.second.id == namespacedId )
		{
			return &kv.second;
		}
	}
	return nullptr;
}

std::string SAMSpells::unmetLearnRequirement(int spellId, int player)
{
	const SAMSpellDef* def = getSpell(spellId);
	if ( !def || (def->requireStats.empty() && def->requireSkills.empty()) ) { return std::string(); }
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || !players[player]->entity || !stats[player] )
	{
		return std::string();
	}
	Entity* me = players[player]->entity;
	Stat* st = stats[player];

	// Gear and effects count, as they do for the vanilla learn check (it reads the player's INT).
	for ( const auto& need : def->requireStats )
	{
		int have = 0;
		const char* word = "";
		if ( need.first == "STR" )      { have = me->getSTR(); word = "Strength"; }
		else if ( need.first == "DEX" ) { have = me->getDEX(); word = "Dexterity"; }
		else if ( need.first == "CON" ) { have = me->getCON(); word = "Constitution"; }
		else if ( need.first == "INT" ) { have = me->getINT(); word = "Intelligence"; }
		else if ( need.first == "PER" ) { have = me->getPER(); word = "Perception"; }
		else if ( need.first == "CHR" ) { have = me->getCHR(); word = "Charisma"; }
		else { continue; }
		if ( have < need.second )
		{
			return "You need " + std::to_string(need.second) + " " + word + " to learn " + def->name
				+ " (you have " + std::to_string(have) + ").";
		}
	}
	for ( const auto& need : def->requireSkills )
	{
		const int pro = SAMClasses::skillIdFromName(need.first);
		if ( pro < 0 ) { continue; }
		const int have = st->getModifiedProficiency(pro);
		if ( have < need.second )
		{
			// "PRO_LEADERSHIP" -> "Leadership"
			std::string word = need.first.rfind("PRO_", 0) == 0 ? need.first.substr(4) : need.first;
			for ( size_t i = 0; i < word.size(); ++i )
			{
				word[i] = (i == 0) ? (char)std::toupper((unsigned char)word[i]) : (char)std::tolower((unsigned char)word[i]);
			}
			return "You need " + word + " " + std::to_string(need.second) + " to learn " + def->name
				+ " (you have " + std::to_string(have) + ").";
		}
	}
	return std::string();
}

std::string SAMSpells::getIconPath(int spellId)
{
	// Resolved (and any problem reported) once when the spell loaded, so this is a plain read:
	// it runs for every spell slot on the hotbar every frame.
	const SAMSpellDef* def = getSpell(spellId);
	return def ? def->iconResolved : std::string();
}

bool SAMSpells::castFromMonster(Entity* caster, int spellId, const SamValue& at, std::string& why, Entity*& missile)
{
	why.clear();
	missile = nullptr;
	spell_t* spell = getSpellFromID(spellId);
	if ( !caster || !caster->getStats() || caster->getStats()->HP <= 0 || !spell ) { return false; }
	if ( !at.isMap() ) { why = "the third argument must be a table { uid } or { x, y }, with an optional charge."; return false; }
	for ( const auto& kv : at.map )
	{
		if ( kv.first != "uid" && kv.first != "x" && kv.first != "y" && kv.first != "charge" ) { why = "unknown option '" + kv.first + "' (uid, x, y, charge)."; return false; }
		if ( !kv.second.isNil() && !kv.second.isNumber() ) { why = kv.first + " must be a number."; return false; }
	}
	const auto has = [&at](const char* key) { const SamValue* v = at.get(key); return v && !v->isNil(); };
	if ( has("x") != has("y") || (has("uid") && has("x")) ) { why = "give either uid, or both x and y."; return false; }

	const long long charge = at.whole("charge", 0);
	if ( has("charge") && (charge < 1 || charge > 127) ) { why = "charge must be 1 to 127."; return false; }

	const bool touch = spell->rangefinder == RANGEFINDER_TOUCH || spell->rangefinder == RANGEFINDER_TOUCH_INTERACT;
	if ( spell->rangefinder == RANGEFINDER_TOUCH_WALL_TILE ) { why = "a creature cannot aim a spell that is cast on a wall."; return false; }
	if ( touch && !has("uid") ) { why = "this spell is cast on a creature or a thing: give its uid."; return false; }

	CastSpellProps_t props;
	double yaw = caster->yaw;
	if ( has("uid") )
	{
		const long long uid = at.whole("uid", 0);
		Entity* target = (uid > 0 && uid <= 0x7FFFFFFFLL) ? uidToEntity((Sint32)uid) : nullptr;
		if ( !target ) { why = "no entity uid " + std::to_string(uid) + "."; return false; }
		// The engine's own aim for a monster, which reads the target it is fighting.
		const auto fighting = caster->monsterTarget;
		caster->monsterTarget = target->getUID();
		const bool aimed = props.setToMonsterCast(caster, spellId);
		caster->monsterTarget = fighting;
		if ( !aimed ) { return false; }
		if ( target != caster ) { yaw = atan2(target->y - caster->y, target->x - caster->x); }
	}
	else
	{
		// The same reach as setToMonsterCast, stopping short of a wall. lineTrace writes the global `hit`.
		double dist = std::max<double>(64.0, spell->distance) + 16.0;
		if ( has("x") )
		{
			const double tx = at.whole("x", 0) * 16 + 8, ty = at.whole("y", 0) * 16 + 8;
			if ( tx < 0 || ty < 0 || tx >= map.width * 16 || ty >= map.height * 16 ) { why = "that tile is off the map."; return false; }
			const double dx = tx - caster->x, dy = ty - caster->y;
			if ( dx != 0.0 || dy != 0.0 ) { yaw = atan2(dy, dx); }
			dist = std::min(dist, sqrt(dx * dx + dy * dy));
		}
		const auto savedHit = hit;
		const double clear = lineTrace(nullptr, caster->x, caster->y, yaw, dist, 0, false);
		hit = savedHit;
		if ( clear < dist ) { dist = std::max(0.0, clear - 1.0); }
		props.caster_x = caster->x;
		props.caster_y = caster->y;
		props.target_x = caster->x + dist * cos(yaw);
		props.target_y = caster->y + dist * sin(yaw);
	}
	// What a player's focus sends when it is let go (Entity::handleEffects): the charge, and bit 7 for "finished".
	if ( charge > 0 ) { props.optionalData = (Uint8)(charge | (1 << 7)); }

	const real_t savedYaw = caster->yaw;
	caster->yaw = yaw;
	missile = castSpell(caster->getUID(), spell, false, true, false, &props);
	caster->yaw = savedYaw;
	return true;
}
