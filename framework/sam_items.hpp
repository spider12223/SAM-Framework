/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_items.hpp
	Desc: runtime custom item/weapon registry.

	Custom items are registered into Barony's global `items[]` table at reserved
	slots starting at SAM_ITEM_ID_BASE (5000). `items[]` is sized to NUM_ITEM_SLOTS
	(see items.hpp) so these slots exist; `NUMITEMS` (the built-in item count) is
	left unchanged, so vanilla loops and random item generation never touch the
	custom range. A custom item's `type` is simply its 5000+ slot, so every vanilla
	`items[item->type]` access resolves correctly once it's registered.

	Custom inventory ICONS are loaded from the mod folder at runtime: the icon PNG's
	absolute path is written into items[id].images, which the inventory UI draws via
	Image::get -- the same path class portraits use. Custom 3D MODELS are not loaded
	yet; a custom item borrows a category-appropriate vanilla item's model as a
	placeholder, so it renders safely if ever spawned.

	Unlike the class loader, this whole file compiles into both the game and the
	editor -- it only touches `items[]` and list helpers, which exist in both.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>
#include <vector>
#include <map>
#include <cstdint>   // uint32_t in the deferred-destroy queue; this header stays free of SDL

#include "sam_worn.hpp" // SAMWhileWorn

struct SAMModManifest;  // from sam_workshop.hpp (full type only needed in the .cpp)
class Item;             // items.hpp (only pointers cross this header)
class Entity;           // entity.hpp (only pointers cross this header)

// Custom item ids occupy [5000, NUM_ITEM_SLOTS). Chosen well above NUMITEMS.
static const int SAM_ITEM_ID_BASE = 5000;

// Framework-owned items live ABOVE every mod id, at fixed numbers that never move.
// See the NUM_ITEM_SLOTS comment in items.hpp for why load-order ids would corrupt saves.
static const int SAM_BUILTIN_ITEM_ID_BASE = 6000;
static const int SAM_ITEM_HUNTERS_WORKBENCH = 6000;

// One parsed item JSON (mirrors item.schema.json).
struct SAMItemDef
{
	std::string id;                 // "namespace:item"
	int numericId = 0;              // assigned runtime slot (>= SAM_ITEM_ID_BASE)
	std::string modNamespace;
	std::string modPath;            // absolute mod folder (used to resolve the icon PNG)

	std::string nameIdentified;
	std::string nameUnidentified;
	std::string description;        // hover-tooltip body (injected into ItemTooltips)
	std::string category;           // "WEAPON" etc. (Barony Category enum name)
	std::string slot = "NO_EQUIP";  // ItemEquippableSlot enum name
	int weight = 0;
	int goldValue = 0;
	int level = -1;                 // -1 = excluded from random generation

	// Mod-supplied .vox models. The path is the mod-relative one the modder wrote, which
	// IS its PhysFS logical path (a mod folder is mounted at the root), e.g.
	// "models/mymod/sword.vox". Registered + resolved to an engine model index by
	// registerModModels(); overrides modelFromItem when both are set.
	std::string model;              // world/held model
	std::string modelFp;            // optional separate first-person model
	// v2.5 state models. Keys: broken, cursed, blessed, unidentified. Each optional; an
	// undeclared state falls through to `model` / `modelFp`. Resolved to engine indices by
	// registerModModels, like every other model reference.
	std::map<std::string, std::string> modelStates;
	std::map<std::string, std::string> modelFpStates;
	std::map<std::string, int> modelStateIdx;
	std::map<std::string, int> modelFpStateIdx;
	// The "attack" entry of the two: not a state of the item but its look in the middle of an
	// attack (a bow pulled back, a whip cracking). See attackModel below.
	std::string modelAttack;
	std::string modelFpAttack;
	std::string modelFromItem;      // vanilla ItemType name (e.g. "SILVER_SHIELD") to clone the 3D model from
	std::string icon;               // mod-relative PNG path -- loaded into the inventory icon

	// "worn_like": the vanilla item (ItemType NAME, e.g. "HAT_BOUNTYHUNTER") this item is worn
	// like on the body. Barony decides where a hat or mask sits by comparing its MODEL with the
	// vanilla models it knows (the per-body model_positions.json tables plus hardcoded HAT_*
	// checks), and which arm or leg model to draw for gloves and boots by comparing the item
	// TYPE with vanilla types. A mod's own .vox matches none of them, so a hat authored lying on
	// its side the way the vanilla hats are is worn sideways, and gloves or boots draw nothing.
	// Resolved when the item registers: wornLikeType is the vanilla type, or -1 for none.
	// Gloves and boots always get one (see registerItemAt), because the engine has no row for
	// a custom type there at all.
	std::string wornLike;
	int wornLikeType = -1;

	// Which weapon skill this item trains and scales off: "sword", "axe", "mace",
	// "polearm", "ranged", "thrown" or "unarmed". Empty = "sword" for an equippable
	// weapon, which is what every custom weapon silently behaved as before this existed.
	// Barony decides a weapon's skill by comparing the item TYPE against a hardcoded list
	// of vanilla types, so a custom id matches nothing and the engine answers -1: no skill
	// XP, the UNARMED damage table, no damage variance, no durability scaling. Declaring
	// it here is what makes a custom axe actually an axe.
	std::string weaponSkill;

	// "attack_like": the vanilla weapon this one swings or shoots like, as an ItemType number,
	// or 0. The engine asks samAttackLike (items.hpp) wherever a weapon's type decides that.
	int attackLike = 0;

	// Engine traits this item opts into: "ranged", "quiver", "foci", "instrument",
	// "thrown_ball", "shield_slot", "potion_bad", "automaton_food", "tinker_throwable",
	// "usable", "beatitude_ac" and "unbreakable" (never loses condition).
	// Barony decides each of those by checking the item against a hardcoded list of vanilla
	// types, which a custom item can never be on. Naming one here puts the item on the list.
	std::vector<std::string> traits;

	// Per-kit crafting-panel skin. Only meaningful on an item used as a custom tinkering
	// kit. Maps a panel ROLE ("base", "drawer", "cost_backing", ...) to a mod-relative PNG.
	// Every role is optional; a role the mod does not supply keeps the vanilla art, so a
	// partial skin is legal and a kit with no entry at all looks exactly like vanilla.
	std::map<std::string, std::string> kitUi;

	std::map<std::string, int> attributes;
	// Spell-payload attributes (spellbook_spell / foci_spell / tome_spell / magicstaff_spell)
	// whose JSON value was a STRING -- a vanilla spell name ("SPELL_FIREBALL") or a custom
	// "namespace:spell". They cannot be resolved at parse time because custom spells load
	// AFTER items, so they are stashed here and turned into numeric ids by
	// SAMItems::resolveSpellAttributes() once every spell is registered.
	std::map<std::string, std::string> spellAttrPending;
	// A weapon's own on-hit status, for melee hits. onHitEffect is the exact id of a custom
	// effect ("ns:effect") or a vanilla name ("EFF_SLOW", "poisoned"); it is turned into an effect slot
	// once every mod has loaded (SAMItems::resolveEffects). onHitChance is a fraction, 0.0 to 1.0:
	// -1 (left out) means every hit, an explicit 0 means never. onHitDuration is ticks, 50 to a second:
	// 0 means the effect's own duration, else 250.
	std::string onHitEffect;
	double onHitChance = -1.0;
	int onHitDuration = 0;
	mutable int onHitEffectSlot = -1;   // resolved engine slot, -1 = none or unknown
	SAMWhileWorn whileWorn;             // "while_worn": what it gives whoever wears or holds it
	bool stackable = false;
	int magicLevel = 0;
};

// v0.7.0 Feature 5: a runtime override of an existing item slot's base fields. Only
// the has-flagged fields are written; `attributes` are MERGED (existing vanilla keys
// like ATK/AC survive). Originals are snapshotted on first patch and restored on unload.
struct SAMItemPatch
{
	bool hasWeight = false;   int weight = 0;
	bool hasValue = false;    int value = 0;
	bool hasLevel = false;    int level = 0;
	bool hasCategory = false; std::string category;   // Category enum name
	bool hasSlot = false;     std::string slot;       // ItemEquippableSlot enum name
	bool hasTooltip = false;  std::string tooltip;
	bool hasNameId = false;   std::string nameIdentified;
	bool hasNameUnid = false; std::string nameUnidentified;
	std::map<std::string, int> attributes;            // merged into items[id].attributes
};

class SAMItems
{
public:
	// Read + register every item JSON declared in a mod manifest, into items[]
	// starting at SAM_ITEM_ID_BASE. Additive across manifests within one load
	// cycle; call clear() first each cycle.
	static void loadFromManifest(const SAMModManifest& manifest);

	// Free the image lists we allocated for custom slots, wipe the registry, and
	// reset the id counter to SAM_ITEM_ID_BASE.
	static void clear();

	// Number of custom items currently registered.
	static int count();

	// Look up a registered item by its runtime slot id (>= 5000). null if none.
	static const SAMItemDef* getItem(int itemId);

	// Reverse lookup: runtime slot id for a "namespace:item" id string, or -1.
	static int itemIdForIdString(const std::string& idString);

	// Save-file identity. Numeric ids are handed out per mod SET (sorted by namespace,
	// then declaration order), so a save has to remember what each id MEANT.
	//   saveIdTable()       -> "5000=ns:a;5001=ns:b;..." for every registered custom item
	//                          (written into the save's additional_data as "sam_itemids").
	// SAMSaves::resolve reads it back.
	static std::string saveIdTable();

	// Custom item ids eligible for RANDOM GENERATION in `category` at a dungeon depth
	// between minLevel and maxLevel, appended to `out`. This is how modded items reach
	// chests, shops, floor drops and monster inventories.
	//
	// The engine cannot simply widen its own loop to cover the custom id band: those slots
	// are zero-initialised, so an UNREGISTERED one reads back as category WEAPON at level 0
	// and would pass the filter -- flooding every weapon roll with phantom items even with
	// no mod loaded. Asking the registry means only real, declared items are ever offered,
	// and with no mod the answer is always "none", so the vanilla RNG stream is untouched.
	//
	// An item opts OUT with "level": -1, which is exactly what that field has always meant.
	static void lootCandidates(int category, int minLevel, int maxLevel, std::vector<int>& out);

	// v0.7.0 Feature 5: override an existing item slot's base fields (vanilla or custom).
	// Snapshots the slot's originals on the first patch; reverted by clear() on unload.
	// Returns false if id is out of range [0, NUM_ITEM_SLOTS).
	// In multiplayer, a client that joins takes the host's whole patched table (sam_items.cpp).
	static bool patchItem(int id, const SAMItemPatch& patch);

	// Absolute, Image::get-ready path to a custom item's inventory icon PNG, or ""
	// if the slot isn't a registered custom item / has no icon. The inventory
	// renderer calls this for type >= SAM_ITEM_ID_BASE so a custom slot serves its
	// own icon directly, independent of the vanilla images[]/appearance indexing.
	static std::string getIconPath(int itemId);

	// How long a weapon's on_hit_effect lasts, in ticks: its own on_hit_duration, else the effect's
	// declared duration, else 5 seconds. One answer for the combat code and the tooltip line, so
	// what the tooltip says is what a hit does.
	static int onHitDurationTicks(const SAMItemDef& def);

	// The shared "mod-relative image path -> a path the image loader can open" resolver. Item
	// icons use it, and so do spell icons. Returns "" when nothing was found, after logging one
	// warning that names the file it looked for. module / example / fallback only change the
	// wording of that warning ("SPELLS", "spells/shadow_bolt.png", "the generic spell icon").
	static std::string resolveModImage(const std::string& modPath, const std::string& rel,
		const char* field, const std::string& ownerId, const char* module = "ITEMS",
		const char* example = "items/images/foo.png", const char* fallback = "the default icon");

	// The model a custom item should draw given its state, or -1 to use its ordinary one.
	// Called from itemModel / itemModelFirstperson, which both hold the Item, so this needs
	// no new plumbing and nothing new on the wire: status, beatitude and identified are all
	// already saved and networked.
	static int stateModelFor(int itemType, int status, int beatitude, bool identified, bool firstPerson);

	// Absolute path to this kit's art for one panel role, or "" when the item declares no
	// skin, omits that role, or the file is missing. The caller falls back to vanilla art.
	static std::string getKitUiPath(int itemId, const std::string& role);

	// The proficiency (PRO_SWORD / PRO_AXE / ...) this custom weapon uses, or -1 when the
	// id is not a registered custom item. The engine asks this from getWeaponSkill.
	static int weaponSkillFor(int itemId);

	// Weapons with "attack_like" and a model of their own. The game counts on from a weapon's
	// model number for its other looks (a bow pulled back is the next one), and it holds a
	// weapon by comparing model numbers. A mod's own model fits neither, so:
	//   likeModel    which of the game's models `sprite` stands for, to compare with
	//   attackModel  what to draw where the game would draw its own model `vanilla`: the
	//                weapon's "attack" model, or its ordinary one when it has none
	// Both hand back what they were given (sprite / vanilla) for any model that is not such a
	// weapon's own.
	static int likeModel(int sprite, bool firstPerson);
	static int attackModel(int sprite, int vanilla, bool firstPerson);

	// "worn_like", for a hat or a mask. Given a worn limb's model index, the model the engine's
	// placement code should compare: the vanilla twin's worn model when the index is a mod
	// item's OWN model and the item names a twin, otherwise the index unchanged. Only a mod's
	// own appended models are ever mapped, so a vanilla model always comes back as itself.
	// Use it through SAMWornAsTwin below rather than directly.
	static int wornSpriteFor(int sprite);

	// "worn_like", for gloves and boots. The vanilla type the engine should pick the arm or leg
	// model by: itemType itself for a vanilla item, otherwise what the custom item resolved at
	// load (its worn_like, or the pair its placeholder model came from). A custom glove or boot
	// type never comes back, because the engine has no arm or leg model for one.
	static int wornTypeFor(int itemType);

	// The mask ladder in each body's limb code: a run of statements rather than one function,
	// so it cannot hold a SAMWornAsTwin without a new block. Begin right before it and end right
	// after it. Not nestable, and nothing between the two may leave early. Both limbs may be
	// null. No-op with no mod hat or mask that names a twin.
	static void wornAsTwinBegin(Entity* mask, Entity* helm);
	static void wornAsTwinEnd();

	// Write a def at a FIXED id, outside the load-order allocator. Only the framework's
	// own built-ins use this; a mod can never reach the reserved band.
	static bool registerBuiltinAt(int id, SAMItemDef def);

	// Load every custom .vox a registered item asked for via its "model"/"model_fp"
	// field, and point the item at it. Must be called from Mods::loadMods AFTER the
	// engine's own model-replacement pass -- see sam_models.hpp for why the ordering
	// matters and why growing the model tables is only safe at that exact point.
	// No-op when no item ships a model.
	static void registerModModels();

	// Re-stamp custom item slots and re-inject their tooltips after a vanilla data
	// reload. initGameDatafiles' readTooltipsFromFile clears the whole tooltip map,
	// wiping our "tooltip_sam_*" entries; call this right after those reads so custom
	// items keep their ATK / weight / value rows and real hover tooltip. Idempotent.
	static void reapplyAfterDataReload();

	// Resolve string-valued spell-payload attributes (spellbook_spell / foci_spell /
	// tome_spell / magicstaff_spell) into numeric spell ids, now that every custom spell
	// is registered. A value with ':' is a custom "namespace:spell"; anything else is a
	// vanilla spell name ("SPELL_FIREBALL"). Writes the id into BOTH the registry def and
	// the live items[] slot, so it survives a later data reload. Call from the loader after
	// SAMSpells::loadFromManifest has run for every mod. No-op when nothing is pending.
	static void resolveSpellAttributes();

	// Turn every item's on_hit_effect into an engine effect slot (custom "ns:effect" or a vanilla
	// name). Call after every mod has loaded: an effect may come from a mod that loads later. Warns
	// once per item whose effect names nothing.
	static void resolveEffects();

	// Name of a Category enum value ("WEAPON", "ARMOR", "GEM", ...), or "" if unknown.
	// Reverse of the internal categoryFromName; lets scripts read an item's category.
	static std::string categoryName(int category);

	// ---- deferred destruction ---------------------------------------------------
	// A script can only run because the engine called into it, and that engine frame is
	// still holding the item pointer: useItem keeps using `item` after firing
	// player.on_item_use (items.cpp), and dropItem dereferences after
	// player.on_item_dropped (items.cpp). So a script-initiated destroy is
	// NEVER safe to perform on the spot, and there is no case to detect: it is always
	// queued and always drained later.
	//
	// queueDestroy returns false only for a uid it can already tell will be refused
	// (equipped, or not resolvable), so a script gets a truthful answer immediately rather
	// than a success that quietly does nothing.
	static bool queueDestroy(uint32_t itemUid, int owner);

	// Null every raw Item* the UI keeps outside the inventory list (an open book, ...) before an
	// item changes owner without being freed: list_RemoveNode misses some of them.
	static void forgetItemPointer(const Item* it);

	// Called once per frame from game.cpp, after gameLogic() has returned and before any
	// script runs, so nothing on the stack can be holding what we are about to free. On a
	// multiplayer CLIENT, game.cpp never calls it (that call is host-only), so the inventory
	// mirror's tick hook drains it there: a destroy the host carried to the item's owner
	// (sam_remove_item, sam_set_item_count 0) is queued on the owner's machine and has to be
	// drained on the owner's machine. It also drains SAMSpells' removal queue, because
	// removing a spell destroys its spell item and has the same "not while the engine holds
	// it" rule, and SAMLoot's deferred container removals (an item removed from its chest or
	// shop inside the loot event about it) for the same reason again.
	static void drainDestroyQueue();

	// Forget every queued destroy without doing it (the game ended). A uid never names a
	// different item later in the same process, so this is tidiness rather than safety.
	static void clearDestroyQueue();

	// Destroy one item of `owner`'s backpack NOW, with every precaution the drain takes (UI
	// pointers dropped, a worn twin's slot restored). Only for callers that are themselves at
	// the drain's safe point, like SAMSpells::drainRemoveQueue. Refuses a worn item.
	static void destroyNow(Item* item, int owner);
};

// For as long as it lives, a worn hat or mask limb READS as its "worn_like" twin's model, so
// every placement rule the engine keys on the model places it like that twin: the per-body
// model_positions.json tables, the hardcoded HAT_* and hood checks, and the helm-and-mask
// expansion. The limb's own model is put back when it ends, before anything draws or is sent
// to a client. Does nothing for a vanilla model, and nothing at all with no mod loaded.
class SAMWornAsTwin
{
public:
	explicit SAMWornAsTwin(Entity* limb);
	~SAMWornAsTwin();
	SAMWornAsTwin(const SAMWornAsTwin&) = delete;
	SAMWornAsTwin& operator=(const SAMWornAsTwin&) = delete;
private:
	Entity* m_limb = nullptr; // null = nothing to undo
	int m_own = 0;
	int m_twin = 0;
};
