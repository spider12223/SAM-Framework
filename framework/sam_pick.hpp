/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_pick.hpp
	Desc: a player pointing at one of their own items for a mod.

	  sam_pick_item    opens the backpack, greys what does not fit and makes the next
	                   click on an item the answer (player.on_item_picked)
	  ui.on_item_drop  an item let go over a mod's button

	Both happen on the machine of the player who points; the event fires on the host.

	OP -- EventFirst+3, client -> host: ITEM [u8 0 picked, 1 dropped][u32 the owner's item
	      uid, 0 = cancelled][str8 mod][str8 pick id or panel][str8 widget].

-------------------------------------------------------------------------------*/

#pragma once

#include <string>

class Item;
class SamValue;

namespace SAMPick
{
	// options { text, items, with_data, without_data }. One pick a player at a time: another mod's is
	// cancelled, with its event. False with `why` when refused.
	bool start(const std::string& ns, const std::string& id, const SamValue& opts, int player, std::string& why);
	// sam_pick_item(id, nil): the mod no longer wants an answer, so there is no event.
	bool stop(const std::string& ns, const std::string& id, int player);

	// ---- the engine's side
	bool fits(int player, const Item* item);   // false: grey this slot. True while nothing is picked.
	// The mouse is over `item`, or over nothing. True when the press was the pick's, not the game's.
	bool click(int player, const Item* item);
	bool dropped(int player, const Item* item);   // let go over a mod's button: true when it was one
	void step();   // once a frame
}
