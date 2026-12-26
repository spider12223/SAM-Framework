/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_windows.cpp
	Desc: the game's own windows by name. See sam_windows.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_windows.hpp"
#include "sam_event.hpp"
#include "sam_net.hpp"

#include <set>

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "items.hpp"
#include "net.hpp"
#include "player.hpp"
#include "interface/interface.hpp"
#include "ui/Frame.hpp"
#include "ui/GameUI.hpp"

namespace
{
	Frame* part(Frame* of, const char* name) { return of ? of->findFrame(name) : nullptr; }

	struct Window
	{
		const char* name;
		bool inInventory;
		Frame* (*frame)(int p);   // nullptr when the game says it is closed
	};

	// The order is the bit order of openHere(), which crosses the network: add at the end of the first
	// part (and count it in OPENABLE), never in the middle.
	const Window kWindows[] = {
		{ "inventory", true,  [](int p) { return players[p]->gui_mode == GUI_MODE_NONE ? nullptr : playerInventoryFrames[p].inventoryBgFrame; } },
		{ "character", true,  [](int p) { return players[p]->gui_mode == GUI_MODE_NONE ? nullptr : playerInventoryFrames[p].characterPreview; } },
		{ "backpack",  true,  [](int p) { return players[p]->gui_mode == GUI_MODE_NONE ? nullptr : playerInventoryFrames[p].invSlotsFrame; } },
		{ "spells",    true,  [](int p) { auto& ui = players[p]->inventoryUI; return ui.spellPanel.bOpen ? part(ui.spellFrame, "spell base") : nullptr; } },
		{ "chest",     true,  [](int p) { auto& ui = players[p]->inventoryUI; return ui.chestGUI.bOpen ? part(ui.chestFrame, "chest base") : nullptr; } },
		{ "shop",      true,  [](int p) { auto& ui = players[p]->shopGUI; return ui.bOpen ? part(ui.shopFrame, "shop base") : nullptr; } },
		{ "tinker",    true,  [](int p) { auto& ui = GenericGUI[p].tinkerGUI; return ui.bOpen ? part(ui.tinkerFrame, "tinker base") : nullptr; } },
		{ "alchemy",   true,  [](int p) { auto& ui = GenericGUI[p].alchemyGUI; return ui.bOpen ? part(ui.alchFrame, "alchemy base") : nullptr; } },
		{ "feather",   true,  [](int p) { auto& ui = GenericGUI[p].featherGUI; return ui.bOpen ? part(ui.featherFrame, "feather base") : nullptr; } },
		{ "scroll",    true,  [](int p) { auto& ui = GenericGUI[p].itemfxGUI; return ui.bOpen ? part(ui.itemEffectFrame, "itemfx base") : nullptr; } },
		{ "mail",      true,  [](int p) { auto& ui = GenericGUI[p].mailboxGUI; return ui.bOpen ? part(ui.mailFrame, "mail base") : nullptr; } },
		{ "assist",    true,  [](int p) { auto& ui = GenericGUI[p].assistShrineGUI; return ui.bOpen ? part(ui.assistShrineFrame, "assist base") : nullptr; } },
		{ "sheet",     false, [](int p) { return part(players[p]->characterSheet.sheetFrame, "character info"); } },
		{ "skills",    false, [](int p) { auto& ui = players[p]->skillSheet; return ui.bSkillSheetOpen ? part(ui.skillFrame, "skills frame") : nullptr; } },
		{ "book",      false, [](int p) { auto& ui = players[p]->bookGUI; return ui.bBookOpen ? part(ui.bookFrame, "book frame") : nullptr; } },
		{ "sign",      false, [](int p) { auto& ui = players[p]->signGUI; return ui.bSignOpen ? part(ui.signFrame, "sign frame") : nullptr; } },
		{ "map",       false, [](int p) { return players[p]->minimap.mapWindow; } },
		{ "log",       false, [](int p) { return players[p]->messageZone.logWindow; } },
		// always there
		{ "hotbar",    false, [](int p) { return players[p]->hotbar.hotbarFrame; } },
		{ "health",    false, [](int p) { return players[p]->hud.hpFrame; } },
		{ "mana",      false, [](int p) { return players[p]->hud.mpFrame; } },
		{ "xp",        false, [](int p) { return players[p]->hud.xpFrame; } },
		{ "minimap",   false, [](int p) { return players[p]->hud.minimapFrame; } },
		{ "screen",    false, [](int p) { return players[p]->hud.hudFrame; } },
	};
	constexpr int COUNT = sizeof(kWindows) / sizeof(kWindows[0]);
	constexpr int OPENABLE = 18;
	static_assert(OPENABLE <= 32 && OPENABLE < COUNT, "one bit each in a u32");

	std::uint32_t s_open[MAXPLAYERS] = {};   // what the last event said, a joiner's included

	bool here(int p) { return p >= 0 && p < MAXPLAYERS && players[p] && players[p]->isLocalPlayer(); }

	bool shown(Frame* f)
	{
		for ( Widget* w = f; w; w = w->getParent() )
		{
			if ( w->isDisabled() || w->isInvisible() || w->isToBeDeleted() ) { return false; }
		}
		return f != nullptr;
	}

	// Closed ones first: one press can close a window and open the next.
	void changed(int player, std::uint32_t now)
	{
		const std::uint32_t was = s_open[player];
		if ( was == now ) { return; }
		s_open[player] = now;   // before the scripts run: they may open or close more
		for ( const bool opened : { false, true } )
		{
			for ( int w = 0; w < OPENABLE; ++w )
			{
				if ( !( ( opened ? now & ~was : was & ~now ) & ( 1u << w ) ) ) { continue; }
				SamEvent ev(opened ? "ui.on_window_open" : "ui.on_window_close");
				ev.i("player", (long long)player).s("window", kWindows[w].name);
				ev.fire();
			}
		}
	}

	SAMNet::ClearHook s_clear([]() { for ( auto& o : s_open ) { o = 0; } });
}

int SAMWindows::find(const std::string& name)
{
	for ( int w = 0; w < COUNT; ++w ) { if ( name == kWindows[w].name ) { return w; } }
	return -1;
}

std::string SAMWindows::names()
{
	std::string out;
	for ( const Window& w : kWindows ) { out += ( out.empty() ? "" : ", " ) + std::string(w.name); }
	return out;
}

bool SAMWindows::inInventory(int window) { return window >= 0 && window < COUNT && kWindows[window].inInventory; }

Frame* SAMWindows::frame(int player, int window)
{
	if ( window < 0 || window >= COUNT || !here(player) || intro || loading ) { return nullptr; }
	Frame* f = kWindows[window].frame(player);
	return shown(f) ? f : nullptr;
}

std::uint32_t SAMWindows::openHere(int player)
{
	std::uint32_t open = 0;
	for ( int w = 0; w < OPENABLE; ++w ) { if ( frame(player, w) ) { open |= 1u << w; } }
	return open;
}

bool SAMWindows::isOpen(int player, int window)
{
	if ( player < 0 || player >= MAXPLAYERS || window < 0 ) { return false; }
	if ( here(player) ) { return frame(player, window) != nullptr; }
	return multiplayer == SERVER && window < OPENABLE && ( s_open[player] & ( 1u << window ) );
}

void SAMWindows::reported(int player, std::uint32_t open)
{
	if ( player > 0 && player < MAXPLAYERS && !here(player) ) { changed(player, open); }
}

void SAMWindows::forget(int player) { if ( player >= 0 && player < MAXPLAYERS ) { s_open[player] = 0; } }

bool SAMWindows::open(int player, const std::string& name, std::string& why)
{
	if ( !here(player) || !players[player]->entity || !stats[player] || stats[player]->HP <= 0 || intro || loading )
	{
		why = "that player is not in the game right now.";
		return false;
	}
	Player& p = *players[player];
	static const std::set<std::string> openable = { "", "inventory", "character", "backpack", "spells", "sheet", "skills", "map", "log" };
	if ( !openable.count(name) )
	{
		why = "\"" + name + "\" is not a window a script can open; those are inventory, spells, sheet, skills, map and log (nil closes everything).";
		return false;
	}
	// These lie over everything else, and the game leaves them there.
	const bool covered = name != "skills" && ( p.skillSheet.bSkillSheetOpen || p.bookGUI.bBookOpen || p.signGUI.bSignOpen );
	if ( !name.empty() && !covered && isOpen(player, find(name)) ) { return true; }   // the map and the log would close
	if ( covered )
	{
		p.skillSheet.closeSkillSheet();
		p.bookGUI.closeBookGUI();
		if ( p.signGUI.bSignOpen ) { p.signGUI.closeSignGUI(); }
	}
	if ( name.empty() ) { p.closeAllGUIs(CLOSEGUI_ENABLE_SHOOTMODE, CLOSEGUI_CLOSE_ALL); }
	else if ( name == "inventory" || name == "character" || name == "backpack" ) { p.openStatusScreen(GUI_MODE_INVENTORY, INVENTORY_MODE_ITEM); }
	else if ( name == "spells" ) { p.openStatusScreen(GUI_MODE_INVENTORY, INVENTORY_MODE_SPELL); }
	else if ( name == "sheet" ) { p.openStatusScreen(GUI_MODE_INVENTORY, INVENTORY_MODE_ITEM, Player::GUI_t::MODULE_CHARACTERSHEET); }
	else if ( name == "skills" ) { p.skillSheet.openSkillSheet(); }
	else if ( name == "map" ) { openMapWindow(player); }
	else { openLogWindow(player); }
	return true;
}

void SAMWindows::step()
{
	if ( multiplayer == CLIENT || !SamEvent::anyScripts() ) { return; }   // a joiner's report does it, on the host
	for ( int p = 0; p < MAXPLAYERS; ++p ) { if ( here(p) ) { changed(p, openHere(p)); } }
}
