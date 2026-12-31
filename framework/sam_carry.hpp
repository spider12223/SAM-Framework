/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_carry.hpp
	Desc: more room for things: rows under the backpack (sam_set_backpack_rows), stashes with a name
	      (sam_set_chest_stash) and rings worn beside the one in the ring slot (sam_set_extra_rings).

	THE BACKPACK. The game has room for rows under the grid already, for the backpack cloak. A mod's
	rows are added to the cloak's two, MAX_ROWS in all, or SPLIT_ROWS where the screen is split and
	there is no room for more. What does not fit when rows go away falls to the floor, as it does
	when the cloak comes off.

	STASHES. The game has one list for its void chests, stats[0]->void_chest_inventory. A chest that
	was given a stash name reads a list of that name instead. The host owns the lists.

	EXTRA RINGS. An extra ring stays in the backpack, marked as worn, and rings() names it after the
	one in the slot wherever the game asks for a ring's power. Which ones are worn is decided on the
	player's own machine; the host sees them in its copy of that backpack (sam_mp_inventory.hpp).
	Nobody else asks for a ring's power.

	SAVES. One text under kSaveKey, a line for each thing. A stash keeps a mod's items by name, and
	keeps the lines of a mod that is not on.

	OP -- host -> client: EntityFirst+11 ROOM [u8 player][u8 rows][u8 extra rings].

	No-op without a mod: no rows, no names, no extra rings, and every hook asks that first.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <set>
#include <string>

class Entity;
class Frame;
class Item;
class Stat;
class SamValue;
struct list_t;

namespace SAMCarry
{
	constexpr int MAX_ROWS = 5;
	constexpr int SPLIT_ROWS = 2;
	constexpr int MAX_RINGS = 4;
	constexpr const char* kSaveKey = "sam_carry";

	// Any machine. What mods gave `player`; 0 for an index that is no player.
	int rows(int player);
	int extraRings(int player);
	// Host. False with `why` for a bad player or number.
	bool setRows(int player, int rows, std::string& why);
	bool setExtraRings(int player, int count, std::string& why);

	// The rows to show under the grid of a player whose cloak gives `cloak` of them.
	int rowsUnderGrid(int player, int cloak);
	void drawBag(Frame& bag, int rows);   // the bag's picture, as tall as its rows

	// Host. The list a void chest reads: the game's own, or the one of its name.
	list_t* stash(const Entity* chest);
	// Host. A new, empty chest on a tile (or filled as the game fills them), as sam_spawn_chest says. 0 with `why`.
	std::uint32_t spawnChest(int tileX, int tileY, const SamValue& opts, std::string& why);
	list_t* stashOpenBy(int player);      // the game's own when they have no such chest open
	// Host. "" is the game's own. An open chest shows the new list to whoever looks into it.
	bool nameStash(Entity& chest, const std::string& name, std::string& why);
	// Host. What a joiner sees in a chest comes in messages of its own, which can overtake the one that opens it. Both end
	// with this number, so the joiner's game knows what belongs together (net.cpp, CHST and CITM). 0 without mods.
	unsigned char newPage();

	// The rings these stats wear, the one in the slot first. No nullptr among them.
	struct Rings
	{
		Item* ring[1 + MAX_RINGS];
		int count = 0;
		Item* const* begin() const { return ring; }
		Item* const* end() const { return ring + count; }
	};
	Rings rings(const Stat* stats);
	Item* ring(const Stat* stats, int type);   // one of that type, or nullptr
	bool isExtraRing(const Item* item, int player);
	// useItem, on the player's own machine: true when the extra ring slots dealt with this ring.
	bool useRing(Item& item, int player);

	void onFloorChange();                 // host and singleplayer
	void watch(int player);               // host and singleplayer, every tick: the events of extra rings

	std::string save();
	void load(const std::string& text);   // "" forgets everything
	void itemNumbers(std::set<std::uint32_t>& used);   // SAMSaves::addItemData: the stashes' items
}
