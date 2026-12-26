/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_pick.cpp
	Desc: a player pointing at one of their own items for a mod. See sam_pick.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_pick.hpp"
#include "sam_catalog.hpp"
#include "sam_event.hpp"
#include "sam_item_data.hpp"
#include "sam_mp_inventory.hpp"
#include "sam_net.hpp"
#include "sam_ui.hpp"
#include "sam_value.hpp"
#include "sam_windows.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "items.hpp"
#include "player.hpp"
#include "input.hpp"
#include "net.hpp"
#include "engine/audio/sound.hpp"

#include <set>

namespace
{
	constexpr std::uint8_t OP_ITEM = SAMNet::Op::EventFirst + 3;
	enum What : std::uint8_t { PICKED, DROPPED };

	struct Pick
	{
		std::string ns, id, text;   // id "" = none
		std::set<int> types;        // empty = any
		std::string with, without;  // a key of the item's data
		bool seen = false;          // the backpack has been open since
		Uint32 since = 0;
	};
	Pick s_pick[MAXPLAYERS];
	bool s_note = false;

	void fire(int player, What what, std::uint32_t uid, const std::string& ns, const std::string& a, const std::string& b)
	{
		int owner = -1;
		const Item* item = uid ? uidToItem((Uint32)uid) : nullptr;
		if ( uid && !item ) { item = SAMMpInventory::findMirrorItem(uid, &owner); }
		if ( uid && !item ) { return; }
		SamEvent ev(what == PICKED ? "player.on_item_picked" : "ui.on_item_drop");
		ev.i("player", (long long)player).s("mod", ns);
		if ( what == PICKED ) { ev.s("id", a); } else { ev.s("panel", a).s("widget", b); }
		ev.i("item_uid", (long long)uid).i("item_type", item ? (long long)item->type : -1)
			.s("item_name", item ? SAMMpInventory::inventoryName(item->type) : "");
		ev.fire();
	}

	void tell(int player, What what, const Item* item, const std::string& ns, const std::string& a, const std::string& b = "")
	{
		const std::uint32_t uid = item ? (std::uint32_t)item->uid : 0;
		if ( multiplayer != CLIENT ) { fire(player, what, uid, ns, a, b); return; }
		SAMNet::Writer w;
		w.u8(what);
		w.u32(uid);
		w.str8(ns);
		w.str8(a);
		w.str8(b);
		SAMNet::sendToHost(OP_ITEM, w.buf);
	}

	void onItem(int from, const std::string& body)
	{
		if ( from <= 0 || from >= MAXPLAYERS || client_disconnected[from] ) { return; }
		SAMNet::Reader r(body);
		const std::uint8_t what = r.u8();
		const std::uint32_t ownerUid = r.u32();
		const std::string ns = r.str8(), a = r.str8(), b = r.str8();
		if ( !r.ok || what > DROPPED ) { return; }
		// 0 when their game has not reported that item yet: it cannot be named here, so a pick reads as cancelled.
		const std::uint32_t uid = ownerUid ? SAMMpInventory::proxyFor(from, ownerUid) : 0;
		if ( uid || what == PICKED ) { fire(from, (What)what, uid, ns, a, b); }
	}

	bool theirOwn(int player, const Item* item)
	{
		return item && item->node && stats[player] && item->node->list == &stats[player]->inventory && itemCategory(item) != SPELL_CAT;
	}

	// The pick is over before anybody hears of it: a handler may start the next one.
	void answer(int player, const Item* item)
	{
		const Pick p = s_pick[player];
		s_pick[player] = Pick();
		tell(player, PICKED, item, p.ns, p.id);
	}

	SAMNet::ClearHook s_clear([]() { for ( Pick& p : s_pick ) { p = Pick(); } });

	struct Registrar { Registrar() { SAMNet::onHostOp(OP_ITEM, &onItem); } };
	Registrar s_registrar;
}

bool SAMPick::start(const std::string& ns, const std::string& id, const SamValue& opts, int player, std::string& why)
{
	if ( player < 0 ) { player = SAMNet::defaultScreenPlayer(); }
	if ( player < 0 || player >= MAXPLAYERS || !players[player]->isLocalPlayer() ) { why = "there is no such player."; return false; }
	if ( id.empty() || id.size() > 64 ) { why = "the id must be 1 to 64 bytes."; return false; }
	if ( !opts.isNil() && !opts.isMap() ) { why = "the options must be a table { text, items, with_data, without_data }."; return false; }
	for ( const char* key : { "text", "with_data", "without_data" } )
	{
		if ( opts.wrongType(key, SamValue::Type::Str) ) { why = std::string(key) + " must be a string."; return false; }
	}
	Pick p;
	p.ns = ns;
	p.id = id;
	p.text = opts.str("text", "Choose an item").substr(0, 200);
	p.since = ticks;
	if ( const SamValue* items = opts.get("items") )
	{
		const std::vector<SamValue> one = { *items };
		for ( const SamValue& kind : items->type == SamValue::Type::Arr ? items->arr : one )
		{
			if ( kind.isNil() ) { continue; }
			if ( kind.type != SamValue::Type::Str || !SAMCatalog::itemTypes(kind.s, p.types) )
			{
				why = kind.type == SamValue::Type::Str ? "there is no item or category '" + kind.s + "'." : "items must be a name or a list of names.";
				return false;
			}
		}
	}
	const std::string with = opts.str("with_data", ""), without = opts.str("without_data", "");
	if ( !with.empty() ) { p.with = SAMItemData::fullKey(ns, with); }
	if ( !without.empty() ) { p.without = SAMItemData::fullKey(ns, without); }
	if ( !SAMWindows::open(player, "inventory", why) ) { return false; }
	const Pick before = s_pick[player];
	s_pick[player] = p;
	if ( !before.id.empty() && ( before.ns != ns || before.id != id ) ) { tell(player, PICKED, nullptr, before.ns, before.id); }
	return true;
}

bool SAMPick::stop(const std::string& ns, const std::string& id, int player)
{
	if ( player < 0 ) { player = SAMNet::defaultScreenPlayer(); }
	if ( player < 0 || player >= MAXPLAYERS || s_pick[player].id != id || s_pick[player].ns != ns ) { return false; }
	s_pick[player] = Pick();
	return true;
}

bool SAMPick::fits(int player, const Item* item)
{
	if ( player < 0 || player >= MAXPLAYERS || s_pick[player].id.empty() || !item || !item->node ) { return true; }
	const Pick& p = s_pick[player];
	return theirOwn(player, item) && ( p.types.empty() || p.types.count((int)item->type) )
		&& ( p.with.empty() || SAMItemData::holds(item, p.with) )
		&& ( p.without.empty() || !SAMItemData::holds(item, p.without) );
}

bool SAMPick::click(int player, const Item* item)
{
	if ( player < 0 || player >= MAXPLAYERS || s_pick[player].id.empty() ) { return false; }
	Input& in = Input::inputs[player];
	const bool mouse = inputs.bPlayerUsingKeyboardControl(player);
	if ( ( mouse && in.consumeBinaryToggle("MenuRightClick") ) || in.consumeBinaryToggle("MenuCancel") )
	{
		Player::soundCancel();
		answer(player, nullptr);
		return true;
	}
	if ( !item || !( ( mouse && in.consumeBinaryToggle("MenuLeftClick") ) || in.consumeBinaryToggle("MenuConfirm") ) ) { return false; }
	if ( !fits(player, item) ) { playSoundPlayer(player, 90, 64); return true; }   // the game's own "no"
	Player::soundActivate();
	answer(player, item);
	return true;
}

bool SAMPick::dropped(int player, const Item* item)
{
	std::string ns, panel, widget;
	if ( !theirOwn(player, item) || !SAMUi::takeDrop(player, ns, panel, widget) ) { return false; }
	tell(player, DROPPED, item, ns, panel, widget);
	return true;
}

void SAMPick::step()
{
	std::string text;
	for ( int player = 0; player < MAXPLAYERS; ++player )
	{
		Pick& p = s_pick[player];
		if ( p.id.empty() ) { continue; }
		const bool open = SAMWindows::isOpen(player, SAMWindows::find("inventory"));
		p.seen |= open;
		// Half a second for the backpack to appear; after that, closing it means "never mind".
		if ( !open && ( p.seen || ticks - p.since > TICKS_PER_SECOND / 2 ) ) { answer(player, nullptr); continue; }
		if ( click(player, nullptr) ) { continue; }
		text = p.text;
	}
	if ( text.empty() && !s_note ) { return; }
	s_note = !text.empty();
	SAMUi::note(text);
}
