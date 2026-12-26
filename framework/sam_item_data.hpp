/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_item_data.hpp
	Desc: what a mod wrote on one item -- sam_set_item_data / sam_get_item_data / sam_customize_item.

	WHERE IT IS KEPT. Barony's Item has no spare field and its uid does not outlive a save, but its
	`appearance` goes everywhere the item goes: the ground, a chest, a shop, another player, the save.
	Only appearance % variations is ever looked at, so an item that carries data gets an unused number
	with the same remainder, and the data is kept in a table under that number. The item itself looks
	and works as before, with or without S.A.M.

	ONE NUMBER, ONE ITEM. A thing that never stacks keeps its number and the table changes. Things that
	stack may share a number with others split off the same pile, so a change gives this pile a new one.
	Two piles merge only when their data is the same (itemCompare).

	ONLINE. The host owns the table and sends it to every S.A.M machine, so scripts can read it there
	and piles merge the same way. A joiner's own item gets its number from OP_LOOK, on their machine.

	SAVES. The part of the table the save's items use is written into it (SAMSaves::addItemData).

	A WHOLE KIND of item (sam_customize_item with a name) is a second, smaller table under the item
	type. It is not saved: the mod says it again when a run starts.

	OPS -- InventoryFirst+1, +2, +4, host -> client: LOOK [u32 the owner's item uid][u32 appearance],
	       DATA [json { number: { key: value } }], KIND [str8 kind][str16 json, "null" = gone].

	No-op without a mod: the table is empty, and every hook asks that first.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <set>
#include <string>
#include <vector>

#include "sam_value.hpp"

class Item;

namespace SAMItemData
{
	// True for the types whose appearance is not only a look: a tome's spell, a robot's health, a
	// scepter's charges, which book it is. They can carry no data.
	bool appearanceIsGameplay(int type);

	// "key" is the calling mod's own ("ns:key"); "other:key" is that mod's.
	std::string fullKey(const std::string& ns, const std::string& key);
	// Host. `json` "null" takes the key away. False with `why` when refused.
	bool set(long long uid, const std::string& key, const std::string& json, std::string& why);
	// The JSON under that key, or "".
	std::string get(long long uid, const std::string& key);
	bool holds(const Item* item, const std::string& key);   // any machine

	// A number nobody uses that every reader of `appearance` takes for the item's own.
	std::uint32_t newNumber(const Item* item);

	// What sam_customize_item changed on one item (the key "sam:custom" of its data) or on its kind.
	// Colours are the engine's (makeColor), pictures are paths on this machine; 0 and "" = the item's own.
	struct Custom
	{
		struct Row { std::string icon, text; std::uint32_t color = 0; };
		std::string name;
		std::uint32_t nameColor = 0;
		std::vector<Row> rows;       // sam_item_box.cpp: under the game's own rows
		std::string tooltip;         // lines for the end of its tooltip
		std::string label;           // where "Uncursed" stands
		std::uint32_t labelColor = 0;
		std::string framePicture;    // the box's border and background
		std::uint32_t framePaint = 0;   // or the game's in this colour, 0xRRGGBBAA
		std::string icon, badge;     // in every slot; the badge is the small one in its corner
		std::vector<std::string> actions;   // entries of its right-click menu
		double weight = 1.0;
		bool unbreakable = false;
	};
	const Custom* custom(const Item* item);   // nullptr for every item nobody customised
	// Host. Pictures are `ns`'s. A nil `opts` gives the item back as it was. False with `why` when refused.
	bool customize(const std::string& ns, long long uid, const SamValue& opts, std::string& why);
	// The same for every item of a kind (SAMCatalog::itemTypes). One with a set of its own ignores it.
	bool customizeKind(const std::string& ns, const std::string& kind, const SamValue& opts, std::string& why);
	std::uint32_t revision();   // another number after any of it changed: a box on the screen is stale

	bool any();
	bool has(std::uint32_t appearance);
	// items.cpp itemCompare: two items whose data differs are two different items.
	bool same(std::uint32_t a, std::uint32_t b);

	std::string save(const std::set<std::uint32_t>& used);
	void load(const std::string& json);   // "" = nothing: a new character
}
