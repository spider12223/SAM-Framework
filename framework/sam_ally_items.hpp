/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_ally_items.hpp
	Desc: gear on allies (new in 3.14.0). Read what a monster carries and wears, ask whether an
	      item may be worn, and move the SAME item between a player's backpack, an ally's
	      pockets and its worn slots. See docs/ally-items.md.

	      Game build only (GAME_SOURCES): calls entity and monster code. Host only: monsters
	      are the host's.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

#include "sam_value.hpp"

class Item;
class Stat;

namespace SAMAllyItems
{
	// What a call answers: ok, or the reason it was refused (a short code a script can compare)
	// and a sentence for a player. ticket is set by a give/take that was accepted.
	struct Result
	{
		bool ok = false;
		std::string reason;
		std::string text;
		std::uint32_t ticket = 0;
		std::uint32_t itemUid = 0;   // moveItem: the uid it now has
	};

	// { ok, reason, text }, plus ticket and item_uid when they are not 0.
	SamValue toValue(const Result& r);

	// The player index (0..3) a creature follows, or -1 for a creature that follows nobody
	// (a wild monster, a player, a uid that is nothing).
	int leaderOf(std::uint32_t uid);
	// The item with this uid among what a creature carries and wears, or nullptr.
	Item* carriedItem(Stat* s, std::uint32_t uid);

	// What a monster carries and wears: { pockets = [item...], worn = { helmet = item, ... } }, or
	// nil for a uid that is not a monster. An item is the same row sam_get_inventory gives
	// ({ uid, type, name, count, beatitude, status, identified, equipped }) plus `appearance`.
	// The slots are helmet, breastplate, gloves, shoes, shield, weapon, cloak, amulet, ring, mask.
	// An item a slot points to is listed under worn only, even when it also sits in the list.
	// `attack` (what goes in the weapon slot) and `ac` (what goes in another) are the numbers Barony's
	// AI compares; a pocket row also has `keep` (see keepItem).
	SamValue getInventory(std::uint32_t uid);

	// Item::canUnequip's decision without its side effect (it identifies the item): false for a
	// cursed item its wielder cannot take off. The same rule as the runtimes' samItemCanUnequipQuiet
	// (which are file-local, one per runtime); the ally calls need it in C++.
	bool canUnequipQuiet(const Item* it, const Stat* wielder);

	// Whether the ally `uid` may wear `item` in `slot`. `item` is the uid of an item in the ally's
	// pockets or in a player's backpack on this host, or an item type (a number, a vanilla name or
	// "ns:item"); a uid that names such an item wins over a type with the same number. The checks,
	// in order, and the reason each gives: no_monster, no_ally, bad_slot, unknown_item, wrong_slot,
	// race, cursed_in_slot, then item.on_before_monster_equip (mod_veto). Moves nothing.
	Result canEquip(std::uint32_t uid, const SamValue& item, const std::string& slot);

	// Puts an item from the ally's pockets on, in `slot`. The same checks as canEquip, with
	// not_in_pockets for an item that is not there. The SAME Item is relinked (the uid stays), and
	// what was worn comes back to the pockets; nothing is dropped.
	Result equipItem(std::uint32_t uid, const std::string& slot, std::uint32_t itemUid);

	// Takes what is worn in `slot` back to the pockets (same Item, same uid). Refused: empty_slot,
	// cursed (the engine's rule), pockets_full.
	Result unequipToInventory(std::uint32_t uid, const std::string& slot);

	// Locks or unlocks `slot`: Barony's ally AI will not swap what is worn there for a better item it
	// finds. The lock belongs to the slot (kept in the ally's attributes["samlk"], so it is saved and
	// crosses floors); emptying the slot drops it. Refused: empty_slot.
	Result lockSlot(std::uint32_t uid, const std::string& slot, bool locked);

	// Marks an item in the ally's pockets as only carried, or takes the mark off: Barony's own creature
	// code leaves a kept item alone, and `keep` in its row tells mods to. Saved, and crosses floors.
	// Putting the item on clears it. Refused: no_monster, no_ally, not_in_pockets (not there, or worn).
	Result keepItem(std::uint32_t uid, std::uint32_t itemUid, bool keep);

	// A monster drinks one potion from its pockets, through the engine's own potion function with
	// the monster as drinker, so the effect and sound are a player's drink (there is no message).
	// One is used up. Host only. Refused: no_monster, not_in_pockets (not there, or worn),
	// unsupported (not a potion, or polymorph, an empty bottle, a storm potion), refused (the
	// engine would not let it drink, e.g. vomiting or a strangulation amulet; nothing used up).
	// Or it reads one of four scrolls on what it wears in `slot`, with a player's result: repair, remove
	// curse, enchant armour, enchant weapon. Refused as well: bad_slot, empty_slot, cursed_scroll,
	// wrong_target (that scroll does nothing for that item).
	Result useItem(std::uint32_t uid, std::uint32_t itemUid, const std::string& slot = "");

	// A monster throws one tinkering gadget (itemIsThrowableTinkerTool) from its pockets: at a creature
	// ({ uid }), at a tile ({ x, y }), or straight ahead (nil or {}). Aimed, it is thrown just hard enough
	// to land there. A bomb stays the monster's own, so its friends do not set it off; anything else is the
	// leader's, as if the leader had thrown it: a bot follows them and counts against their limit.
	// Refused, with nothing used up: no_monster, not_in_pockets (not there, or worn), unsupported, broken,
	// bad_target, too_far, and for a bot no_leader and bot_limit.
	Result throwItem(std::uint32_t uid, std::uint32_t itemUid, const SamValue& at);

	// Moves an item from one ally's pockets to another's, both following the same player, at once.
	// `count` 0 is the whole stack: the SAME Item is relinked (uid and keep mark stay). A part is a new,
	// unmarked item. Refused, with nothing changed: no_ally, same_ally, not_owner, equipped,
	// not_in_pockets, busy (a give or take is out on it), bad_count, pockets_full.
	Result moveItem(std::uint32_t uid, std::uint32_t toUid, std::uint32_t itemUid, int count);

	// ---- moving between a player and an ally (a player who plays on this machine)

	// Hand an item from `player`'s backpack to one of their allies / take one out of its pockets.
	// `count` 0 is the whole stack. ok means ACCEPTED: the outcome arrives as
	// item.on_ally_transfer_done or item.on_ally_transfer_failed (both carry the ticket), never
	// from the call itself, so a mod has one code path; a run that ends first takes its waiting
	// transfers with it, with no event. Nothing moves until the next tick().
	// Refused at the call: no_ally, not_owner, unknown_item, equipped, cursed, busy, pockets_full,
	// backpack_full (a player on this machine only), bad_count, stock_peer (a player whose game does
	// not run S.A.M.). A remote give whose player's game does not answer in 5 seconds fails no_answer.
	Result giveItem(int player, std::uint32_t allyUid, std::uint32_t itemUid, int count);
	Result takeItem(int player, std::uint32_t allyUid, std::uint32_t itemUid, int count);

	// Called once a game tick on the host: completes the transfers waiting for it and fires their
	// events. A transfer whose ally or item went away in between fails with the reason, and
	// nothing is lost: the item never left its owner.
	void tick();

	// ---- a player on another machine. The give asks that machine to take the item off itself
	// (onGiveRequest runs THERE) and the item is made in the pockets when its reply arrives
	// (onGiveReply, on the host). Registered with SAMNet by this module; public so the tests can
	// call them without a socket.
	void onGiveRequest(const std::string& body);
	void onGiveReply(int from, const std::string& body);
	void onHello(int player);   // a repaired connection: a request that was out may be lost
	void onClear();             // a game ended or a new run started
}
