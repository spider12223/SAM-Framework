/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_items.cpp
	Desc: implementation of the custom item/weapon registry.

	Registers each custom item into Barony's `items[]` at a reserved slot (>= 5000).
	No `#ifndef EDITOR` needed: everything here touches only `items[]` + the list
	helpers, which exist in both the game and editor builds.

-------------------------------------------------------------------------------*/

// Barony headers pull in <windows.h>; stop it defining min()/max() macros that
// would break nlohmann/std. Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_items.hpp"
#include "sam_carry.hpp"
#ifndef EDITOR
#include "sam_sounds.hpp"   // an item's own sounds
#endif
#include "sam_workshop.hpp"
#include "sam_logger.hpp"
#include "sam_errors.hpp"
#include "sam_models.hpp" // custom .vox registration (appendModels / modelIndexForId)
#include "sam_races.hpp"     // limbModelPaths: race limb .vox files join the same model batch
#include "sam_monsters.hpp" // body-model resolution report
#include "sam_spells.hpp" // resolve "ns:spell" / vanilla spell-name payloads to ids
#include "sam_classes.hpp" // class appearance model paths (whole-body + heads) to append
#ifndef EDITOR
#include "sam_loot.hpp"    // the loot tables are keyed by the item ids this registry hands out: cleared with it (game only)
#endif
#include "nlohmann/json.hpp"

#include <map>
#include <string>
#include <utility>
#include <algorithm> // std::find -- beatitude_ac trait lookup in def.traits
#include <vector>
#include <cstdint>

#include "main.hpp"    // list_t/string_t, stringCopy, stringDeconstructor, list_* helpers
#include "items.hpp"   // items[], ItemGeneric, ItemType, Category, ItemEquippableSlot, NUM_ITEM_SLOTS
#ifndef EDITOR
#include "sam_net.hpp"               // item patches reach a joining client (see samItemsSendPatches)
#include "sam_rules.hpp"             // SAMRules::NetOp, the rules package's op table
#include "player.hpp"                // players[], inputs.getUIInteraction, inventoryUI
#include "stat.hpp"                  // stats[] equipment slots
#include "interface/interface.hpp"   // GenericGUI transmuteItemTarget
#include "mod_tools.hpp" // ItemTooltips.itemNameStringToItemID -- resolves "model_from_item" names
#include "entity.hpp"    // Entity::sprite, swapped by SAMWornAsTwin for the length of a placement
#include "sam_effects.hpp"      // an item's on_hit_effect: a custom effect id -> its slot
#ifndef EDITOR
#include "ui/GameUI.hpp"        // StatusEffectQueue_t: the display name of a vanilla effect, for the tooltip line
#endif
#include "sam_lua_runtime.hpp"  // SAMLua::effectIdFromName: the vanilla effect names
#endif

#include <fstream>
#include <sstream>
#include <cctype>     // std::toupper -- slotFromName/categoryFromName fold their own input
#include <cstring>
#include <cstdlib>
#include <set>

using nlohmann::json;

static const char* MOD = "ITEMS";

static std::map<int, SAMItemDef> s_registry;
static int s_nextItemId = SAM_ITEM_ID_BASE;

// "worn_like" for hats and masks: a mod model index -> the vanilla ItemType a hat or mask with
// that model is worn like. Only an item's OWN appended models go in (its "model" and each of its
// model_states), never a vanilla index: a placeholder or model_from_item index is the vanilla
// item's own, and mapping it would re-place every vanilla wearer of that item as well. Rebuilt
// by registerModModels, the one place mod model indices are handed out; dropped by clear().
static std::map<int, int> s_wornLikeBySprite;

// "attack_like": a weapon's own model index -> how it is held. [1] is the first-person view.
struct SamHeldLook { int like; int rest; int attack; };
static std::map<int, SamHeldLook> s_heldLooks[2];

// The weapons a mod's weapon can fight like: one of each kind the game knows. The bows come
// first, up to and including HEAVY_CROSSBOW.
struct SamAttackKind { const char* name; int type; const char* skill; };
static const SamAttackKind s_attackKinds[] = {
	{ "sling",          SLING,          "ranged" },
	{ "shortbow",       SHORTBOW,       "ranged" },
	{ "longbow",        LONGBOW,        "ranged" },
	{ "compound_bow",   COMPOUND_BOW,   "ranged" },
	{ "crossbow",       CROSSBOW,       "ranged" },
	{ "heavy_crossbow", HEAVY_CROSSBOW, "ranged" },
	{ "iron_spear",     IRON_SPEAR,     "polearm" },
	{ "steel_halberd",  STEEL_HALBERD,  "polearm" },
	{ "rapier",         RAPIER,         "sword" },
	{ "claymore_sword", CLAYMORE_SWORD, "sword" },
	{ "steel_flail",    STEEL_FLAIL,    "mace" },
	{ "tool_whip",      TOOL_WHIP,      "whip" },
};
static const SamAttackKind* attackKind(int type)
{
	for ( const SamAttackKind& k : s_attackKinds ) { if ( k.type == type ) { return &k; } }
	return nullptr;
}
static bool shootsLike(int type)
{
	const SamAttackKind* k = attackKind(type);
	return k && !strcmp(k->skill, "ranged");
}

// Resolved kit_ui paths, cached because the crafting panel asks for every role on EVERY
// frame: without this each open panel cost ~17 real file opens per frame per player, just
// to re-derive a string that cannot change until the next mod load. Dropped by clear().
static std::map<std::pair<int, std::string>, std::string> s_kitUiPathCache;
// Same story for icons: getIconPath is called per inventory/grid slot per frame, and each
// call was doing a real file open just to re-derive an unchanging string.
static std::map<int, std::string> s_iconPathCache;

// v0.7.0 Feature 5: sam_patch_item snapshots. items[id] is a live, persistent table
// (unlike class/monster stats, which are recomputed each construction), so a patch
// must capture the slot's originals and restore them on unload. Keyed by slot id;
// captured insert-if-absent so repeated patches never overwrite the true original.
struct SAMItemSaved
{
	int weight = 0, gold_value = 0, level = 0;
	Category category = WEAPON;
	ItemEquippableSlot item_slot = NO_EQUIP;
	std::string tooltip, nameId, nameUnid;
	std::map<std::string, Sint32> attributes;
};
static std::map<int, SAMItemSaved> s_itemPatches;

// The same slots AS THEY STAND AFTER THE PATCH, refreshed on every patchItem and when a client
// takes the host's table. s_itemPatches remembers what to put back on unload; this remembers what
// to put back after a vanilla data reload (/loaditems, initGameDatafiles), which rewrites every
// built-in slot from items.json and used to drop the one field a randomizer relies on: the level
// that lets an artifact roll as loot.
static std::map<int, SAMItemSaved> s_itemPatchedNow;

static void samSnapshotSlot(int id, SAMItemSaved& s)
{
	const ItemGeneric& slot = items[id];
	s.weight = slot.weight;
	s.gold_value = slot.gold_value;
	s.level = slot.level;
	s.category = slot.category;
	s.item_slot = slot.item_slot;
	s.tooltip = slot.tooltip;
	s.nameId = slot.getIdentifiedName();
	s.nameUnid = slot.getUnidentifiedName();
	s.attributes = slot.attributes;
}

static void samRestoreSlot(int id, const SAMItemSaved& s)
{
	ItemGeneric& slot = items[id];
	slot.weight = s.weight;
	slot.gold_value = s.gold_value;
	slot.level = s.level;
	slot.category = s.category;
	slot.item_slot = s.item_slot;
	slot.tooltip = s.tooltip;
	slot.setIdentifiedName(s.nameId);
	slot.setUnidentifiedName(s.nameUnid);
	slot.attributes = s.attributes;
}

/*-------------------------------------------------------------------------------
	Local helpers
-------------------------------------------------------------------------------*/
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

static std::string toForwardSlashes(std::string s)
{
	for ( char& c : s ) { if ( c == '\\' ) { c = '/'; } }
	return s;
}

static bool fileExists(const std::string& p)
{
	std::ifstream f(p.c_str(), std::ios::binary);
	return f.good();
}

// Resolve a mod-supplied image path to something the image loader can open.
//
// The DOCUMENTED form is relative to the mod folder ("items/images/foo.png"). But `model`
// and `model_fp` resolve a completely different way -- they go to loadVoxel as raw PhysFS
// logical paths and are never joined onto anything -- and PhysFS has the game root mounted
// too, so "mods/<folder>/foo.vox" happens to work for a hand-installed mod. A modder who
// copies that prefix style onto `icon` gets <mod>/mods/<folder>/foo.png here: the prefix
// doubles, nothing is found, and the icon silently stays vanilla with no diagnostic at all.
//
// So try the documented form, tolerate the PhysFS form, and warn when the second one is what
// worked -- because that spelling also breaks the MODELS on a Workshop install, where the
// content directory is not <Barony>/mods/<folder>.
static std::string samResolveModImage(const std::string& modPath, const std::string& rel,
	const char* field, const std::string& ownerId, const char* module = "ITEMS",
	const char* example = "items/images/foo.png", const char* fallback = "the default icon")
{
	if ( rel.empty() ) { return std::string(); }
	auto collapse = [](const std::string& in) {
		std::string out; out.reserve(in.size());
		for ( char c : in )
		{
			if ( c == '/' && !out.empty() && out.back() == '/' ) { continue; }
			out.push_back(c);
		}
		return out;
	};

	const std::string want = collapse(toForwardSlashes(joinPath(modPath, rel)));
	if ( fileExists(want) ) { return want; }

#ifndef EDITOR
	const std::string logical = collapse(toForwardSlashes(rel));
	if ( const char* realDir = PHYSFS_getRealDir(logical.c_str()) )
	{
		const std::string alt = collapse(toForwardSlashes(joinPath(realDir, logical)));
		if ( fileExists(alt) )
		{
			SAM_WARN(module, "[" + ownerId + "] " + field + " '" + rel + "' was found from the "
				"game folder, not your mod folder. These paths are relative to your mod, so drop "
				"the leading \"mods/<your folder>/\". It works today only because you installed "
				"the mod by hand -- on a Steam Workshop install this path will not exist.");
			return alt;
		}
	}
#endif
	SAM_WARN(module, "[" + ownerId + "] " + field + " '" + rel + "' was not found (looked for '"
		+ want + "'). The path is relative to your mod folder: for a file at "
		"<your mod>/" + example + " write \"" + example + "\". Using " + fallback + ".");
	return std::string();
}

// Valid enum-name lists (for validation + "did you mean?" suggestions). Kept in
// step with categoryFromName/slotFromName below and with item.schema.json.
static const std::vector<std::string>& validCategoryNames()
{
	static const std::vector<std::string> v = {
		"WEAPON", "ARMOR", "AMULET", "POTION", "SCROLL", "MAGICSTAFF", "RING",
		"SPELLBOOK", "GEM", "THROWN", "TOOL", "FOOD", "BOOK", "SPELL_CAT", "TOME_SPELL"
	};
	return v;
}
static const std::vector<std::string>& validSlotNames()
{
	static const std::vector<std::string> v = {
		"EQUIPPABLE_IN_SLOT_WEAPON", "EQUIPPABLE_IN_SLOT_SHIELD", "EQUIPPABLE_IN_SLOT_MASK",
		"EQUIPPABLE_IN_SLOT_HELM", "EQUIPPABLE_IN_SLOT_GLOVES", "EQUIPPABLE_IN_SLOT_BOOTS",
		"EQUIPPABLE_IN_SLOT_BREASTPLATE", "EQUIPPABLE_IN_SLOT_CLOAK", "EQUIPPABLE_IN_SLOT_AMULET",
		"EQUIPPABLE_IN_SLOT_RING", "NO_EQUIP"
	};
	return v;
}
static bool listContains(const std::vector<std::string>& v, const std::string& s)
{
	for ( const std::string& x : v ) { if ( x == s ) { return true; } }
	return false;
}

// Case-folded HERE rather than at each call site. The bindings fold `category` before handing it
// over and do not fold `slot`, so a
// perfectly ordinary lowercase "equippable_in_slot_weapon" was refused as a typo. Folding inside
// makes the contract "a name, in any case" for every caller, the loader included, instead of
// something each one has to remember.
static std::string samFoldName(const std::string& s)
{
	std::string o;
	o.reserve(s.size());
	for ( char c : s ) { o += (char)std::toupper((unsigned char)c); }
	return o;
}

static Category categoryFromName(const std::string& nIn)
{
	const std::string n = samFoldName(nIn);   // see slotFromName: the caller should not have to
	if ( n == "WEAPON" ) { return WEAPON; }
	if ( n == "ARMOR" ) { return ARMOR; }
	if ( n == "AMULET" ) { return AMULET; }
	if ( n == "POTION" ) { return POTION; }
	if ( n == "SCROLL" ) { return SCROLL; }
	if ( n == "MAGICSTAFF" ) { return MAGICSTAFF; }
	if ( n == "RING" ) { return RING; }
	if ( n == "SPELLBOOK" ) { return SPELLBOOK; }
	if ( n == "GEM" ) { return GEM; }
	if ( n == "THROWN" ) { return THROWN; }
	if ( n == "TOOL" ) { return TOOL; }
	if ( n == "FOOD" ) { return FOOD; }
	if ( n == "BOOK" ) { return BOOK; }
	if ( n == "SPELL_CAT" ) { return SPELL_CAT; }
	if ( n == "TOME_SPELL" ) { return TOME_SPELL; }
	// NOT `return WEAPON`. A fallback that is a real value is worse than an error: patching an
	// item with a category this did not recognise turned armour into a weapon and reported
	// success. -1 means "not a category", and the caller refuses.
	return (Category)(-1);
}

// Reverse of categoryFromName: Category enum value -> name string. Exposed via SAMItems so
// scripts (sam_get_item_category) can read an item's category, e.g. "reward identifying a GEM".
std::string SAMItems::categoryName(int category)
{
	switch ( (Category)category )
	{
		case WEAPON:     return "WEAPON";
		case ARMOR:      return "ARMOR";
		case AMULET:     return "AMULET";
		case POTION:     return "POTION";
		case SCROLL:     return "SCROLL";
		case MAGICSTAFF: return "MAGICSTAFF";
		case RING:       return "RING";
		case SPELLBOOK:  return "SPELLBOOK";
		case GEM:        return "GEM";
		case THROWN:     return "THROWN";
		case TOOL:       return "TOOL";
		case FOOD:       return "FOOD";
		case BOOK:       return "BOOK";
		case SPELL_CAT:  return "SPELL_CAT";
		case TOME_SPELL: return "TOME_SPELL";
		default:         return "";
	}
}

static ItemEquippableSlot slotFromName(const std::string& nIn)
{
	const std::string n = samFoldName(nIn);
	if ( n == "EQUIPPABLE_IN_SLOT_WEAPON" ) { return EQUIPPABLE_IN_SLOT_WEAPON; }
	if ( n == "EQUIPPABLE_IN_SLOT_SHIELD" ) { return EQUIPPABLE_IN_SLOT_SHIELD; }
	if ( n == "EQUIPPABLE_IN_SLOT_MASK" ) { return EQUIPPABLE_IN_SLOT_MASK; }
	if ( n == "EQUIPPABLE_IN_SLOT_HELM" ) { return EQUIPPABLE_IN_SLOT_HELM; }
	if ( n == "EQUIPPABLE_IN_SLOT_GLOVES" ) { return EQUIPPABLE_IN_SLOT_GLOVES; }
	if ( n == "EQUIPPABLE_IN_SLOT_BOOTS" ) { return EQUIPPABLE_IN_SLOT_BOOTS; }
	if ( n == "EQUIPPABLE_IN_SLOT_BREASTPLATE" ) { return EQUIPPABLE_IN_SLOT_BREASTPLATE; }
	if ( n == "EQUIPPABLE_IN_SLOT_CLOAK" ) { return EQUIPPABLE_IN_SLOT_CLOAK; }
	if ( n == "EQUIPPABLE_IN_SLOT_AMULET" ) { return EQUIPPABLE_IN_SLOT_AMULET; }
	if ( n == "EQUIPPABLE_IN_SLOT_RING" ) { return EQUIPPABLE_IN_SLOT_RING; }
	// NO_EQUIP is a real, declarable slot meaning "cannot be worn", and it is the DEFAULT for any
	// item that does not name one (see the loader). It has to be accepted by name -- rejecting it
	// made every non-equippable item log an error on every load.
	if ( n == "NO_EQUIP" ) { return NO_EQUIP; }
	// Anything else is NOT a slot. This used to fall back to NO_EQUIP, which is a real value, so
	// a typo in a patch silently made the item unequippable and the call still answered true.
	return (ItemEquippableSlot)(-1);
}

// The registration sites all want the same thing: keep working, but stop being silent.
// Returns the default and logs once per bad value, naming the field and the item.
static Category categoryOrDefault(const std::string& n, const std::string& who)
{
	const Category c = categoryFromName(n);
	if ( (int)c >= 0 ) { return c; }
	// An item that declares NO category at all is not a typo, it is a JSON that left the field
	// out. Keep the old default quietly for that; only a value that was actually WRITTEN and is
	// wrong deserves the complaint below.
	if ( n.empty() ) { return WEAPON; }
	SAM_ERROR(MOD, "Item [" + who + "] declares category '" + n + "', which is not one of the"
		" valid categories. Treating it as WEAPON, which is probably not what you meant --"
		" fix the category and the tooltip and the equip slot will follow.");
	return WEAPON;
}

static ItemEquippableSlot slotOrDefault(const std::string& n, const std::string& who)
{
	const ItemEquippableSlot s = slotFromName(n);
	if ( (int)s >= 0 ) { return s; }
	SAM_ERROR(MOD, "Item [" + who + "] declares slot '" + n + "', which is not one of the valid"
		" EQUIPPABLE_IN_SLOT_* names. Treating it as not equippable.");
	return NO_EQUIP;
}


static std::string samLower(const std::string& in)
{
	std::string out = in;
	for ( char& c : out ) { c = (char)std::tolower((unsigned char)c); }
	return out;
}

// A vanilla item whose model + inventory icon we clone as a placeholder, so a
// custom item renders safely if ever spawned (real custom models are post-launch).
static ItemType templateForCategory(Category cat)
{
	switch ( cat )
	{
		case WEAPON:     return IRON_SWORD;
		case ARMOR:      return LEATHER_BREASTPIECE;
		case AMULET:     return AMULET_POISONRESISTANCE;
		case POTION:     return POTION_WATER;
		case SCROLL:     return SCROLL_BLANK;
		case MAGICSTAFF: return MAGICSTAFF_LIGHT;
		case RING:       return RING_ADORNMENT;
		case SPELLBOOK:  return SPELLBOOK_LIGHT;
		case GEM:        return GEM_ROCK;
		case THROWN:     return BRONZE_TOMAHAWK;
		case TOOL:       return TOOL_TORCH;
		case FOOD:       return FOOD_BREAD;
		case BOOK:       return READABLE_BOOK;
		default:         return IRON_SWORD;
	}
}

// A vanilla item matching a DECLARED weapon skill. This drives both the placeholder model
// and -- more importantly -- the cloned TOOLTIP, because Barony's tooltip renderer works out
// which skill to name by substring-matching the tooltip KEY ("tooltip_axe" -> Axe). Cloning
// iron_sword for every weapon is what made every custom weapon claim "Sword Damage" and
// sword-skill scaling regardless of what it actually was.
// Returns -1 when the mod declared nothing, so the caller keeps its slot/category choice.
static int templateForWeaponSkill(const std::string& skill)
{
	if ( skill == "axe" )     { return IRON_AXE; }
	if ( skill == "mace" )    { return IRON_MACE; }
	if ( skill == "polearm" ) { return IRON_SPEAR; }
	if ( skill == "sword" )   { return IRON_SWORD; }
	return -1; // unset or unrecognised: keep the slot/category pick
}

// A vanilla item whose model + inventory icon match an EQUIP SLOT, so a custom
// equippable renders as the right KIND of gear. This takes priority over
// templateForCategory for equippable items: the category "ARMOR" covers shields,
// helms, breastplates, boots, gloves and cloaks, so a category-only placeholder
// makes e.g. a shield clone a breastplate model -- which renders as a misshapen
// blob ("rock") in the shield hand. Selecting by slot fixes that.
static ItemType templateForSlot(ItemEquippableSlot eslot)
{
	switch ( eslot )
	{
		case EQUIPPABLE_IN_SLOT_WEAPON:      return IRON_SWORD;
		case EQUIPPABLE_IN_SLOT_SHIELD:      return WOODEN_SHIELD;
		case EQUIPPABLE_IN_SLOT_HELM:        return LEATHER_HELM;
		case EQUIPPABLE_IN_SLOT_BREASTPLATE: return LEATHER_BREASTPIECE;
		case EQUIPPABLE_IN_SLOT_GLOVES:      return GLOVES;
		case EQUIPPABLE_IN_SLOT_BOOTS:       return LEATHER_BOOTS;
		case EQUIPPABLE_IN_SLOT_CLOAK:       return CLOAK;
		case EQUIPPABLE_IN_SLOT_MASK:        return TOOL_BLINDFOLD;
		case EQUIPPABLE_IN_SLOT_AMULET:      return AMULET_POISONRESISTANCE;
		case EQUIPPABLE_IN_SLOT_RING:        return RING_ADORNMENT;
		default:                             return IRON_SWORD; // NO_EQUIP: caller uses category
	}
}

#ifndef EDITOR
// Resolve a vanilla ItemType NAME (e.g. "SILVER_SHIELD", case-insensitive) to its
// numeric type via Barony's item-name map, or -1 if unknown. Lets a modder pick the
// exact vanilla 3D model their custom item clones ("model_from_item"). Game-only
// (ItemTooltips is not populated in the editor build).
static int vanillaItemTypeFromName(const std::string& n)
{
	if ( n.empty() ) { return -1; }
	std::string lower = n;
	for ( char& c : lower ) { c = (char)std::tolower((unsigned char)c); }
	auto it = ItemTooltips.itemNameStringToItemID.find(lower);
	if ( it != ItemTooltips.itemNameStringToItemID.end() ) { return it->second; }
	return -1;
}
#endif

// Deep-copy a source item's inventory-image list into dest, allocating fresh
// nodes so the two lists never alias (mirrors ItemTooltips_t::readItemsFromFile).
static void deepCopyImages(list_t& dest, const list_t& src)
{
	list_FreeAll(&dest);
	dest.first = nullptr;
	dest.last = nullptr;
	for ( node_t* node = src.first; node != nullptr; node = node->next )
	{
		string_t* srcStr = static_cast<string_t*>(node->element);
		string_t* s = static_cast<string_t*>(malloc(sizeof(string_t)));
		if ( !s ) { continue; }
		const size_t len = 64;
		s->data = static_cast<char*>(malloc(sizeof(char) * len));
		if ( !s->data ) { free(s); continue; }
		memset(s->data, 0, sizeof(char) * len);
		s->lines = 1;
		node_t* n = list_AddNodeLast(&dest);
		n->element = s;
		n->deconstructor = &stringDeconstructor;
		n->size = sizeof(string_t);
		s->node = n;
		if ( srcStr && srcStr->data )
		{
			stringCopy(s->data, srcStr->data, len - 1, strlen(srcStr->data));
		}
	}
}

// The tooltip key for a custom item. It MUST BEGIN WITH the vanilla category key it was
// cloned from (tooltip_sword, tooltip_armor_breastpiece, tooltip_offhand, ...) because the
// tooltip renderer (mod_tools.cpp ItemTooltips_t::formatItemIcon) fills in the numeric rows
// (%+d ATK, AC, ...) only when the item's tooltip key SUBSTRING-matches one of those category
// names. A bare "tooltip_sam_<id>" matched none of them, so every value row rendered as the
// literal "%+d" format string (reported: "%+d Sword Damage" on custom weapons/shields).
// Appending "__sam_<sanitized id>" keeps the key unique per custom item while preserving the
// category prefix the renderer keys off.
static std::string samTooltipKeyFor(const std::string& srcKey, const std::string& itemStrId)
{
	std::string ttKey = srcKey.empty() ? std::string("tooltip_default") : srcKey;
	ttKey += "__sam_";
	for ( char c : itemStrId )
	{
		const bool ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9');
		ttKey += ok ? c : '_';
	}
	return ttKey;
}

#ifndef EDITOR
// An effect as a tooltip names it. `written` is what the modder wrote, for one without a display name.
static std::string samEffectName(int slot, const std::string& written)
{
	std::string name;
	if ( const SAMEffectDef* custom = SAMEffects::get(slot) ) { name = custom->name; }
	if ( name.empty() )
	{
		auto& all = StatusEffectQueue_t::StatusEffectDefinitions_t::allEffects;
		auto vanilla = all.find(slot);
		if ( vanilla != all.end() ) { name = vanilla->second.name; }
	}
	if ( name.empty() )
	{
		name = written;   // "EFF_SLOW" -> "slow"
		if ( name.rfind("EFF_", 0) == 0 ) { name.erase(0, 4); }
		for ( char& c : name ) { c = (c == '_') ? ' ' : (char)std::tolower((unsigned char)c); }
	}
	return name;
}

// The tooltip line for a weapon's on_hit_effect: "25% chance on hit: [Slowed] for 5s", or
// "On hit: [Slowed] for 5s" when it lands every time. Static like vanilla's "+10% [Bleed] chance
// on hit": it states what the item declares, not what a target's immunities will allow. The
// [brackets] are the tooltip's own highlight for a status name. Empty when there is nothing to say.
static std::string samOnHitTooltipLine(const SAMItemDef& def)
{
	if ( def.onHitEffectSlot < 0 || def.onHitChance == 0.0 ) { return std::string(); }

	const std::string name = samEffectName(def.onHitEffectSlot, def.onHitEffect);
	std::string line;
	if ( def.onHitChance > 0.0 && def.onHitChance < 1.0 )
	{
		const int pct = std::max(1, (int)(def.onHitChance * 100.0 + 0.5));
		line = std::to_string(pct) + "% chance on hit: ";
	}
	else
	{
		line = "On hit: ";
	}
	line += "[" + name + "]";

	const int ticks = SAMItems::onHitDurationTicks(def);
	if ( ticks > 0 )
	{
		const int tenths = (ticks * 10 + TICKS_PER_SECOND / 2) / TICKS_PER_SECOND; // rounded to 0.1 s
		line += " for " + std::to_string(tenths / 10);
		if ( tenths % 10 != 0 ) { line += "." + std::to_string(tenths % 10); }
		line += "s";
	}
	return line;
}

// Give a custom item a REAL hover tooltip. The key: clone the vanilla CATEGORY template
// (tooltip_sword, tooltip_armor_breastpiece, tooltip_potion_water, ...) -- NOT the bare
// "tooltip_default". Only the category template carries the ATK / stat-bonus / durability
// rows and the weight+value footer, so cloning tooltip_default (as we used to) left the
// item with none of its details. We pick the same vanilla item we already clone visuals
// from, so the tooltip layout matches the item's kind. This is called at registration
// AND re-called after any vanilla tooltip reload (readTooltipsFromFile) clears the map.
static void injectCustomTooltip(int id, const SAMItemDef& def)
{
	const Category cat = categoryOrDefault(def.category, def.id);
	const ItemEquippableSlot eslot = slotOrDefault(def.slot, def.id);
	// A declared weapon skill wins over both, because it decides the tooltip key and so the
	// skill the tooltip names. Falls back to the slot/category pick when nothing is declared.
	// Gated on the equip slot: weapon_skill means nothing on a shield or a helm, and letting
	// it through would clone a sword's model onto one.
	const int samSkillTmpl = ( eslot == EQUIPPABLE_IN_SLOT_WEAPON )
		? templateForWeaponSkill(def.weaponSkill) : -1;
	ItemType tmpl = def.attackLike > 0 ? (ItemType)def.attackLike : ( samSkillTmpl >= 0 )
		? (ItemType)samSkillTmpl
		: ( (eslot != NO_EQUIP) ? templateForSlot(eslot) : templateForCategory(cat) );

	// A mask defaults to cloning TOOL_BLINDFOLD, whose tooltip carries NO AC row -- so a custom
	// mask that declares beatitude_ac would gain AC mechanically (the engine arm) but show none
	// in its tooltip, and a tester reads that as broken. When the trait is set, clone the tooltip
	// from a real AC-bearing mask instead. TOOLTIP ONLY: this local override never reaches the
	// model/icon path (templateForSlot is called separately there), so an existing custom mask's
	// appearance is untouched.
	if ( eslot == EQUIPPABLE_IN_SLOT_MASK
		&& std::find(def.traits.begin(), def.traits.end(), std::string("beatitude_ac")) != def.traits.end() )
	{
		tmpl = MASK_STEEL_VISOR;
	}

	std::string srcKey = (tmpl >= 0 && tmpl < NUMITEMS) ? items[tmpl].tooltip : std::string();
	if ( srcKey.empty() || !ItemTooltips.tooltips.count(srcKey) )
	{
		srcKey = "tooltip_default";
	}
	if ( !ItemTooltips.tooltips.count(srcKey) )
	{
		items[id].tooltip = "tooltip_default"; // tooltips not loaded yet; nothing to clone
		return;
	}

	// Copy the fully-resolved category template (its templates are already expanded into
	// concrete lines at parse time), then swap in the item's own description if it has one.
	auto ttCopy = ItemTooltips.tooltips[srcKey];
	if ( !def.description.empty() )
	{
		ttCopy.descriptionText.clear();
		std::istringstream bs(def.description);
		std::string bl;
		while ( std::getline(bs, bl) ) { ttCopy.descriptionText.push_back(bl); }
		if ( ttCopy.descriptionText.empty() ) { ttCopy.descriptionText.push_back(def.description); }
	}
	// A weapon that puts an effect on its target says so, right under the stock "+10% [Bleed]"
	// style effect lines (or after the attributes text, or last, on a template without them). The
	// tag is our own: the renderer passes a tag it has no rule for through unchanged.
	{
		const std::string onHitLine = samOnHitTooltipLine(def);
		if ( !onHitLine.empty() )
		{
			const std::string tag = "sam_on_hit";
			ttCopy.detailsText[tag] = { onHitLine };
			auto& order = ttCopy.detailsTextInsertOrder;
			order.erase(std::remove(order.begin(), order.end(), tag), order.end());
			auto at = std::find(order.begin(), order.end(), std::string("weapon_base_effects"));
			if ( at == order.end() ) { at = std::find(order.begin(), order.end(), std::string("attributes_text")); }
			if ( at != order.end() ) { ++at; }
			order.insert(at, tag);
		}
	}
	// What it gives while worn comes last, under the game's own heading for that.
	std::vector<std::string> gives = SAMWorn::lines(def.whileWorn, &samEffectName);
	if ( !gives.empty() )
	{
		if ( !ttCopy.detailsText.count("when_equipped") ) { gives.insert(gives.begin(), "\nWhen equipped:"); }
		ttCopy.detailsText["sam_while_worn"] = gives;
		ttCopy.detailsTextInsertOrder.push_back("sam_while_worn");
	}
	const std::string ttKey = samTooltipKeyFor(srcKey, def.id);
	ItemTooltips.tooltips[ttKey] = std::move(ttCopy);
	items[id].tooltip = ttKey;
}
#endif

// Write one parsed def into a specific items[] slot. Used both by the ordinary
// load-order allocator below and by the framework's own built-ins, which must land
// on a FIXED id rather than one that moves with the user's mod list.
static bool registerItemAt(int id, SAMItemDef def)
{
	def.numericId = id;

	const Category cat = categoryOrDefault(def.category, def.id);
	const ItemEquippableSlot eslot = slotOrDefault(def.slot, def.id);
	ItemGeneric& slot = items[id];

	// Placeholder visuals cloned from a vanilla item. For an EQUIPPABLE item pick
	// the template by its equip slot (a shield clones a shield, boots clone boots,
	// ...) so it renders as the right kind of gear; otherwise fall back to a
	// category-appropriate template.
	// A declared weapon skill wins over both, because it decides the tooltip key and so the
	// skill the tooltip names. Falls back to the slot/category pick when nothing is declared.
	// Gated on the equip slot: weapon_skill means nothing on a shield or a helm, and letting
	// it through would clone a sword's model onto one.
	const int samSkillTmpl = ( eslot == EQUIPPABLE_IN_SLOT_WEAPON )
		? templateForWeaponSkill(def.weaponSkill) : -1;
	const ItemType tmpl = def.attackLike > 0 ? (ItemType)def.attackLike : ( samSkillTmpl >= 0 )
		? (ItemType)samSkillTmpl
		: ( (eslot != NO_EQUIP) ? templateForSlot(eslot) : templateForCategory(cat) );
	slot.index = items[tmpl].index;
	slot.fpindex = items[tmpl].fpindex;
	slot.indexShort = items[tmpl].indexShort;
	slot.variations = 1;
	deepCopyImages(slot.images, items[tmpl].images);

#ifndef EDITOR
	// Explicit 3D-model source: clone the model (world + first-person + inventory icon)
	// from a NAMED vanilla item, so a modder can pick exactly which vanilla model their
	// custom item wears -- e.g. "model_from_item": "SILVER_SHIELD". This overrides the
	// slot/category placeholder above, and is in turn overridden by an explicit "model"
	// .vox (registerModModels runs later and wins). A per-item "icon" PNG (below) still
	// overrides the 2D icon if present.
	int samModelSrc = -1; // the vanilla item model_from_item resolved to, for worn_like below
	if ( !def.modelFromItem.empty() )
	{
		const int src = vanillaItemTypeFromName(def.modelFromItem);
		if ( src >= 0 && src < NUMITEMS )
		{
			samModelSrc = src;
			slot.index      = items[src].index;
			slot.fpindex    = items[src].fpindex;
			slot.indexShort = items[src].indexShort;
			deepCopyImages(slot.images, items[src].images);
			SAM_INFO(MOD, "Item [" + def.id + "] model_from_item '" + def.modelFromItem
				+ "' -> vanilla type " + std::to_string(src) + " (model index " + std::to_string(items[src].index) + ")");
			// These change model in the middle of an attack, and a borrowed model brings only its own.
			const bool swaps = shootsLike(def.attackLike) || def.attackLike == TOOL_WHIP || def.attackLike == STEEL_FLAIL;
			const bool bothBows = shootsLike(src) && shootsLike(def.attackLike)
				&& src != CROSSBOW && src != HEAVY_CROSSBOW && def.attackLike != CROSSBOW && def.attackLike != HEAVY_CROSSBOW;
			if ( swaps && src != def.attackLike && !bothBows && def.model.empty() )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] attacks like '" + attackKind(def.attackLike)->name + "' but borrows the model of '"
					+ def.modelFromItem + "', so it changes into another weapon while it attacks. Borrow the same weapon's model, or "
					"give the item its own \"model\".");
			}
		}
		else
		{
			SAM_WARN(MOD, "Item [" + def.id + "] model_from_item '" + def.modelFromItem
				+ "' is not a known vanilla ItemType -- using the placeholder model.");
		}
	}

	// "worn_like": which vanilla item the body wears this one like (see SAMItemDef::wornLike).
	// A hat or mask uses it only for its OWN model; one without an own model already wears the
	// vanilla model it borrowed and sits where that item sits. Gloves and boots always end up
	// with a vanilla pair, because the engine picks the arm and leg models from a list of
	// vanilla types and does nothing at all for a custom one: the arm keeps whatever model it
	// had, and while a weapon is held its bent-arm step adds 2 to that model every tick.
	def.wornLikeType = -1;
	{
		const bool samHead = ( eslot == EQUIPPABLE_IN_SLOT_HELM || eslot == EQUIPPABLE_IN_SLOT_MASK );
		const bool samHandsFeet = ( eslot == EQUIPPABLE_IN_SLOT_GLOVES || eslot == EQUIPPABLE_IN_SLOT_BOOTS );
		if ( !def.wornLike.empty() )
		{
			const int twin = vanillaItemTypeFromName(def.wornLike);
			if ( twin < 0 || twin >= NUMITEMS )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] worn_like '" + def.wornLike
					+ "' is not a known vanilla ItemType (for example HAT_BOUNTYHUNTER), so it is ignored.");
			}
			else if ( !samHead && !samHandsFeet )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] worn_like only works on a hat, mask, gloves or boots, and this item's slot is "
					+ def.slot + ", so it is ignored.");
			}
			else if ( items[twin].item_slot != eslot )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] worn_like '" + def.wornLike + "' is worn in a different slot from this item ("
					+ def.slot + "). Name a vanilla item from the same slot. Ignored.");
			}
			else if ( samHead && def.model.empty() && def.modelStates.empty()
				&& ( samModelSrc == TOOL_GLASSES || samModelSrc == MONOCLE ) )
			{
				// The one borrowed model that does NOT sit like its source: the game wears glasses
				// and the monocle as separate worn models it picks by item TYPE, so a mask that
				// borrows their model shows the floor model at the ordinary mask spot.
				SAM_WARN(MOD, "Item [" + def.id + "] worn_like '" + def.wornLike + "' has no effect: this mask borrows the "
					+ def.modelFromItem + " model, which is the one on the floor. The game wears glasses and the monocle as "
					"separate models it picks by item type, so this mask shows the floor model at the usual mask spot. "
					"To sit like them, give the item its own \"model\" and keep worn_like.");
			}
			else if ( samHead && def.model.empty() && def.modelStates.empty() )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] worn_like '" + def.wornLike + "' has no effect: this item has no \"model\" or "
					"\"model_states\" of its own, so it wears the model it borrows and already sits where that item sits.");
			}
			else
			{
				def.wornLikeType = twin;
				SAM_INFO(MOD, "Item [" + def.id + "] is worn like vanilla '" + def.wornLike + "' (type " + std::to_string(twin) + ")");
			}
		}
		if ( def.wornLikeType < 0 && samHandsFeet )
		{
			// The pair the placeholder model came from: model_from_item's item when it is the
			// same kind of thing, otherwise the slot's template.
			const bool fromModelSrc = ( samModelSrc >= 0 && items[samModelSrc].item_slot == eslot );
			def.wornLikeType = fromModelSrc ? samModelSrc : (int)templateForSlot(eslot);
			if ( !def.model.empty() )
			{
				const char* what = ( eslot == EQUIPPABLE_IN_SLOT_GLOVES ) ? "gloves" : "boots";
				const char* limb = ( eslot == EQUIPPABLE_IN_SLOT_GLOVES ) ? "arm" : "leg";
				SAM_INFO(MOD, "Item [" + def.id + "]: the game draws " + what + " by swapping in a whole " + limb
					+ " model, so this item's own model is not shown on the body. It is worn as "
					+ ( fromModelSrc ? def.modelFromItem : std::string(( eslot == EQUIPPABLE_IN_SLOT_GLOVES ) ? "GLOVES" : "LEATHER_BOOTS") )
					+ "; set \"worn_like\" to pick another pair.");
			}
		}
	}
#endif

	// Custom inventory icon. The modern inventory UI draws items[type].images[0]'s
	// PATH STRING via Image::get (which resolves an absolute path directly, exactly
	// like the class-select portrait) -- it does NOT read items[].surfaces. So point
	// image node 0 at the mod's PNG. deepCopyImages allocates a 64-byte buffer that
	// is too small for an absolute path, so free + re-malloc it to fit. If the file
	// is missing we keep the placeholder (cloned above), never crash.
	// Path-traversal guard: def.icon is untrusted mod JSON, joined onto modPath
	// here AND again in getIconPath(). Drop it if it escapes the mod folder so
	// neither path can open a file outside the mod's own directory.
	if ( !def.icon.empty() && SAMErrors::relPathEscapes(def.icon) )
	{
		SAM_WARN(MOD, "Item [" + def.id + "] icon path '" + def.icon + "' escapes the mod folder -- ignoring it.");
		def.icon.clear();
	}
	// Same guard for the panel skin. These are mod-supplied relative paths joined onto the
	// mod folder exactly like the icon, so without this a kit_ui entry could reach outside
	// it while every sibling path could not.
	for ( auto it = def.kitUi.begin(); it != def.kitUi.end(); )
	{
		if ( SAMErrors::relPathEscapes(it->second) )
		{
			SAM_WARN(MOD, "Item [" + def.id + "] kit_ui." + it->first + " path '" + it->second
				+ "' escapes the mod folder -- ignoring it.");
			it = def.kitUi.erase(it);
		}
		else { ++it; }
	}
	if ( !def.icon.empty() )
	{
		const std::string abs = samResolveModImage(def.modPath, def.icon, "icon", def.id);
		if ( fileExists(abs) && slot.images.first )
		{
			string_t* s = static_cast<string_t*>(slot.images.first->element);
			// Allocate BEFORE freeing the old buffer so an OOM keeps the placeholder
			// intact instead of leaving a dangling/null s->data.
			char* buf = static_cast<char*>(malloc(abs.size() + 1));
			if ( buf )
			{
				free(s->data);
				memset(buf, 0, abs.size() + 1);
				// dest_size = full capacity (abs.size()+1); passing abs.size() would
				// make stringCopy overwrite the LAST real char with the terminator.
				stringCopy(buf, abs.c_str(), abs.size() + 1, abs.size());
				s->data = buf;
				SAM_INFO(MOD, "Item [" + def.id + "] custom inventory icon -> " + abs);
			}
			else
			{
				SAM_ERROR(MOD, "Item [" + def.id + "] icon: out of memory -- keeping placeholder.");
			}
		}
		else
		{
			SAM_WARN(MOD, "Item [" + def.id + "] icon not found (using placeholder): " + abs);
		}
	}

	// Metadata from the JSON.
	slot.setIdentifiedName(def.nameIdentified);
	slot.setUnidentifiedName(def.nameUnidentified.empty() ? def.nameIdentified : def.nameUnidentified);
	slot.category = cat;
	slot.item_slot = eslot;
	slot.weight = def.weight;
	slot.gold_value = def.goldValue;
	slot.level = def.level;
#ifndef EDITOR
	injectCustomTooltip(id, def);
#else
	slot.tooltip = "tooltip_default";
#endif
	// The tooltip's lines about how it fights ("disarms", "fires faster") read these numbers,
	// so a weapon that fights like another one has them too, unless the mod wrote its own.
	slot.samAttackLike = def.attackLike;
	if ( def.attackLike > 0 )
	{
		def.attributes.insert(items[def.attackLike].attributes.begin(), items[def.attackLike].attributes.end());
	}
	slot.attributes.clear();
	for ( const auto& kv : def.attributes )
	{
		slot.attributes[kv.first] = kv.second;
	}

#ifndef EDITOR
	// Fold the declared traits into the engine-side bitmask the predicates read. Unknown
	// names warn rather than failing the item, so a mod written for a newer framework still
	// loads on an older exe -- it just does not get that behaviour.
	{
		struct SamTraitName { const char* name; Uint64 bit; };
		static const SamTraitName kTraitNames[] = {
			{ "ranged",           SAMItemTrait::RANGED },
			{ "quiver",           SAMItemTrait::QUIVER },
			{ "foci",             SAMItemTrait::FOCI },
			{ "instrument",       SAMItemTrait::INSTRUMENT },
			{ "thrown_ball",      SAMItemTrait::THROWN_BALL },
			{ "shield_slot",      SAMItemTrait::SHIELD_SLOT },
			{ "potion_bad",       SAMItemTrait::POTION_BAD },
			{ "automaton_food",   SAMItemTrait::AUTOMATON_FOOD },
			{ "tinker_throwable", SAMItemTrait::TINKER_THROWABLE },
			{ "usable",           SAMItemTrait::USABLE },
			{ "beatitude_ac",     SAMItemTrait::BEATITUDE_AC },
			{ "unbreakable",      SAMItemTrait::UNBREAKABLE },
			{ "cannot_unequip",   SAMItemTrait::CANNOT_UNEQUIP },
			{ "hides_identity",   SAMItemTrait::HIDES_IDENTITY },
			{ "dual_wield",       SAMItemTrait::DUAL_WIELD },
		};
		slot.samTraits = shootsLike(def.attackLike) ? SAMItemTrait::RANGED : 0;
		for ( const std::string& t : def.traits )
		{
			bool matched = false;
			for ( const auto& kn : kTraitNames )
			{
				if ( t == kn.name ) { slot.samTraits |= kn.bit; matched = true; break; }
			}
			if ( !matched )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] declares unknown trait '" + t + "' -- ignored.");
			}
		}
		if ( slot.samTraits != 0 )
		{
			SAM_DEBUG(MOD, "  traits: " + std::to_string(def.traits.size()) + " declared");
		}
	}
#endif

	s_registry[id] = def;

	SAM_INFO(MOD, "Registering item: " + def.nameIdentified + " [" + def.id + "] -> slot "
		+ std::to_string(id) + " (" + def.category + ")");
	SAM_DEBUG(MOD, "  weight " + std::to_string(def.weight) + ", value " + std::to_string(def.goldValue)
		+ ", level " + std::to_string(def.level) + ", slot " + def.slot + ", "
		+ std::to_string(def.attributes.size()) + " attribute(s); placeholder model cloned from a vanilla item");
	return true;
}

// Allocate the next mod item id in load order and write the def there. The ceiling is
// the built-in band, not NUM_ITEM_SLOTS: mods must never be handed a slot the framework
// has reserved for itself, or a mod item and a built-in would collide on the same id.
static bool registerItem(SAMItemDef def)
{
	const int id = s_nextItemId;
	if ( id >= SAM_BUILTIN_ITEM_ID_BASE )
	{
		SAM_ERROR(MOD, "Item registry full (next id " + std::to_string(id) + " >= "
			+ std::to_string(SAM_BUILTIN_ITEM_ID_BASE) + ", the start of the framework's reserved band) -- skipping '"
			+ def.id + "'.");
		return false;
	}
	s_nextItemId = id + 1;
	return registerItemAt(id, std::move(def));
}

bool SAMItems::registerBuiltinAt(int id, SAMItemDef def)
{
	if ( id < SAM_BUILTIN_ITEM_ID_BASE || id >= NUM_ITEM_SLOTS )
	{
		SAM_ERROR(MOD, "Built-in item id " + std::to_string(id) + " is outside the reserved band ["
			+ std::to_string(SAM_BUILTIN_ITEM_ID_BASE) + ", " + std::to_string(NUM_ITEM_SLOTS) + ") -- skipping '"
			+ def.id + "'.");
		return false;
	}
	return registerItemAt(id, std::move(def));
}

/*-------------------------------------------------------------------------------
	SAMItems
-------------------------------------------------------------------------------*/
#ifndef EDITOR
// "while_worn": { "stats": {...}, "effects": [...], "immune": [...] }. A wrong part is named and left out.
static void readWhileWorn(const nlohmann::json& j, SAMItemDef& def)
{
	const std::string where = "Item [" + def.id + "] while_worn";
	if ( !j.is_object() ) { SAM_WARN(MOD, where + " must be an object with stats, effects or immune. Ignored."); return; }
	for ( auto it = j.begin(); it != j.end(); ++it )
	{
		if ( it.key() == "stats" && it.value().is_object() )
		{
			for ( auto st = it.value().begin(); st != it.value().end(); ++st )
			{
				const int kind = SAMWorn::statKind(st.key());
				if ( kind < 0 ) { SAM_WARN(MOD, where + ": '" + st.key() + "' is no stat. They are " + SAMWorn::known + ". Ignored."); continue; }
				if ( !st.value().is_number() ) { SAM_WARN(MOD, where + ": " + st.key() + " must be a number. Ignored."); continue; }
				const double n = st.value().get<double>();
				const bool speed = kind == SAMRules::SAM_ST_SPEED;
				if ( speed ? !(n >= 0.1 && n <= 3.0) : !(n >= -1000.0 && n <= 1000.0) )
				{
					SAM_WARN(MOD, where + ": " + st.key() + (speed ? " multiplies: 0.1 to 3, 1.1 is 10% faster. Ignored." : " must be -1000 to 1000. Ignored."));
					continue;
				}
				def.whileWorn.stats[kind] = n;
			}
		}
		else if ( (it.key() == "effects" || it.key() == "immune") && it.value().is_array() )
		{
			auto& list = it.key() == "effects" ? def.whileWorn.effects : def.whileWorn.immune;
			for ( const auto& name : it.value() ) { if ( name.is_string() ) { list.push_back(name.get<std::string>()); } }
		}
		else { SAM_WARN(MOD, where + ": '" + it.key() + "' is not stats (an object), effects (a list) or immune (a list). Ignored."); }
	}
	if ( !def.whileWorn.empty() && def.slot == "NO_EQUIP" ) { SAM_WARN(MOD, where + " does nothing on an item that cannot be worn or held (slot NO_EQUIP)."); }
}
#endif

void SAMItems::loadFromManifest(const SAMModManifest& manifest)
{
	for ( const std::string& relPath : manifest.items )
	{
		const std::string path = joinPath(manifest.modPath, relPath);
		std::string text;
		if ( !readWholeFile(path, text) )
		{
			SAM_ERROR(MOD, "Item file not found: " + path + " (declared by [" + manifest.ns + "])");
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
			SAMErrors::reportSyntax(MOD, fileLabel, text, e.what(), e.byte, "item not loaded.");
			continue;
		}
		if ( !j.is_object() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "(root)", "", "not a JSON object",
				"a JSON object: { ... }", "wrap the file contents in { }", "item not loaded.");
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
		auto getNum = [&](const char* k, double dv) -> double {
			auto it = j.find(k);
			return (it != j.end() && it->is_number()) ? it->get<double>() : dv;
		};

		SAMItemDef def;
		def.id = getStr("id");
		def.nameIdentified = getStr("name_identified");
		def.category = getStr("category");
		def.modNamespace = manifest.ns;
		def.modPath = manifest.modPath;

		if ( def.id.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/id", "", "missing (required)",
				"an id in \"namespace:item\" form, e.g. \"" + manifest.ns + ":shadowblade\"",
				"add an \"id\" field", "item not loaded.");
			continue;
		}
		if ( def.nameIdentified.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/name_identified", "", "missing (required)",
				"the identified name, e.g. \"Shadowblade\"", "add a \"name_identified\" field",
				"item [" + def.id + "] not loaded.");
			continue;
		}
		if ( def.category.empty() )
		{
			SAMErrors::reportSemantic(MOD, fileLabel, "/category", "", "missing (required)",
				"one of the 15 Category names (WEAPON, ARMOR, POTION, ...)", "add a \"category\" field",
				"item [" + def.id + "] not loaded.");
			continue;
		}
		// Category present but not a known enum name → warn + suggest, then fall back.
		if ( !listContains(validCategoryNames(), def.category) )
		{
			const std::string sug = SAMErrors::suggest(def.category, validCategoryNames());
			SAMErrors::reportSemantic(MOD, fileLabel, "/category", def.category, "not a known category",
				"one of the 15 Category names (see item.schema.json)",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"item [" + def.id + "] treated as WEAPON.", /*warn=*/true);
		}

		def.nameUnidentified = getStr("name_unidentified");
		def.description = getStr("description");
		def.slot = getStr("slot");
		if ( def.slot.empty() ) { def.slot = "NO_EQUIP"; }
		// Slot present but not a known enum name → warn + suggest, then fall back.
		if ( !listContains(validSlotNames(), def.slot) )
		{
			const std::string sug = SAMErrors::suggest(def.slot, validSlotNames());
			SAMErrors::reportSemantic(MOD, fileLabel, "/slot", def.slot, "not a known equip slot",
				"one of the 11 ItemEquippableSlot names, or omit for NO_EQUIP",
				sug.empty() ? "" : ("did you mean \"" + sug + "\"?"),
				"item [" + def.id + "] slot treated as NO_EQUIP.", /*warn=*/true);
		}
		def.weight = getInt("weight", 0);
		def.goldValue = getInt("gold_value", 0);
		def.level = getInt("level", -1);
		def.model = getStr("model");
		def.modelFp = getStr("model_fp");
		// v2.5 state models: a different look when broken / cursed / blessed / unidentified.
		// Unknown keys are reported rather than ignored, because a typo here is silent -- the
		// item simply keeps its ordinary model and nothing says why.
		for ( const char* which : { "model_states", "model_fp_states" } )
		{
			if ( !j.contains(which) ) { continue; }
			if ( !j[which].is_object() )
			{
				SAMErrors::reportSemantic(MOD, fileLabel, std::string("/") + which, "", "not an object",
					"an object like { \"broken\": \"models/x.vox\" }", "fix or remove it",
					"state models ignored for this item.", true);
				continue;
			}
			for ( auto sit = j[which].begin(); sit != j[which].end(); ++sit )
			{
				const std::string k = sit.key();
				if ( k == "attack" )
				{
					if ( sit.value().is_string() )
					{
						( !strcmp(which, "model_states") ? def.modelAttack : def.modelFpAttack ) = sit.value().get<std::string>();
					}
					continue;
				}
				if ( k != "broken" && k != "cursed" && k != "blessed" && k != "unidentified" )
				{
					SAMErrors::reportSemantic(MOD, fileLabel, std::string("/") + which + "/" + k, "",
						"not a state this item can vary by",
						"one of: broken, cursed, blessed, unidentified, attack", "check the spelling",
						"that entry ignored; the rest of the item loaded.", true);
					continue;
				}
				if ( !sit.value().is_string() || sit.value().get<std::string>().empty() ) { continue; }
				if ( !strcmp(which, "model_states") ) { def.modelStates[k] = sit.value().get<std::string>(); }
				else                                  { def.modelFpStates[k] = sit.value().get<std::string>(); }
			}
		}
		def.modelFromItem = getStr("model_from_item");
		def.wornLike = getStr("worn_like");
		def.icon = getStr("icon");
		def.weaponSkill = samLower(getStr("weapon_skill"));
		{
			auto tr = j.find("traits");
			if ( tr != j.end() && tr->is_array() )
			{
				for ( const auto& t : *tr )
				{
					if ( t.is_string() ) { def.traits.push_back(samLower(t.get<std::string>())); }
				}
			}
		}
#ifndef EDITOR
		{
			// "sounds": { "SwingWeapon": "mymod:whoosh" } -- what whoever holds or wears THIS item
			// plays instead of those vanilla sounds. A sword with its own swing, boots with their
			// own footsteps. Resolved once every sound exists (SAMSounds::appendSounds).
			auto it = j.find("sounds");
			if ( it != j.end() && it->is_object() )
			{
				std::vector<std::pair<std::string, std::string>> map;
				for ( auto s = it->begin(); s != it->end(); ++s )
				{
					if ( s.value().is_string() ) { map.emplace_back(s.key(), s.value().get<std::string>()); }
				}
				SAMSounds::stageItemSounds(def.id, manifest.ns, map, "Item [" + def.id + "] sounds");
			}
		}
#endif
		if ( !def.weaponSkill.empty()
			&& def.weaponSkill != "sword" && def.weaponSkill != "axe"
			&& def.weaponSkill != "mace"  && def.weaponSkill != "polearm" )
		{
			SAM_WARN(MOD, "Item [" + def.id + "] weapon_skill '" + def.weaponSkill
				+ "' is not one of sword/axe/mace/polearm -- falling back to sword. (For a throwable, "
				"set \"category\": \"THROWN\" instead; for a bow-like weapon use the \"ranged\" trait.)");
			def.weaponSkill.clear();
		}
		if ( const std::string like = samLower(getStr("attack_like")); !like.empty() )
		{
			std::string known;
			for ( const SamAttackKind& k : s_attackKinds )
			{
				if ( like == k.name ) { def.attackLike = k.type; }
				known += ( known.empty() ? "" : ", " ) + std::string(k.name);
			}
			if ( def.attackLike <= 0 )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] attack_like '" + like + "' is not a weapon it can fight like. One of: " + known + ".");
			}
			else if ( def.category != "WEAPON" || def.slot != "EQUIPPABLE_IN_SLOT_WEAPON" )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] attack_like only works on a weapon: \"category\": \"WEAPON\" and "
					"\"equip_slot\": \"EQUIPPABLE_IN_SLOT_WEAPON\". Ignored.");
				def.attackLike = 0;
			}
			else if ( shootsLike(def.attackLike) && !def.weaponSkill.empty() )
			{
				SAM_WARN(MOD, "Item [" + def.id + "] weapon_skill is ignored: a weapon that shoots like '" + like + "' always trains Ranged.");
				def.weaponSkill.clear();
			}
		}
		if ( ( !def.modelAttack.empty() || !def.modelFpAttack.empty() ) && def.attackLike <= 0 )
		{
			SAM_WARN(MOD, "Item [" + def.id + "] has an \"attack\" model, which is only drawn for a weapon with \"attack_like\".");
		}
		{
			// "kit_ui": { "<role>": "<mod-relative png>", ... } -- the crafting-panel skin used
			// when THIS item is opened as a custom tinkering kit. Roles are validated at use
			// time, not here, so an unknown role is simply never asked for rather than a load
			// error; that keeps an older exe loading a newer mod.
			auto it = j.find("kit_ui");
			if ( it != j.end() && it->is_object() )
			{
				for ( auto kv = it->begin(); kv != it->end(); ++kv )
				{
					if ( kv.value().is_string() )
					{
						const std::string rel = kv.value().get<std::string>();
						if ( !rel.empty() ) { def.kitUi[kv.key()] = rel; }
					}
				}
			}
		}
		def.onHitEffect = getStr("on_hit_effect");
		def.onHitChance = getNum("on_hit_chance", -1.0);   // -1: left out = every hit
		if ( def.onHitChance > 1.0 )
		{
			SAM_WARN(MOD, "Item [" + def.id + "] on_hit_chance " + std::to_string(def.onHitChance)
				+ " is above 1.0 -- it is a fraction (0.25 is 25%), so 1.0 is used.");
			def.onHitChance = 1.0;
		}
		else if ( def.onHitChance < 0.0 ) { def.onHitChance = -1.0; }
		def.onHitDuration = getInt("on_hit_duration", 0);
#ifndef EDITOR
		if ( j.contains("while_worn") ) { readWhileWorn(j["while_worn"], def); }
#endif
		def.stackable = getBool("stackable", false);
		def.magicLevel = getInt("magic_level", 0);

		if ( j.contains("attributes") && j["attributes"].is_object() )
		{
			for ( auto it = j["attributes"].begin(); it != j["attributes"].end(); ++it )
			{
				// A spell-payload attribute may be a STRING: a vanilla spell name
				// ("SPELL_FIREBALL") or a custom "ns:spell". It can't be resolved yet
				// (custom spells load after items), so stash it for
				// resolveSpellAttributes(). Numeric values still work as before.
				static const std::set<std::string> kSpellKeys = {
					"spellbook_spell", "foci_spell", "tome_spell", "magicstaff_spell" };
				if ( it.value().is_string() && kSpellKeys.count(it.key()) )
				{
					def.spellAttrPending[it.key()] = it.value().get<std::string>();
					continue;
				}
				if ( it.value().is_number() )
				{
					def.attributes[it.key()] = it.value().get<int>();
					// Keys the engine actually reads: ATK (items.cpp attackGetAttack), AC
					// (armorGetAC), and the two tinkering salvage yields (interface.cpp
					// tinkeringGetItemValue, which returns how much metal/magic scrap this
					// item breaks down into). Anything else is stored and never looked at,
					// so an invented key like "EFF_UNBREAKABLE" silently does nothing -- and
					// the JSON schema can't catch every case for older mods. Say so.
					// spellbook_spell / foci_spell join the list: getSpellIDFromSpellbook and
					// getSpellIDFromFoci are pure table reads and now accept custom ids, so a
					// modded book really does teach its spell. Warning about them told a modder
					// their correct JSON would not work.
					if ( it.key() != "ATK" && it.key() != "AC"
						&& it.key() != "TINKER_SALVAGE_METAL" && it.key() != "TINKER_SALVAGE_MAGIC"
						&& it.key() != "spellbook_spell" && it.key() != "foci_spell"
						&& it.key() != "tome_spell" && it.key() != "magicstaff_spell" )
					{
						SAM_WARN(MOD, "Item '" + def.id + "': attribute '" + it.key() + "' is not one of the keys S.A.M documents. "
							"Documented keys: ATK, AC, TINKER_SALVAGE_METAL, TINKER_SALVAGE_MAGIC, spellbook_spell, foci_spell, "
							"tome_spell, magicstaff_spell. The game reads a few other keys on its own items (for example UNSELLABLE, "
							"UNVOIDABLE, UNVANDALISABLE, UNBURNABLE, no_stack); S.A.M has not tested those on a mod item. A key the "
							"game never reads does nothing. Careful: on armor and rings the stat keys STR to CHR are printed in the "
							"tooltip but give no bonus (use a script for that).");
					}
				}
			}
		}

		registerItem(def);
	}
}

void SAMItems::clear()
{
	s_kitUiPathCache.clear(); // resolved panel-art paths die with the registry
	s_iconPathCache.clear();  // and the resolved icon paths
	s_wornLikeBySprite.clear(); // the model indices it maps die with the items that own them
	for ( auto& looks : s_heldLooks ) { looks.clear(); }
	// v0.7.0 Feature 5: revert every sam_patch_item override to its captured original
	// FIRST (restores vanilla items[] fields before any custom-slot teardown below).
	for ( const auto& kv : s_itemPatches )
	{
		const int id = kv.first;
		if ( id >= 0 && id < NUM_ITEM_SLOTS )
		{
			const SAMItemSaved& s = kv.second;
			items[id].weight = s.weight;
			items[id].gold_value = s.gold_value;
			items[id].level = s.level;
			items[id].category = s.category;
			items[id].item_slot = s.item_slot;
			items[id].tooltip = s.tooltip;
			items[id].setIdentifiedName(s.nameId);
			items[id].setUnidentifiedName(s.nameUnid);
			items[id].attributes = s.attributes;
		}
	}
	s_itemPatches.clear();
	s_itemPatchedNow.clear();
#ifndef EDITOR
	// The loot tables (sam_loot.cpp: weights, floor windows, contexts, fallbacks, spell
	// overrides) are keyed by the item ids this registry hands out per load. Same lifetime.
	SAMLoot::clear();
#endif

	// Free the image lists we allocated for custom slots, and reset those slots so
	// nothing lingers or gets picked up by a later lookup.
	for ( const auto& kv : s_registry )
	{
		const int id = kv.first;
		if ( id >= 0 && id < NUM_ITEM_SLOTS )
		{
			list_FreeAll(&items[id].images);
			items[id].images.first = nullptr;
			items[id].images.last = nullptr;
			items[id].level = -1;
			items[id].setIdentifiedName("");
			items[id].setUnidentifiedName("");
			items[id].attributes.clear();
		}
	}
	s_registry.clear();
	s_nextItemId = SAM_ITEM_ID_BASE;
}

// A vanilla data reload (initGameDatafiles) rewrites the built-in item range and, worse,
// readTooltipsFromFile CLEARS the entire tooltip map -- wiping every "tooltip_sam_*" we
// injected, which is exactly why custom items lost their ATK / weight / value rows and
// showed "This item does not have a tooltip yet!". Re-stamp our reserved slots and
// re-inject their tooltips from the registry. Idempotent; runs right after the vanilla
// item/tooltip reads in initGameDatafiles.
void SAMItems::reapplyAfterDataReload()
{
#ifndef EDITOR
	for ( const auto& kv : s_registry )
	{
		const int id = kv.first;
		const SAMItemDef& def = kv.second;
		if ( id < 0 || id >= NUM_ITEM_SLOTS ) { continue; }
		ItemGeneric& slot = items[id];
		slot.weight = def.weight;
		slot.gold_value = def.goldValue;
		slot.level = def.level;
		slot.category = categoryOrDefault(def.category, def.id);
		slot.item_slot = slotOrDefault(def.slot, def.id);
		slot.attributes.clear();
		for ( const auto& a : def.attributes ) { slot.attributes[a.first] = a.second; }
		injectCustomTooltip(id, def);
	}
	if ( !s_registry.empty() )
	{
		SAM_INFO(MOD, "Re-applied " + std::to_string(s_registry.size())
			+ " custom item(s) after a vanilla data reload (tooltips restored).");
	}
	// The vanilla reload rewrote every built-in slot from items.json, and the loop above rewrote
	// every custom slot from its definition: both undid sam_patch_item. Put the patched values
	// back, last, so a patch on a custom item survives too.
	for ( const auto& kv : s_itemPatchedNow )
	{
		if ( kv.first >= 0 && kv.first < NUM_ITEM_SLOTS ) { samRestoreSlot(kv.first, kv.second); }
	}
	if ( !s_itemPatchedNow.empty() )
	{
		SAM_INFO(MOD, "Re-applied " + std::to_string(s_itemPatchedNow.size())
			+ " item patch(es) after a vanilla data reload.");
	}
#endif
}

void SAMItems::resolveEffects()
{
#ifndef EDITOR
	auto slotOf = [](const std::string& written)
	{
		int slot = SAMEffects::idForName(written);
		if ( slot < 0 ) { slot = SAMLua::effectIdFromName(written.c_str()); }
		if ( slot < 0 && written.rfind("EFF_", 0) == 0 ) { slot = SAMLua::effectIdFromName(written.c_str() + 4); }
		return slot;
	};
	bool anyWorn = false;
	for ( auto& kv : s_registry )
	{
		SAMItemDef& def = kv.second;
		auto resolve = [&](const char* field, std::vector<std::string>& written, std::vector<int>& slots)
		{
			slots.clear();
			std::vector<std::string> good;
			for ( const std::string& name : written )
			{
				const int slot = slotOf(name);
				if ( slot >= 0 ) { slots.push_back(slot); good.push_back(name); continue; }
				SAM_WARN(MOD, "Item '" + def.id + "' while_worn." + field + ": '" + name + "' is no effect -- ignored. Use the "
					"effect's exact id (\"mymod:plague\") or a vanilla name like LEVITATING.");
			}
			written = good;
		};
		if ( !def.whileWorn.empty() )
		{
			resolve("effects", def.whileWorn.effects, def.whileWorn.effectSlots);
			resolve("immune", def.whileWorn.immune, def.whileWorn.immuneSlots);
			anyWorn = true;
			injectCustomTooltip(kv.first, def);   // built before the effects had names
		}
		def.onHitEffectSlot = -1;
		if ( def.onHitEffect.empty() ) { continue; }
		const int slot = slotOf(def.onHitEffect);
		def.onHitEffectSlot = slot;
		if ( slot < 0 )
		{
			SAM_WARN(MOD, "Item '" + def.id + "' on_hit_effect '" + def.onHitEffect + "' is unknown -- ignored. "
				"Use the effect's exact id (lowercase, with its namespace, e.g. \"mymod:plague\") or a vanilla name like EFF_POISONED.");
		}
		else
		{
			SAM_INFO(MOD, "Item '" + def.id + "' on_hit_effect '" + def.onHitEffect + "' -> effect slot " + std::to_string(slot));
			// The tooltip was built at registration, before this slot was known: build it again
			// so the on-hit line is on it. Idempotent (it rebuilds from the stock template).
			injectCustomTooltip(kv.first, def);
			const std::string tipLine = samOnHitTooltipLine(def);
			SAM_INFO(MOD, "Item '" + def.id + "' tooltip on-hit line: "
				+ (tipLine.empty() ? std::string("(none: it never lands)") : tipLine));
		}
	}
	SAMWorn::setAny(anyWorn);
#endif
}

void SAMItems::resolveSpellAttributes()
{
#ifndef EDITOR
	// Resolve a spell NAME (vanilla or "ns:spell") to a numeric spell id, or -1. Tries the
	// custom registry first when the string is namespaced, then the vanilla spell-name map
	// as-is and lowercased, so an author may write "SPELL_FIREBALL", "spell_fireball", or
	// their own "mymod:frost".
	auto resolve = [](const std::string& raw) -> int
	{
		if ( raw.find(':') != std::string::npos )
		{
			const SAMSpellDef* sd = SAMSpells::getSpellByName(raw);
			return sd ? sd->numericId : -1;
		}
		auto& m = ItemTooltips.spellNameStringToSpellID;
		auto hit = m.find(raw);
		if ( hit != m.end() ) { return hit->second; }
		std::string lower = raw;
		for ( char& c : lower ) { c = (char)std::tolower((unsigned char)c); }
		hit = m.find(lower);
		if ( hit != m.end() ) { return hit->second; }
		return -1;
	};

	int resolved = 0;
	for ( auto& kv : s_registry )
	{
		const int id = kv.first;
		SAMItemDef& def = kv.second;
		if ( def.spellAttrPending.empty() ) { continue; }
		for ( const auto& p : def.spellAttrPending )
		{
			const int spellId = resolve(p.second);
			if ( spellId < 0 )
			{
				SAM_WARN(MOD, "Item '" + def.id + "': " + p.first + " = '" + p.second
					+ "' names no known spell (vanilla name or 'ns:spell'). It teaches nothing.");
				continue;
			}
			def.attributes[p.first] = spellId;                       // survives a data reload
			if ( id >= 0 && id < NUM_ITEM_SLOTS )
			{
				items[id].attributes[p.first] = spellId;             // live now
			}
			++resolved;
		}
		def.spellAttrPending.clear();
	}
	if ( resolved > 0 )
	{
		SAM_INFO(MOD, "Resolved " + std::to_string(resolved) + " spell-payload attribute(s) to spell ids.");
	}
#endif
}

int SAMItems::count()
{
	return static_cast<int>(s_registry.size());
}

bool SAMItems::patchItem(int id, const SAMItemPatch& p)
{
	if ( id < 0 || id >= NUM_ITEM_SLOTS )
	{
		SAM_ERROR(MOD, "sam_patch_item: item slot out of range: " + std::to_string(id));
		return false;
	}
	ItemGeneric& slot = items[id];

	// Snapshot the originals the FIRST time this slot is patched (insert-if-absent),
	// so a second patch to the same slot never captures an already-patched value.
	if ( s_itemPatches.find(id) == s_itemPatches.end() )
	{
		SAMItemSaved s;
		s.weight = slot.weight;
		s.gold_value = slot.gold_value;
		s.level = slot.level;
		s.category = slot.category;
		s.item_slot = slot.item_slot;
		s.tooltip = slot.tooltip;
		s.nameId = slot.getIdentifiedName();
		s.nameUnid = slot.getUnidentifiedName();
		s.attributes = slot.attributes;
		s_itemPatches[id] = s;
	}

	// EVERY CHECK BEFORE THE FIRST WRITE. These two guards used to sit BELOW the weight,
	// gold_value and level assignments, so the message "Nothing was patched on this item" was
	// printed after three things had been patched on the item -- permanently, for the rest of the
	// session -- and the false it returned told the script the same untruth. A function that
	// validates has to finish validating before it touches anything.
	//
	// A patch names a field on an item that ALREADY WORKS, so an unrecognised value must not be
	// written. The old fallbacks turned an unknown category into WEAPON and an unknown slot into
	// NO_EQUIP -- both real values, both applied, and the call still returned true. So a typo
	// quietly made armour a weapon, or made an item permanently unequippable, and reported
	// success. Refuse the whole patch and name the field instead.
	if ( p.hasCategory && (int)categoryFromName(p.category) < 0 )
	{
		SAM_ERROR(MOD, "patch_item: '" + p.category + "' is not a valid category. Nothing was"
			" patched on this item.");
		return false;
	}
	if ( p.hasSlot && (int)slotFromName(p.slot) < 0 )
	{
		SAM_ERROR(MOD, "patch_item: '" + p.slot + "' is not a valid EQUIPPABLE_IN_SLOT_* name."
			" Nothing was patched on this item.");
		return false;
	}

	if ( p.hasWeight )   { slot.weight = p.weight; }
	if ( p.hasValue )    { slot.gold_value = p.value; }
	if ( p.hasLevel )    { slot.level = p.level; }
	if ( p.hasCategory ) { slot.category = categoryFromName(p.category); }
	if ( p.hasSlot )     { slot.item_slot = slotFromName(p.slot); }
	if ( p.hasTooltip )  { slot.tooltip = p.tooltip; }
	if ( p.hasNameId )   { slot.setIdentifiedName(p.nameIdentified); }
	if ( p.hasNameUnid ) { slot.setUnidentifiedName(p.nameUnidentified); }
	for ( const auto& kv : p.attributes ) { slot.attributes[kv.first] = (Sint32)kv.second; } // MERGE
	samSnapshotSlot(id, s_itemPatchedNow[id]);   // what a data reload must put back

	SAM_INFO(MOD, "Patched item slot " + std::to_string(id) + " ("
		+ std::to_string(p.attributes.size()) + " attribute override(s))");
	return true;
}

#ifndef EDITOR
// ---- multiplayer: the patched item table reaches a client that joins ------------------------
//
// Every patched slot as it stands now, whole, so the client can take it wholesale: revert
// whatever it had patched itself, then write these. Custom item ids are handed out per mod SET,
// so the same mods give the same ids on both machines, as the save-file id table relies on.
// Body: [u16 n] per slot (u32 id, u32 weight, u32 gold_value, u32 level, u32 category,
// u32 item_slot -- all signed values as their bit pattern -- str16 tooltip, str16 identified
// name, str16 unidentified name, u16 attributes {str8 key, u32 value}).
namespace
{
	std::uint8_t samItemPatchOp() { return (std::uint8_t)(SAMNet::Op::RulesFirst + SAMRules::NetOp::ItemPatches); }

	void samItemsSendPatches(int peer)
	{
		if ( multiplayer != SERVER ) { return; }
		SAMNet::Writer w;
		std::vector<int> ids;
		for ( const auto& kv : s_itemPatches ) { if ( kv.first >= 0 && kv.first < NUM_ITEM_SLOTS ) { ids.push_back(kv.first); } }
		w.u16((std::uint16_t)ids.size());
		for ( int id : ids )
		{
			const ItemGeneric& it = items[id];
			w.u32((std::uint32_t)id);
			w.u32((std::uint32_t)(std::int32_t)it.weight);
			w.u32((std::uint32_t)(std::int32_t)it.gold_value);
			w.u32((std::uint32_t)(std::int32_t)it.level);
			w.u32((std::uint32_t)(std::int32_t)static_cast<int>(it.category));
			w.u32((std::uint32_t)(std::int32_t)static_cast<int>(it.item_slot));
			w.str16(it.tooltip);
			w.str16(it.getIdentifiedName());
			w.str16(it.getUnidentifiedName());
			w.u16((std::uint16_t)it.attributes.size());
			for ( const auto& a : it.attributes ) { w.str8(a.first); w.u32((std::uint32_t)a.second); }
		}
		SAMNet::sendToClient(peer, samItemPatchOp(), w.buf);
	}

	struct SamNetItemRecord
	{
		int id = -1, weight = 0, gold = 0, level = 0, category = 0, slot = 0;
		std::string tooltip, nameId, nameUnid;
		std::map<std::string, Sint32> attributes;
	};

	void samItemsOnPatches(const std::string& body)
	{
		SAMNet::Reader r(body);
		std::vector<SamNetItemRecord> recs;
		const int n = r.u16();
		for ( int i = 0; i < n && r.ok; ++i )
		{
			SamNetItemRecord rec;
			rec.id = (int)r.u32();
			rec.weight = (int)(std::int32_t)r.u32();
			rec.gold = (int)(std::int32_t)r.u32();
			rec.level = (int)(std::int32_t)r.u32();
			rec.category = (int)(std::int32_t)r.u32();
			rec.slot = (int)(std::int32_t)r.u32();
			rec.tooltip = r.str16();
			rec.nameId = r.str16();
			rec.nameUnid = r.str16();
			const int na = r.u16();
			for ( int k = 0; k < na && r.ok; ++k )
			{
				std::string key = r.str8();
				rec.attributes[key] = (Sint32)r.u32();
			}
			recs.push_back(rec);
		}
		if ( !r.ok || multiplayer != CLIENT ) { return; }   // half the host's table is worse than ours
		// Revert this machine's own patches first (the same restore SAMItems::clear() runs).
		for ( const auto& kv : s_itemPatches )
		{
			const int id = kv.first;
			if ( id < 0 || id >= NUM_ITEM_SLOTS ) { continue; }
			const SAMItemSaved& s = kv.second;
			items[id].weight = s.weight;
			items[id].gold_value = s.gold_value;
			items[id].level = s.level;
			items[id].category = s.category;
			items[id].item_slot = s.item_slot;
			items[id].tooltip = s.tooltip;
			items[id].setIdentifiedName(s.nameId);
			items[id].setUnidentifiedName(s.nameUnid);
			items[id].attributes = s.attributes;
		}
		s_itemPatches.clear();
		s_itemPatchedNow.clear();
		for ( const SamNetItemRecord& rec : recs )
		{
			if ( rec.id < 0 || rec.id >= NUM_ITEM_SLOTS ) { continue; }
			ItemGeneric& slot = items[rec.id];
			// Originals first, exactly as patchItem snapshots them, so a later clear() restores.
			SAMItemSaved s;
			s.weight = slot.weight;
			s.gold_value = slot.gold_value;
			s.level = slot.level;
			s.category = slot.category;
			s.item_slot = slot.item_slot;
			s.tooltip = slot.tooltip;
			s.nameId = slot.getIdentifiedName();
			s.nameUnid = slot.getUnidentifiedName();
			s.attributes = slot.attributes;
			s_itemPatches[rec.id] = s;
			slot.weight = rec.weight;
			slot.gold_value = rec.gold;
			slot.level = rec.level;
			slot.category = static_cast<Category>(rec.category);
			slot.item_slot = static_cast<ItemEquippableSlot>(rec.slot);
			slot.tooltip = rec.tooltip;
			slot.setIdentifiedName(rec.nameId);
			slot.setUnidentifiedName(rec.nameUnid);
			slot.attributes = rec.attributes;
			samSnapshotSlot(rec.id, s_itemPatchedNow[rec.id]);
		}
		SAM_INFO(MOD, "Took the host's item patches (" + std::to_string(recs.size()) + " slot(s)).");
	}

	struct SamItemsNet
	{
		SamItemsNet()
		{
			SAMNet::onClientOp(samItemPatchOp(), &samItemsOnPatches);
			SAMNet::addHelloHook(&samItemsSendPatches);
		}
	};
	SamItemsNet s_itemsNet;
}
#endif

const SAMItemDef* SAMItems::getItem(int itemId)
{
	auto it = s_registry.find(itemId);
	return (it != s_registry.end()) ? &it->second : nullptr;
}

int SAMItems::itemIdForIdString(const std::string& idString)
{
	for ( const auto& kv : s_registry )
	{
		// Case-INSENSITIVE. The vanilla-name branch beside every caller of this lowercases, so an
		// exact match here meant "MyMod:Sword" missed a declared "mymod:sword" while "Steel_Sword"
		// resolved fine. Ids are stored exactly as the mod wrote them, so the fold happens here.
		auto samFold = [](std::string v) {
			for ( char& c : v ) { c = (char)std::tolower((unsigned char)c); }
			return v;
		};
		if ( samFold(kv.second.id) == samFold(idString) )
		{
			return kv.first;
		}
	}
	return -1;
}

std::string SAMItems::saveIdTable()
{
	std::string out;
	for ( const auto& kv : s_registry )
	{
		if ( kv.second.id.empty() ) { continue; }
		if ( !out.empty() ) { out += ';'; }
		out += std::to_string(kv.first) + "=" + kv.second.id;
	}
	return out;
}

int SAMItems::stateModelFor(int itemType, int status, int beatitude, bool identified, bool firstPerson)
{
	if ( s_registry.empty() ) { return -1; }
	auto it = s_registry.find(itemType);
	if ( it == s_registry.end() ) { return -1; }
	// When an item declares a world state but no first-person twin, fall back to the world
	// table for the first-person view. Otherwise the two disagree, and the HUD decides the
	// first-person SCALE by testing itemModelFirstperson(item) == itemModel(item) -- so a
	// broken sword would have rendered at the wrong size in the hand.
	const std::map<std::string, int>& tbl =
		( firstPerson && !it->second.modelFpStateIdx.empty() ) ? it->second.modelFpStateIdx
		: ( firstPerson ? it->second.modelStateIdx : it->second.modelStateIdx );
	if ( tbl.empty() ) { return -1; }

	// Most specific first. Broken outranks a blessing because a ruined item reads as ruined
	// whatever else is true of it.
	auto pick = [&](const char* key) -> int {
		auto k = tbl.find(key);
		return ( k == tbl.end() ) ? -1 : k->second;
	};
	// Broken first: a ruined item reads as ruined whatever else is true of it.
	if ( status == 0 )   { const int i = pick("broken");       if ( i >= 0 ) { return i; } }
	// Unidentified BEFORE beatitude, and this ordering is the point: a player who has not
	// identified an item is not supposed to know whether it is blessed or cursed. Testing
	// beatitude first both made `unidentified` unreachable for any enchanted item AND leaked
	// the blessing through the model.
	if ( !identified )   { const int i = pick("unidentified"); if ( i >= 0 ) { return i; } }
	if ( beatitude < 0 ) { const int i = pick("cursed");       if ( i >= 0 ) { return i; } }
	if ( beatitude > 0 ) { const int i = pick("blessed");      if ( i >= 0 ) { return i; } }
	return -1;
}

int SAMItems::wornSpriteFor(int sprite)
{
#ifdef EDITOR
	return sprite;
#else
	if ( s_wornLikeBySprite.empty() ) { return sprite; }
	auto it = s_wornLikeBySprite.find(sprite);
	if ( it == s_wornLikeBySprite.end() ) { return sprite; }
	const int twin = it->second;
	// Glasses and the monocle are worn as dedicated models, not as their item models, and the
	// mask code tells them apart by those numbers.
	if ( twin == TOOL_GLASSES ) { return 165; }  // GlassesWorn.vox
	if ( twin == MONOCLE )      { return 1196; } // MonocleWorn.vox
	// Read live rather than stored: a data reload can move a vanilla item's index.
	return items[twin].index;
#endif
}

int SAMItems::wornTypeFor(int itemType)
{
	if ( itemType < SAM_ITEM_ID_BASE || s_registry.empty() ) { return itemType; }
	auto it = s_registry.find(itemType);
	if ( it == s_registry.end() || it->second.wornLikeType < 0 ) { return itemType; }
	return it->second.wornLikeType;
}

#ifndef EDITOR
SAMWornAsTwin::SAMWornAsTwin(Entity* limb)
{
	if ( !limb || s_wornLikeBySprite.empty() ) { return; }
	const int own = limb->sprite;
	const int twin = SAMItems::wornSpriteFor(own);
	if ( twin == own ) { return; }
	m_limb = limb;
	m_own = own;
	m_twin = twin;
	limb->sprite = twin;
}

SAMWornAsTwin::~SAMWornAsTwin()
{
	// Undo only our own write. If the code in between set a model of its own, that one stays.
	if ( m_limb && m_limb->sprite == m_twin ) { m_limb->sprite = m_own; }
}

// The begin/end pair's two open guards. Placement runs on the main thread only, and the pair
// is never nested (each body's mask ladder is one straight run), so two slots are enough.
static Entity* s_twinLimb[2] = { nullptr, nullptr };
static int s_twinOwn[2] = { 0, 0 };
static int s_twinSprite[2] = { 0, 0 };

void SAMItems::wornAsTwinBegin(Entity* mask, Entity* helm)
{
	Entity* limbs[2] = { mask, helm };
	for ( int i = 0; i < 2; ++i )
	{
		s_twinLimb[i] = nullptr;
		if ( !limbs[i] || s_wornLikeBySprite.empty() ) { continue; }
		const int own = limbs[i]->sprite;
		const int twin = wornSpriteFor(own);
		if ( twin == own ) { continue; }
		s_twinLimb[i] = limbs[i];
		s_twinOwn[i] = own;
		s_twinSprite[i] = twin;
		limbs[i]->sprite = twin;
	}
}

void SAMItems::wornAsTwinEnd()
{
	for ( int i = 0; i < 2; ++i )
	{
		if ( s_twinLimb[i] && s_twinLimb[i]->sprite == s_twinSprite[i] ) { s_twinLimb[i]->sprite = s_twinOwn[i]; }
		s_twinLimb[i] = nullptr;
	}
}
#endif

int SAMItems::onHitDurationTicks(const SAMItemDef& def)
{
	int dur = def.onHitDuration;
#ifndef EDITOR
	if ( dur <= 0 ) { dur = SAMEffects::defaultDurationForSlot(def.onHitEffectSlot); }
#endif
	if ( dur <= 0 ) { dur = 5 * 50; } // five seconds at 50 ticks a second (TICKS_PER_SECOND is not visible in the editor build)
	return dur;
}

std::string SAMItems::resolveModImage(const std::string& modPath, const std::string& rel,
	const char* field, const std::string& ownerId, const char* module, const char* example,
	const char* fallback)
{
	return samResolveModImage(modPath, rel, field, ownerId, module, example, fallback);
}

std::string SAMItems::getIconPath(int itemId)
{
	auto cached = s_iconPathCache.find(itemId);
	if ( cached != s_iconPathCache.end() ) { return cached->second; }

	auto it = s_registry.find(itemId);
	if ( it == s_registry.end() || it->second.icon.empty() )
	{
		s_iconPathCache[itemId] = std::string();
		return std::string();
	}
	// Same absolute path we resolved at registration, but collapse any accidental
	// "//" into "/" so Image::get (PhysFS + raw fallback) resolves it cleanly.
	// Same resolver as registration so the two can never disagree about where an icon lives.
	// Any warning was already emitted once at load time; this runs per draw, so it stays quiet.
	std::string out = samResolveModImage(it->second.modPath, it->second.icon, "icon", it->second.id);
	s_iconPathCache[itemId] = out;
	return out;
}

int SAMItems::likeModel(int sprite, bool firstPerson)
{
	const auto& looks = s_heldLooks[firstPerson];
	const auto it = looks.find(sprite);
	if ( it == looks.end() ) { return sprite; }
	const int base = firstPerson ? items[it->second.like].fpindex : items[it->second.like].index;
	return ( sprite == it->second.attack && sprite != it->second.rest ) ? base + 1 : base;
}

int SAMItems::attackModel(int sprite, int vanilla, bool firstPerson)
{
	const auto& looks = s_heldLooks[firstPerson];
	const auto it = looks.find(sprite);
	if ( it == looks.end() ) { return vanilla; }
	const SamHeldLook& look = it->second;
	const int base = firstPerson ? items[look.like].fpindex : items[look.like].index;
	// Two of the game's looks are nearly the ordinary one: the flail hanging still in a raised
	// arm, and the heavy crossbow with its string back and the bolt on its way.
	return ( vanilla == base || ( look.like == STEEL_FLAIL && vanilla == base + 2 ) || vanilla == base - 1 ) ? look.rest : look.attack;
}

int SAMItems::weaponSkillFor(int itemId)
{
#ifdef EDITOR
	// PRO_* live in stat.hpp, which only the game target pulls in. The editor never asks a
	// weapon its skill, so answering "none" is correct there and keeps this file compiling
	// for both targets (sam_items.cpp is in EDITOR_SOURCES).
	(void)itemId;
	return -1;
#else
	auto it = s_registry.find(itemId);
	if ( it == s_registry.end() ) { return -1; }
	// MELEE ONLY, on purpose. Ranged and thrown are not a matter of which skill trains:
	// firing needs isRangedWeapon(), a hardcoded switch over vanilla bow types that a custom
	// id can never satisfy, and the character sheet computes a thrown weapon's ATK with a
	// different formula than the one combat actually uses. Claiming either here would make
	// the tooltip lie about a weapon that cannot work. A mod wanting a throwable declares
	// category THROWN instead, which the engine dispatches by category and already works.
	const std::string& sk = it->second.weaponSkill;
	if ( sk == "axe" )     { return PRO_AXE; }
	if ( sk == "mace" )    { return PRO_MACE; }
	if ( sk == "polearm" ) { return PRO_POLEARM; }
	if ( sk == "sword" )   { return PRO_SWORD; }
	// None declared: the skill of the weapon it fights like. A whip trains Ranged in this game.
	if ( it->second.attackLike == TOOL_WHIP ) { return PRO_RANGED; }
	if ( const SamAttackKind* k = attackKind(it->second.attackLike) )
	{
		return !strcmp(k->skill, "polearm") ? PRO_POLEARM : !strcmp(k->skill, "mace") ? PRO_MACE : PRO_SWORD;
	}
	// Nothing declared (or something unrecognised, which loadFromManifest has already warned
	// about). An equippable weapon still has to answer something or the engine treats it as
	// unarmed: no skill XP, no damage variance, no durability scaling. Sword is what these
	// items already behaved as, so it is the least surprising default.
	if ( it->second.slot == "EQUIPPABLE_IN_SLOT_WEAPON" ) { return PRO_SWORD; }
	return -1;
#endif
}

void SAMItems::lootCandidates(int category, int minLevel, int maxLevel, std::vector<int>& out)
{
#ifndef EDITOR
	if ( s_registry.empty() ) { return; }   // no mod: identical to vanilla, no RNG consumed
	for ( const auto& kv : s_registry )
	{
		const int id = kv.first;
		if ( id < 0 || id >= NUM_ITEM_SLOTS ) { continue; }
		const ItemGeneric& slot = items[id];
		// Read the LIVE slot rather than the parsed def: reapplyAfterDataReload re-stamps
		// these, and a patch may have changed the level after load. Same fields the vanilla
		// loop tests, so a custom item is judged by exactly the vanilla rule.
		if ( (int)slot.category != category ) { continue; }
		if ( slot.level == -1 ) { continue; }                    // opted out
		if ( slot.level < minLevel || slot.level > maxLevel ) { continue; }
		out.push_back(id);
	}
#else
	(void)category; (void)minLevel; (void)maxLevel; (void)out;
#endif
}

std::string SAMItems::getKitUiPath(int itemId, const std::string& role)
{
	const std::pair<int, std::string> cacheKey(itemId, role);
	auto cached = s_kitUiPathCache.find(cacheKey);
	if ( cached != s_kitUiPathCache.end() ) { return cached->second; }

	auto it = s_registry.find(itemId);
	if ( it == s_registry.end() ) { return std::string(); }
	auto r = it->second.kitUi.find(role);
	if ( r == it->second.kitUi.end() || r->second.empty() )
	{
		s_kitUiPathCache[cacheKey] = std::string();
		return std::string();
	}
	// Same resolution as getIconPath: join onto the mod folder, normalise slashes, and
	// refuse a path that is not actually on disk so the caller keeps the vanilla art
	// instead of asking Image::get for a file that will never resolve.
	const std::string raw = toForwardSlashes(joinPath(it->second.modPath, r->second));
	std::string out;
	out.reserve(raw.size());
	for ( char c : raw )
	{
		if ( c == '/' && !out.empty() && out.back() == '/' ) { continue; }
		out.push_back(c);
	}
	if ( !fileExists(out) ) { out.clear(); }
	s_kitUiPathCache[cacheKey] = out;
	return out;
}

void SAMItems::registerModModels()
{
#ifndef EDITOR
	// A mod's folder is PhysFS-mounted at the root, so a file the mod ships at
	// <moddir>/models/sword.vox is logically just "models/sword.vox" -- which is exactly
	// what loadVoxel wants, and exactly what the modder wrote in the JSON. No joining
	// against modPath here (unlike `icon`, which needs a real absolute path for the
	// image loader). The model path IS the logical path.
	//
	// Consequence worth knowing: model paths share one namespace with vanilla and with
	// every other mod. Two mods shipping "models/sword.vox" resolve to whichever mounted
	// first. Modders should namespace their folder (models/<yourmod>/sword.vox).
	std::vector<SAMModels::Request> reqs;
	std::set<std::string> seen;

	auto want = [&](SAMItemDef& def, std::string& path, const char* field) {
		if ( path.empty() ) { return; }
		// Untrusted mod JSON -- the same guard `icon` gets. A model path that climbs out
		// of the mod folder could point loadVoxel at any file on disk.
		if ( SAMErrors::relPathEscapes(path) )
		{
			SAM_WARN(MOD, "Item [" + def.id + "] " + field + " path '" + path
				+ "' escapes the mod folder -- ignoring it.");
			path.clear();
			return;
		}
		if ( seen.insert(path).second )
		{
			// The path is its own id: unique, stable, and it saves inventing a naming
			// scheme. Two items sharing one .vox therefore cost one model entry.
			reqs.push_back({ path, path });
		}
	};

	for ( auto& kv : s_registry )
	{
		want(kv.second, kv.second.model, "model");
		want(kv.second, kv.second.modelFp, "model_fp");
		// State models are ordinary model references and go in the same batch, or they would
		// resolve to nothing and the state would silently never show.
		// Non-const: `want` takes the path by mutable reference (a map's VALUES are mutable
		// even though its keys are not), and it normalises the path in place.
		for ( auto& ms : kv.second.modelStates )   { want(kv.second, ms.second, "model_states"); }
		for ( auto& ms : kv.second.modelFpStates ) { want(kv.second, ms.second, "model_fp_states"); }
		want(kv.second, kv.second.modelAttack, "model_states.attack");
		want(kv.second, kv.second.modelFpAttack, "model_fp_states.attack");
	}
	// Class appearance models (whole-body overrides like a jet, and custom heads) share the
	// one model table, so register them in the SAME batch. resolveAppearance() (which runs
	// right after this) then indexes them. Same escape-guard + dedup as item models.
	for ( const std::string& p : SAMClasses::appearanceModelPaths() )
	{
		if ( SAMErrors::relPathEscapes(p) )
		{
			SAM_WARN(MOD, "Class appearance model path '" + p + "' escapes the mod folder -- ignoring it.");
			continue;
		}
		if ( seen.insert(p).second ) { reqs.push_back({ p, p }); }
	}
	// Race limb models named by a mod-relative .vox path ("limb_models": { "head":
	// "models/x.vox" }). Same batch, same escape guard, path-as-id like items and class
	// heads. Before this, such a path resolved nowhere and the modder was told to declare
	// an id or use a number -- the resolver's own comment claimed registration happened.
	for ( const std::string& p : SAMRaces::limbModelPaths() )
	{
		if ( SAMErrors::relPathEscapes(p) )
		{
			SAM_WARN(MOD, "Race limb model path '" + p + "' escapes the mod folder -- ignoring it.");
			continue;
		}
		if ( seen.insert(p).second ) { reqs.push_back({ p, p }); }
	}
	// v1.4.0 -- standalone models a mod declares in mod.json "models" (for sam_spawn_companion
	// and other decorative entities, tied to no item/class). Registered under their FRIENDLY
	// id (not the path), so scripts spawn by "ns:name". Same escape-guard; dedup by id.
	for ( const SAMModManifest& m : SAMWorkshop::manifests() )
	{
		for ( const auto& md : m.models )   // md = { id, file }
		{
			if ( SAMErrors::relPathEscapes(md.second) ) { continue; } // belt-and-braces (parse already guards)
			if ( seen.insert("id:" + md.first).second ) { reqs.push_back({ md.first, md.second }); }
			else
			{
				// Two mods claiming one model id. This dedupe runs BEFORE appendModels, so its
				// own collision warning never fires and the loser silently renders the winner's
				// art -- impossible to diagnose from in-game. mod.json ids are taken verbatim
				// and are not forced to carry the namespace, so "sword" is a global name.
				SAM_WARN(MOD, "Model id [" + md.first + "] is already claimed by another mod; "
					"[" + m.ns + "]'s copy is ignored and its model will render as the other "
					"mod's. Namespace your model ids so two mods cannot collide.");
			}
		}
	}
	// NOT `if ( reqs.empty() ) return;`. appendModels has to be called even with nothing to
	// register, because that is the call that FREES the previous load's models and resets the
	// table to its pinned base. Returning early here left an unloaded mod's voxels and GPU
	// buffers allocated and its ids still resolving in the registry.
	SAMModels::appendModels(reqs);

	// Point each item at what it asked for. This runs after model_from_item has already
	// set an index, so an explicit "model" deliberately wins over a cloned vanilla one.
	for ( auto& kv : s_registry )
	{
		SAMItemDef& def = kv.second;
		const int id = kv.first;
		if ( id < 0 || id >= NUM_ITEM_SLOTS ) { continue; }

		if ( !def.model.empty() )
		{
			const int idx = SAMModels::modelIndexForId(def.model);
			if ( idx >= 0 )
			{
				items[id].index = idx;
				// No separate short-race variant for a custom model; reuse the same one
				// so short races don't silently fall back to the placeholder.
				items[id].indexShort = idx;
				// Held/first-person view defaults to the same model unless the mod gave
				// a dedicated one below.
				if ( def.modelFp.empty() ) { items[id].fpindex = idx; }
				SAM_INFO(MOD, "Item [" + def.id + "] model '" + def.model
					+ "' -> model index " + std::to_string(idx));
			}
		}
		if ( !def.modelFp.empty() )
		{
			const int idx = SAMModels::modelIndexForId(def.modelFp);
			if ( idx >= 0 )
			{
				items[id].fpindex = idx;
				SAM_INFO(MOD, "Item [" + def.id + "] model_fp '" + def.modelFp
					+ "' -> model index " + std::to_string(idx));
			}
		}
		// State models. A state whose model fails to resolve is dropped rather than left as a
		// dangling index, so it falls back to the ordinary model instead of drawing nothing.
		def.modelStateIdx.clear();
		def.modelFpStateIdx.clear();
		for ( const auto& ms : def.modelStates )
		{
			const int idx = SAMModels::modelIndexForId(ms.second);
			if ( idx >= 0 ) { def.modelStateIdx[ms.first] = idx; }
			else
			{
				SAM_WARN(MOD, "Item [" + def.id + "] model_states." + ms.first + " '" + ms.second
					+ "' did not resolve to a model; that state keeps the item's ordinary model.");
			}
		}
		for ( const auto& ms : def.modelFpStates )
		{
			const int idx = SAMModels::modelIndexForId(ms.second);
			if ( idx >= 0 ) { def.modelFpStateIdx[ms.first] = idx; }
			else
			{
				SAM_WARN(MOD, "Item [" + def.id + "] model_fp_states." + ms.first + " '" + ms.second
					+ "' did not resolve to a model; that state keeps the item's ordinary model.");
			}
		}
	}

	// "attack_like": how each of the weapon's own models is held. A model file two weapons share
	// is held one way, the first one's.
	for ( auto& looks : s_heldLooks ) { looks.clear(); }
	for ( const auto& kv : s_registry )
	{
		const SAMItemDef& def = kv.second;
		if ( def.attackLike <= 0 ) { continue; }
		for ( const int fp : { 0, 1 } )
		{
			// Only a model the mod brought: a borrowed one is the game's own and needs no help.
			auto own = [](int idx) { return idx >= 0 && !SAMModels::idForModelIndex(idx).empty(); };
			const int rest = fp ? items[kv.first].fpindex : items[kv.first].index;
			if ( !own(rest) ) { continue; }
			int attack = SAMModels::modelIndexForId(( fp && !def.modelFpAttack.empty() ) ? def.modelFpAttack : def.modelAttack);
			if ( !own(attack) ) { attack = rest; }
			auto& looks = s_heldLooks[fp];
			looks.emplace(rest, SamHeldLook{ def.attackLike, rest, attack });
			looks.emplace(attack, SamHeldLook{ def.attackLike, rest, attack });
			for ( const auto& states : { def.modelStateIdx, def.modelFpStateIdx } )
			{
				for ( const auto& st : states )
				{
					if ( own(st.second) ) { looks.emplace(st.second, SamHeldLook{ def.attackLike, st.second, attack }); }
				}
			}
		}
	}

	// "worn_like" for hats and masks: map each of the item's own models to its twin. This is the
	// first point where those indices exist, and appendModels hands them out afresh every load,
	// so the map is rebuilt here every time rather than kept.
	//
	// The map is keyed on the MODEL, and items that name the same .vox share one model index, so
	// worn_like belongs to the file: every hat or mask drawn with it sits the same way. Hence two
	// passes. The first maps every model an item with worn_like owns; the second finds the items
	// WITHOUT one that share such a model, and says so, because they are placed like that twin too.
	s_wornLikeBySprite.clear();
	struct SamHeadItem { const SAMItemDef* def; ItemEquippableSlot slot; std::vector<int> own; };
	std::vector<SamHeadItem> samHeads;
	for ( const auto& kv : s_registry )
	{
		const int id = kv.first;
		if ( id < 0 || id >= NUM_ITEM_SLOTS ) { continue; }
		const ItemEquippableSlot es = items[id].item_slot;
		if ( es != EQUIPPABLE_IN_SLOT_HELM && es != EQUIPPABLE_IN_SLOT_MASK ) { continue; }
		SamHeadItem h{ &kv.second, es, {} };
		if ( !kv.second.model.empty() )
		{
			const int idx = SAMModels::modelIndexForId(kv.second.model);
			if ( idx >= 0 ) { h.own.push_back(idx); }
		}
		for ( const auto& ms : kv.second.modelStateIdx ) { h.own.push_back(ms.second); }
		// A mod model only. modelIndexForId can also answer with a base-game file a mod named by
		// path, and that index belongs to vanilla wearers too.
		h.own.erase(std::remove_if(h.own.begin(), h.own.end(),
			[](int idx) { return SAMModels::idForModelIndex(idx).empty(); }), h.own.end());
		samHeads.push_back(std::move(h));
	}
	std::map<int, const SAMItemDef*> samMappedBy; // model index -> the item whose worn_like mapped it
	for ( const SamHeadItem& h : samHeads )
	{
		if ( h.def->wornLikeType < 0 ) { continue; }
		for ( const int idx : h.own )
		{
			auto ins = s_wornLikeBySprite.emplace(idx, h.def->wornLikeType);
			if ( ins.second ) { samMappedBy[idx] = h.def; }
			else if ( ins.first->second != h.def->wornLikeType )
			{
				SAM_WARN(MOD, "Item [" + h.def->id + "] shares its model with item [" + samMappedBy[idx]->id + "], which is worn like "
					"a different vanilla item. A model can only sit one way, so the first one wins for both. Give each its own .vox file.");
			}
		}
	}
	for ( const SamHeadItem& h : samHeads )
	{
		if ( h.def->wornLikeType >= 0 || h.own.empty() ) { continue; }
		const SAMItemDef* sharer = nullptr;
		for ( const int idx : h.own )
		{
			auto m = samMappedBy.find(idx);
			if ( m != samMappedBy.end() ) { sharer = m->second; break; }
		}
		if ( sharer )
		{
			const bool otherSlot = ( items[sharer->numericId].item_slot != h.slot );
			SAM_WARN(MOD, "Item [" + h.def->id + "] uses the same .vox as item [" + sharer->id + "], which is worn like '"
				+ sharer->wornLike + "', so it sits like that too" + ( otherSlot ? ", even though one is a hat and the other a mask" : "" )
				+ ". A model can only sit one way. Give this item its own .vox file to wear it differently.");
			continue;
		}
		// No twin and nothing shared. Most mod helmets are fine as they are, but a model built
		// lying on its side the way the game's own hats are is worn sideways without one, and the
		// modder has no way to know why. Hats are mirrored left-to-right across voxel z, with their
		// height running along y; helmets are mirrored across y with their height along z. Say so
		// once, when the model's own symmetry points clearly one way.
		if ( h.slot != EQUIPPABLE_IN_SLOT_HELM ) { continue; }
		const int idx0 = h.own[0];
		if ( (Uint32)idx0 >= nummodels || !models[idx0] ) { continue; }
		const voxel_t* v = models[idx0];
		long filled = 0, mirrorY = 0, mirrorZ = 0;
		auto at = [&](int x, int y, int z) { return v->data[z + y * v->sizez + x * v->sizey * v->sizez] != 255; };
		for ( int x = 0; x < v->sizex; ++x )
		{
			for ( int y = 0; y < v->sizey; ++y )
			{
				for ( int z = 0; z < v->sizez; ++z )
				{
					if ( !at(x, y, z) ) { continue; }
					++filled;
					if ( at(x, v->sizey - 1 - y, z) ) { ++mirrorY; }
					if ( at(x, y, v->sizez - 1 - z) ) { ++mirrorZ; }
				}
			}
		}
		if ( filled > 0 )
		{
			const double my = (double)mirrorY / filled;
			const double mz = (double)mirrorZ / filled;
			if ( mz >= 0.85 && mz - my >= 0.15 )
			{
				SAM_WARN(MOD, "Item [" + h.def->id + "] model '" + SAMModels::idForModelIndex(idx0) + "' looks like it is built lying on "
					"its side, the way the game's own hats are, and without \"worn_like\" it is worn exactly as built, so it will sit "
					"sideways on the head. Add \"worn_like\" with the vanilla hat it should sit like, for example \"HAT_BOUNTYHUNTER\".");
			}
		}
	}
	if ( !s_wornLikeBySprite.empty() )
	{
		SAM_INFO(MOD, std::to_string(s_wornLikeBySprite.size()) + " mod hat or mask model(s) are worn like a vanilla item");
	}

	// Monster body models: report what resolved and, crucially, what did NOT. A monster's
	// body is the one id in the framework a modder hand-writes with no editor, so a typo
	// used to be completely silent -- the creature simply wore its base model and there was
	// nothing in the log to search for. Runs once per load, right after the models exist.
	SAMMonsters::reportBodyResolution();
#endif
}


/*-------------------------------------------------------------------------------
	SAMItems: deferred item destruction

	Game-only. This file also compiles into the map editor, which has no players[],
	no inputs, no GenericGUI and no consumeItem, so the real implementation is
	guarded and the editor gets no-ops that keep the symbols linkable.
-------------------------------------------------------------------------------*/
#ifdef EDITOR

bool SAMItems::queueDestroy(uint32_t, int) { return false; }
void SAMItems::drainDestroyQueue() {}
void SAMItems::clearDestroyQueue() {}
void SAMItems::destroyNow(Item*, int) {}

#else

namespace
{
	// uid + the player whose bag it is. Stored by UID rather than by pointer on purpose:
	// between queueing and draining the item may be destroyed by ordinary gameplay, and a
	// stale pointer would be undetectable where a stale uid simply fails to resolve.
	struct SamPendingDestroy { uint32_t uid; int owner; };
	std::vector<SamPendingDestroy> s_pendingDestroy;

	// True if this exact Item (by POINTER, not by value) is in one of the player's ten
	// equipment slots. itemSlot cannot be used here: it matches through itemCompare, so it
	// happily reports a spare identical sword as the equipped one.
	bool samItemIsEquippedByPointer(const Item* it, int player)
	{
		if ( !it || player < 0 || player >= MAXPLAYERS || !stats[player] ) { return false; }
		const Stat* s = stats[player];
		return ( it == s->weapon || it == s->shield || it == s->helmet || it == s->breastplate
			|| it == s->gloves || it == s->shoes || it == s->cloak || it == s->amulet
			|| it == s->ring || it == s->mask || SAMCarry::isExtraRing(it, player) );
	}

	// Null every raw Item* the UI keeps outside the inventory list. list_RemoveNode clears
	// some of these (list.cpp) and misses others, and the ones it misses are read
	// every frame while a window is open.
	void samForgetItemPointer(const Item* it)
	{
		if ( !it ) { return; }
		for ( int i = 0; i < MAXPLAYERS; ++i )
		{
			if ( !players[i] ) { continue; }
			auto* ui = inputs.getUIInteraction(i);
			if ( ui && ui->selectedItem == it ) { ui->selectedItem = nullptr; }
			// closeBookGUI, not a bare null: the engine's own two sites call it
			// (items.cpp) because it also clears bBookOpen and openBookName,
			// hides the frame and returns the player to the previous module. Nulling alone
			// leaves them staring at a book that no longer exists.
			if ( players[i]->bookGUI.openBookItem == it )
			{
				players[i]->bookGUI.closeBookGUI();
			}
			if ( GenericGUI[i].transmuteItemTarget == it )
			{
				GenericGUI[i].transmuteItemTarget = nullptr;
			}
		}
	}
}

void SAMItems::forgetItemPointer(const Item* it) { samForgetItemPointer(it); }

bool SAMItems::queueDestroy(uint32_t itemUid, int owner)
{
	Item* it = uidToItem((Uint32)itemUid);
	if ( !it )
	{
		SAM_WARN("ITEM", "destroy: no item with uid " + std::to_string((unsigned long long)itemUid)
			+ " (item uids only resolve for a LOCAL player's own items).");
		return false;
	}
	// Refused rather than handled, because unequipping on the script's behalf would change
	// the player's loadout as a side effect of asking for a delete.
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( samItemIsEquippedByPointer(it, p) )
		{
			SAM_WARN("ITEM", "destroy refused: that item is equipped. Unequip it first;"
				" destroying an equipped item can clear the wrong slot, because the engine's"
				" own slot cleanup matches by value and cannot tell two identical items apart.");
			return false;
		}
	}
	for ( const auto& q : s_pendingDestroy )
	{
		if ( q.uid == itemUid ) { return true; }   // already queued; not an error
	}
	s_pendingDestroy.push_back({ itemUid, owner });
	return true;
}

void SAMItems::destroyNow(Item* it, int owner)
{
	if ( !it ) { return; }

	// Re-check: the item may have been equipped between queueing and now.
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( samItemIsEquippedByPointer(it, p) )
		{
			SAM_WARN("ITEM", "destroy skipped: the item was equipped before the queue drained.");
			return;
		}
	}

	samForgetItemPointer(it);

	// consumeItem decrements and only frees at zero (items.cpp). Zero the stack
	// first so one call really does destroy, instead of shaving one arrow off forty.
	it->count = 1;
	Item* tmp = it;
	if ( owner < 0 || owner >= MAXPLAYERS ) { owner = clientnum; }

	// consumeItem's own cleanup nulls whichever slot itemSlot matches (items.cpp),
	// and itemSlot matches through itemCompare, which cannot tell two identical items
	// apart. Destroying a spare sword therefore nulls the slot holding the WORN one, and
	// the unequip is saved. Deciding by pointer above is not enough, because the damage
	// happens inside the engine call. Snapshot the slots and put back anything that was
	// cleared while still holding a live item other than the one we are destroying.
	Item* before[MAXPLAYERS][10] = {};
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( !stats[p] ) { continue; }
		Item* const slots[10] = { stats[p]->weapon, stats[p]->shield, stats[p]->helmet,
			stats[p]->breastplate, stats[p]->gloves, stats[p]->shoes, stats[p]->cloak,
			stats[p]->amulet, stats[p]->ring, stats[p]->mask };
		for ( int k = 0; k < 10; ++k ) { before[p][k] = slots[k]; }
	}

	consumeItem(tmp, owner);

	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( !stats[p] ) { continue; }
		Item** slots[10] = { &stats[p]->weapon, &stats[p]->shield, &stats[p]->helmet,
			&stats[p]->breastplate, &stats[p]->gloves, &stats[p]->shoes, &stats[p]->cloak,
			&stats[p]->amulet, &stats[p]->ring, &stats[p]->mask };
		for ( int k = 0; k < 10; ++k )
		{
			// Cleared, but what it held was not the item we destroyed: itemSlot matched a
			// twin. Put it back.
			if ( *slots[k] == nullptr && before[p][k] != nullptr && before[p][k] != it )
			{
				*slots[k] = before[p][k];
				SAM_WARN("ITEM", "destroy: the engine cleared an equipment slot holding an"
					" identical item; restored it.");
			}
		}
	}
}

void SAMItems::drainDestroyQueue()
{
	// Spell removals first. They are queued for the same reason items are (the engine frame a
	// script answered may be casting that spell), each one destroys a spell item through
	// destroyNow, and this is the one point per frame where that is known to be safe.
	SAMSpells::drainRemoveQueue();

	// Then the polymorphs an on_hit_effect asked for (3.15.0): each one deletes the monster it
	// replaces, so they wait for this point too.
	SAMSpells::drainPolymorphs();

	// Then the one container removal the loot module defers: an item taken out of its chest or
	// shop from inside the loot event that was about it, while the engine still wrote to it.
	// Same rule, same safe point; that queue is not keyed by a player's backpack, so it is its own.
	SAMLoot::drainDeferredRemovals();

	if ( s_pendingDestroy.empty() ) { return; }

	// Swapped out first: destroying an item can run engine code, and anything that queues
	// more work during this pass belongs to the NEXT frame, not to an unbounded loop here.
	std::vector<SamPendingDestroy> batch;
	batch.swap(s_pendingDestroy);

	for ( const auto& q : batch )
	{
		Item* it = uidToItem((Uint32)q.uid);
		if ( !it ) { continue; }   // ordinary gameplay got there first; nothing to do
		destroyNow(it, q.owner);
	}
}

void SAMItems::clearDestroyQueue()
{
	s_pendingDestroy.clear();
}

#endif // EDITOR
