/*-------------------------------------------------------------------------------
	S.A.M Framework - interactive mod panels. See sam_ui.hpp for the design.
-------------------------------------------------------------------------------*/

#include "sam_ui.hpp"
#include <set>
#include "sam_logger.hpp"

#include <algorithm>
#include <map>
#include <string>
#include <vector>

#	include "main.hpp"
#	include "game.hpp"       // intro
#	include "ui/Frame.hpp"
#	include "ui/Field.hpp"
#	include "ui/Button.hpp"
#	include "ui/Font.hpp"     // sizeText: measure before you place
#	include "ui/GameUI.hpp"   // createInventoryTooltipFrame: Barony's own item box
#	include "sam_test.hpp"    // an unattended run cannot see the screen, so it is told what is on it
#	include "player.hpp"    // players[]->shootmode: frees the cursor for a GUI
#	include "input.hpp"     // a right-click on a mod's button
#	include "sam_lua_runtime.hpp"
#	include "sam_event.hpp"   // SamEvent: a click reaches Lua and JS alike
#	include "sam_pick.hpp"
#	include "sam_windows.hpp" // the game's own windows, which a panel can belong to
#	include "sam_images.hpp"  // a picture button's pictures
#	include "sam_value.hpp"
#	include "sam_nametags.hpp" // fontLoads
#	include "sam_net.hpp"     // a client's clicks go to the host; the host's copy of its panels
#	include "items.hpp"       // Item: a temporary one built from a look, only to ask for its icon
#	include "stat.hpp"
#	include "entity.hpp"
#	include "monster.hpp"     // actMonster: whose pockets an item uid may be in
#	include "interface/interface.hpp"   // getItemSpritePath: Barony's own icon for an item
#	include "sam_items.hpp"   // a mod item's type is valid only while it is registered
#	include "sam_mp_inventory.hpp"   // listFor: a player's backpack as this machine holds it
#	define SAM_UI_HAVE_ENGINE 1

namespace
{
	const char* MOD = "UI";

	// The retained description of every panel, which IS the truth. The Frames are a rendering
	// of it and the engine may delete them at any floor change (Frame::guiDestroy), exactly as
	// it does to the script HUD. Rebuilding from this is what makes a panel survive a ladder.
	struct ListRow
	{
		std::string id;
		std::string text;
		unsigned int color = 0;
	};

	struct UiWidget
	{
		enum Kind { LABEL, BUTTON, IMAGE, LIST, INPUT, ITEM } kind = LABEL;
		std::string id;
		int x = 0, y = 0, w = 0, h = 0;
		std::string text;      // LABEL / BUTTON / INPUT (current text)
		std::string path;      // IMAGE (already resolved)
		unsigned int color = 0;
		std::string font;            // empty = inherit the panel's
		int rowHeight = 0;           // LIST; 0 = derive from the font
		std::vector<ListRow> rows;   // LIST
		SAMUi::ItemLook look;        // ITEM
		unsigned int outline = 0;    // ITEM; 0 = none
		std::string corner;          // ITEM (already resolved); empty = none
		// BUTTON, sam_ui_button_style. `path` is its picture; the others are for under the mouse and pressed.
		std::string hover, pressed, tip;
		unsigned int back = 0;       // 0 = the game's own
		bool off = false;            // greyed out, and a click does nothing
	};

	struct Panel
	{
		std::string ns, id, title;
		int x = 0, y = 0, w = 0, h = 0;
		bool modal = false;
		// sam_ui_attach: the game window it belongs to (sam_windows.hpp), the corner they share
		// (0 left/top, 1 middle, 2 right/bottom) and how far from it. -1 = a panel of its own.
		int window = -1, cornerX = 0, cornerY = 0, offX = 0, offY = 0;
		// Appearance is the mod's, not ours. These are the defaults, nothing more.
		unsigned int bg = 0, border = 0;
		int borderWidth = -1;
		std::string font;
		// Insertion-ordered so a script's draw order is the order it sees on screen. A map
		// would silently re-sort a list the modder built in a deliberate order.
		std::vector<UiWidget> widgets;
	};

	// Keyed "ns\0id" so two mods may both own a panel called "main".
	std::map<std::string, Panel> s_panels;

	// Whether WE are the reason the cursor is free.
	//
	// A modal panel is unclickable without this. In first-person play the mouse is captured
	// for looking (players[n]->shootmode == true) and clicks never reach the widget tree; the
	// engine sets shootmode = false whenever it opens a GUI of its own (inventory, chest,
	// shop). A modal panel has to do the same.
	//
	// Tracked as "did we clear it" rather than blindly restoring, so closing a panel while the
	// player also has their inventory open cannot yank the cursor back and lock them out of it.
	bool s_heldCursor = false;

	std::string keyOf(const std::string& ns, const std::string& id)
	{
		return ns + std::string(1, '\0') + id;
	}

#ifdef SAM_UI_HAVE_ENGINE
	const char* const kRoot = "sam_ui";
	const char* const kInventoryRoot = "sam_ui_inventory";

	// The engine default (pixel_maz.ttf#32#2) is a 32px face built for menus, and a list of it
	// fits about four rows before it clips. Panels start on the 16px multiline face instead;
	// sam_ui_font overrides it per panel or per widget.
	const char* const kDefaultFont = "fonts/pixel_maz_multiline.ttf#16#2";

	int fontLineHeight(const std::string& f)
	{
		int w = 0, h = 0;
		if ( Font* fo = Font::get(f.empty() ? kDefaultFont : f.c_str()) )
		{
			fo->sizeText("Ag", &w, &h);
		}
		return h > 0 ? h : 16;
	}

	// Button::setCallback takes a bare function pointer with no user data, so the only thing
	// the handler gets is the Button itself. We therefore encode the route in the widget's
	// NAME and look it up here. Frame names cannot contain a NUL, so this uses a separator
	// that cannot occur in a namespace or an id.
	const char kSep = '~';

	std::string widgetName(const std::string& ns, const std::string& panel, const std::string& id)
	{
		return std::string("w") + kSep + ns + kSep + panel + kSep + id;
	}

	bool parseWidgetName(const std::string& name, std::string& ns, std::string& panel, std::string& id)
	{
		if ( name.size() < 2 || name[0] != 'w' || name[1] != kSep ) { return false; }
		const size_t a = name.find(kSep, 2);
		if ( a == std::string::npos ) { return false; }
		const size_t b = name.find(kSep, a + 1);
		if ( b == std::string::npos ) { return false; }
		ns    = name.substr(2, a - 2);
		panel = name.substr(a + 1, b - a - 1);
		id    = name.substr(b + 1);
		return true;
	}

	// One of `of`'s own children: findFrame would walk the whole interface, and this is asked many times a frame.
	Frame* childOf(Frame* of, const char* name)
	{
		for ( Frame* f : of->getFrames() ) { if ( !f->isToBeDeleted() && !strcmp(f->getName(), name) ) { return f; } }
		return nullptr;
	}

	Frame* root(bool createIfMissing)
	{
		if ( !gui ) { return nullptr; }
		if ( Frame* f = childOf(gui, kRoot) ) { return f; }
		if ( !createIfMissing ) { return nullptr; }
		Frame* f = gui->addFrame(kRoot);
		if ( !f ) { return nullptr; }
		f->setSize(SDL_Rect{ 0, 0, Frame::virtualScreenX, Frame::virtualScreenY });
		f->setActualSize(SDL_Rect{ 0, 0, Frame::virtualScreenX, Frame::virtualScreenY });
		f->setColor(0);
		f->setBorder(0);
		// The container itself stays hollow so it never eats a click meant for the game. The
		// individual PANELS turn that off; a click only counts inside a panel's own rectangle.
		f->setHollow(true);
		return f;
	}

	std::string panelFrameName(const std::string& ns, const std::string& id)
	{
		return std::string("p") + kSep + ns + kSep + id;
	}

	int localClicker();

	// What is attached to a window inside the inventory lives in the inventory's own frame, under the
	// item box, the menu of an item and the item being dragged.
	Frame* inventoryRoot(bool createIfMissing)
	{
		const int me = localClicker();
		Frame* inv = me >= 0 && me < MAXPLAYERS && players[me] ? players[me]->inventoryUI.frame : nullptr;
		if ( !inv ) { return nullptr; }
		Frame* f = childOf(inv, kInventoryRoot);
		if ( !f )
		{
			if ( !createIfMissing || !( f = inv->addFrame(kInventoryRoot) ) ) { return nullptr; }
			f->setColor(0);
			f->setBorder(0);
			f->setHollow(true);
			std::vector<Frame*>& all = inv->getFrames();   // drawn in this order
			const auto under = std::find(all.begin(), all.end(), childOf(inv, "inventory old item cursor"));
			if ( under != all.end() ) { std::rotate(under, all.end() - 1, all.end()); }
		}
		f->setSize(SDL_Rect{ 0, 0, inv->getSize().w, inv->getSize().h });
		f->setActualSize(SDL_Rect{ 0, 0, inv->getSize().w, inv->getSize().h });
		return f;
	}

	Frame* hostOf(const Panel& p, bool createIfMissing)
	{
		return SAMWindows::inInventory(p.window) ? inventoryRoot(createIfMissing) : root(createIfMissing);
	}

	// The panel's frame, or nullptr while the engine has none for it.
	Frame* frameOf(const Panel& p)
	{
		Frame* host = hostOf(p, false);
		return host ? host->findFrame(panelFrameName(p.ns, p.id).c_str()) : nullptr;
	}

	// Attaching moves a panel from one host to the other, so both are looked through.
	void removeFrames(const Panel& p)
	{
		for ( Frame* host : { root(false), inventoryRoot(false) } )
		{
			if ( Frame* f = host ? host->findFrame(panelFrameName(p.ns, p.id).c_str()) : nullptr ) { f->removeSelf(); }
		}
	}

	// An attached panel shows while its window does, and goes where it goes.
	void placeAttached(const Panel& p, Frame* f)
	{
		Frame* win = gamePaused ? nullptr : SAMWindows::frame(localClicker(), p.window);
		Frame* host = win ? hostOf(p, false) : nullptr;
		f->setDisabled(!host);
		if ( !host )
		{
			// a text box that kept the keyboard while hidden would take every key the player presses
			for ( const UiWidget& w : p.widgets )
			{
				Field* box = w.kind == UiWidget::INPUT ? f->findField(widgetName(p.ns, p.id, w.id).c_str()) : nullptr;
				if ( box && box->isActivated() ) { box->deactivate(); }
			}
			return;
		}
		const SDL_Rect w = win->getAbsoluteSize(), h = host->getAbsoluteSize();
		f->setSize(SDL_Rect{ w.x - h.x + (w.w - p.w) * p.cornerX / 2 + p.offX,
			w.y - h.y + (w.h - p.h) * p.cornerY / 2 + p.offY, p.w, p.h });
	}

	// A panel a click can reach: a modal one, or an attached one whose window is open.
	bool clickable(const Panel& p, Frame* f)
	{
		return f && ( p.window >= 0 ? !f->isDisabled() : p.modal );
	}

	// Rows encode their route the same way widgets do, with the row id after a second marker.
	// entry_t::click is also a bare function pointer, so the name is again the only channel.
	const char kRowSep = '|';

	// True only while we are inside the engine's own widget processing, dispatching a click
	// into a mod script. A handler is free to rebuild the very list it was called from -- the
	// module documents that as the way to drive a search box -- but the engine is still
	// holding a pointer to the clicked entry at that moment, so anything we free here is
	// freed under its feet. See the LIST branch of paintWidget.
	bool s_inDispatch = false;

	struct DispatchGuard
	{
		// Saved/restored rather than blindly cleared, so a nested dispatch cannot disarm the
		// outer guard on its way out.
		bool prev;
		DispatchGuard()  : prev(s_inDispatch) { s_inDispatch = true; }
		~DispatchGuard() { s_inDispatch = prev; }
	};

	// Panels whose widgets changed while we were inside a script dispatch, and which must
	// therefore be repainted on the next frame instead of right now.
	std::set<std::string> s_dirty;

	// Call before any repaint. While a script handler is running, the engine is part-way
	// through its own widget processing and still holds pointers into the very list or
	// button that was clicked -- rebuilding underneath it is what caused a use-after-free.
	// Deferring also avoids the subtler bug: entries are appended AFTER any we retire, so a
	// list rebuilt mid-dispatch would draw its stale rows first.
	bool deferRepaint(const std::string& ns, const std::string& id)
	{
		if ( !s_inDispatch ) { return false; }
		s_dirty.insert(keyOf(ns, id));
		return true;
	}

	// ---- multiplayer: the host's copy of each remote player's panels ----------------------------
	//
	// Client -> host op on the ordered S.A.M channel (SAMNet, UiFirst block):
	//   UiFirst+0  this player's panels  [u16 panels] then per panel: [str8 ns][str8 panel id]
	//              [u16 text boxes] then per text box: [str8 widget id][str16 text so far]
	//              last: [u32 which of the game's own windows are open] (SAMWindows::openHere)
	// The WHOLE picture each time it changes, never a delta: a report from before a reconnect, or a
	// panel closed by a new game, can then never leave the host believing something is open.
	constexpr std::uint8_t OP_PANELS = SAMNet::Op::UiFirst + 0;
	// Typing is reported at most this often (ten times a second); the panel list itself at once.
	constexpr Uint32 REPORT_TYPING_TICKS = 5;

	struct RemotePanels
	{
		std::map<std::string, std::map<std::string, std::string>> open;   // keyOf(ns, id) -> text box -> text
	};
	RemotePanels s_remote[MAXPLAYERS];   // host: what each client last reported

	// Client: the report the host last got, and just its panel list. Both start as "no panels", so
	// a client that never opens anything never sends a byte.
	std::string emptyReport() { return std::string(6, '\0'); }
	std::string s_lastReport = emptyReport();
	std::string s_lastReportSet = emptyReport();
	Uint32 s_lastReportTick = 0;

	void buildReport(std::string& setKey, std::string& body)
	{
		SAMNet::Writer names, all;
		const std::size_t n = std::min<std::size_t>(s_panels.size(), 0xFFFF);
		names.u16((std::uint16_t)n);
		all.u16((std::uint16_t)n);
		std::size_t i = 0;
		for ( const auto& kv : s_panels )
		{
			if ( i++ >= n ) { break; }
			const Panel& p = kv.second;
			names.str8(p.ns); names.str8(p.id);
			all.str8(p.ns); all.str8(p.id);
			std::vector<const UiWidget*> boxes;
			for ( const UiWidget& w : p.widgets ) { if ( w.kind == UiWidget::INPUT ) { boxes.push_back(&w); } }
			const std::size_t m = std::min<std::size_t>(boxes.size(), 0xFFFF);
			all.u16((std::uint16_t)m);
			for ( std::size_t j = 0; j < m; ++j )
			{
				all.str8(boxes[j]->id);
				// The same read sam_ui_input_text makes here, so the host answers what this would.
				all.str16(SAMUi::inputText(p.ns, p.id, boxes[j]->id));
			}
		}
		const std::uint32_t windows = SAMWindows::openHere(clientnum);
		names.u32(windows);
		all.u32(windows);
		setKey = std::move(names.buf);
		body = std::move(all.buf);
	}

	// Client: tell the host what is open here, when that changed. A panel opening or closing goes at
	// once, typing at most every REPORT_TYPING_TICKS, and `force` sends whatever changed right now --
	// used just before a click is sent, so the host's copy is current when the click's handler runs.
	void reportPanels(bool force)
	{
		if ( multiplayer != CLIENT ) { return; }
		std::string setKey, body;
		buildReport(setKey, body);
		if ( body == s_lastReport ) { return; }
		const bool setChanged = ( setKey != s_lastReportSet );
		if ( !force && !setChanged && (Uint32)(ticks - s_lastReportTick) < REPORT_TYPING_TICKS ) { return; }
		if ( !SAMNet::sendToHost(OP_PANELS, body) ) { return; }
		s_lastReport = std::move(body);
		s_lastReportSet = std::move(setKey);
		s_lastReportTick = ticks;
	}

	// Host: a client's report. A torn one changes nothing.
	void onPanelsOp(int from, const std::string& body)
	{
		if ( from <= 0 || from >= MAXPLAYERS ) { return; }
		SAMNet::Reader r(body);
		RemotePanels fresh;
		const int n = r.u16();
		for ( int i = 0; i < n && r.ok; ++i )
		{
			const std::string ns = r.str8();
			const std::string id = r.str8();
			std::map<std::string, std::string>& boxes = fresh.open[keyOf(ns, id)];
			const int m = r.u16();
			for ( int j = 0; j < m && r.ok; ++j )
			{
				const std::string w = r.str8();
				boxes[w] = r.str16();
			}
		}
		const std::uint32_t windows = r.u32();
		if ( !r.ok ) { return; }
		s_remote[from] = std::move(fresh);
		SAMWindows::reported(from, windows);
	}

	// Every machine, every game tick (only while scripts are loaded, in multiplayer).
	void uiTick()
	{
		if ( multiplayer == CLIENT ) { reportPanels(false); return; }
		// Host: a player who left takes their panels with them.
		for ( int p = 1; p < MAXPLAYERS; ++p )
		{
			if ( client_disconnected[p] ) { s_remote[p].open.clear(); SAMWindows::forget(p); }
		}
	}

	// Host: a client that just said hello starts from nothing; it reports what it has.
	void uiHello(int p)
	{
		if ( p > 0 && p < MAXPLAYERS ) { s_remote[p].open.clear(); SAMWindows::forget(p); }
	}

	// A game ended: forget every copy, and what this client last reported.
	void uiClear()
	{
		for ( int p = 0; p < MAXPLAYERS; ++p ) { s_remote[p].open.clear(); }
		s_lastReport = emptyReport();
		s_lastReportSet = emptyReport();
		s_lastReportTick = 0;
	}

	// Registered at static initialisation, like every SAMNet op, hook and client event.
	struct UiNet
	{
		UiNet() { SAMNet::onHostOp(OP_PANELS, &onPanelsOp); }
	};
	UiNet s_uiNet;
	SAMNet::TickHook s_uiTick(&uiTick);
	SAMNet::HelloHook s_uiHello(&uiHello);
	SAMNet::ClearHook s_uiClear(&uiClear);
	SAMNet::ForgetHook s_uiForget([]() { s_lastReport.clear(); s_lastReportSet.clear(); });   // uiHello emptied the host's copy: report again
	SAMNet::AllowEvent s_allowClick("ui.on_click");
	SAMNet::AllowEvent s_allowRightClick("ui.on_right_click");
	SAMNet::AllowEvent s_allowSelect("ui.on_select");
	SAMNet::AllowEvent s_allowSubmit("ui.on_submit");
	SAMNet::AllowEvent s_allowCancel("ui.on_cancel");

	// The player on THIS machine who has the mouse and keyboard. In multiplayer each machine has
	// exactly one local player, clientnum -- but the engine's getPlayerIDAllowedKeyboard() answers 0
	// there (player.hpp), which on a client is somebody else's slot. A modal panel carried to a
	// client therefore never freed that client's cursor, and its text boxes never took the keyboard.
	int keyboardPlayer()
	{
		if ( multiplayer != SINGLE ) { return clientnum; }
		return inputs.getPlayerIDAllowedKeyboard();
	}

	// Who clicked. A panel has no owner, so it is the player who has the mouse and keyboard.
	int localClicker()
	{
		const int kb = keyboardPlayer();
		if ( kb >= 0 && kb < MAXPLAYERS ) { return kb; }
		return clientnum;
	}

	// A temporary on the stack that looks like this, never a game item.
	Item itemFromLook(const SAMUi::ItemLook& l)
	{
		Item item = Item();
		item.type = (ItemType)l.type;
		item.status = (Status)std::max(0, std::min(l.status, (int)EXCELLENT));
		item.beatitude = (Sint16)l.beatitude;
		item.count = (Sint16)l.count;
		item.appearance = (Uint32)l.appearance;
		item.identified = l.identified;
		return item;
	}

	// Barony's own icon for an item that looks like this, or "" for an empty slot or a type that is
	// not an item here.
	std::string itemIconPath(const SAMUi::ItemLook& l)
	{
		if ( l.type < 0 || (l.type >= NUMITEMS && !SAMItems::getItem(l.type)) ) { return ""; }
		Item item = itemFromLook(l);
		return getItemSpritePath(localClicker(), item);
	}

	// Fire ui.on_click / on_select / on_submit for a click on THIS machine.
	//
	// On a client the mod's handlers belong to the HOST, where its events, timers and state live;
	// fired here they would run on a machine where a host-only call is refused. So the click goes to
	// the host, which fires it with player = this client -- after the panel report, so the host's copy
	// of what is open and typed is already current when a handler reads it. Everywhere else it fires
	// here, carrying the clicking player like every other player event.
	// `shift` (1 / 0) goes only into the two click events; the others pass -1 and carry the fields
	// they always did.
	void fireUi(const char* name, const std::string& ns, const std::string& panel,
		const std::string& widget, const std::string& value, int shift = -1)
	{
		if ( multiplayer == CLIENT )
		{
			reportPanels(true);
			SAMNet::EventFields f;
			f.addStr("mod", ns);
			f.addStr("panel", panel);
			f.addStr("widget", widget);
			f.addStr("value", value);
			if ( shift >= 0 ) { f.addInt("shift", shift); }
			if ( SAMNet::sendEventToHost(name, f) ) { return; }
		}
		DispatchGuard g;
		SamEvent ev(name);
		ev.i("player", (long long)localClicker());
		ev.s("mod", ns).s("panel", panel).s("widget", widget).s("value", value);
		if ( shift >= 0 ) { ev.i("shift", shift); }
		ev.fire();
	}

	int shiftHeld()
	{
		return ( keystatus[SDLK_LSHIFT] || keystatus[SDLK_RSHIFT] ) ? 1 : 0;
	}

	bool onPad(int me)
	{
		return inputs.hasController(me) && Input::inputs[me].input("MenuConfirm").isBindingUsingGamepad();
	}

	// THE ONE C CALLBACK every S.A.M button shares. It recovers the route from the button's
	// name and hands it to the script runtimes, which dispatch ui.on_click to Lua and JS alike.
	bool s_droppedOn = false;   // this press put an item down, so its release is not a click

	void onSamButton(Button& b)
	{
		std::string ns, panel, id;
		if ( s_droppedOn || inputs.getUIInteraction(localClicker())->selectedItem ) { return; }
		if ( !parseWidgetName(b.getName() ? b.getName() : "", ns, panel, id) ) { return; }
		if ( onPad(localClicker()) ) { Input::inputs[localClicker()].consumeBindingsSharedWithBinding("MenuConfirm"); }
		fireUi("ui.on_click", ns, panel, id, "", shiftHeld());
	}

	// Barony's Button answers only the left mouse button, so a right-click on a mod's button (or a
	// controller's alternate action on the one it has focused) is caught here, once a frame. It is
	// its own event, ui.on_right_click: a mod that never asked for it sees nothing new. Only over a
	// S.A.M button: anywhere else the input is left alone and reaches the game as it always did.
	void rightClickSamButtons()
	{
		Input& in = Input::inputs[localClicker()];
		for ( const auto& kv : s_panels )
		{
			const Panel& p = kv.second;
			Frame* f = frameOf(p);
			if ( !clickable(p, f) ) { continue; }
			for ( const UiWidget& w : p.widgets )
			{
				if ( ( w.kind != UiWidget::BUTTON && w.kind != UiWidget::ITEM ) || w.off ) { continue; }
				Button* b = f->findButton(widgetName(p.ns, p.id, w.id).c_str());
				if ( !b ) { continue; }
				const bool mouse = b->isHighlighted() && in.consumeBinaryToggle("MenuRightClick");
				const bool pad = !mouse && p.window < 0 && b->isSelected() && in.consumeBinaryToggle("MenuAlt1");
				if ( mouse || pad )
				{
					fireUi("ui.on_right_click", p.ns, p.id, w.id, "", shiftHeld());
					return;
				}
			}
		}
	}

	// Tells every modal panel's mod that the player wants out. False with no such panel.
	bool cancelModal()
	{
		// A handler may close panels (its own, or others), so walk the keys of a copy and look each
		// panel up again before it hears about the press.
		std::vector<std::pair<std::string, std::string>> modal;
		for ( const auto& kv : s_panels )
		{
			if ( kv.second.modal ) { modal.emplace_back(kv.second.ns, kv.second.id); }
		}
		bool fired = false;
		for ( const auto& nsId : modal )
		{
			if ( !s_panels.count(keyOf(nsId.first, nsId.second)) ) { continue; }
			fireUi("ui.on_cancel", nsId.first, nsId.second, "", "");
			fired = true;
		}
		return fired;
	}

	// ---- a modal panel and a controller ----
	// As in the game's own windows: one thing has the focus, the D-pad or the left stick moves it, A presses it
	// and B is Escape. The focus is kept by name, because a panel is rebuilt when its script changes it.
	std::string s_padAt;
	int s_padRow = 0;

	bool padFocus(const Panel& p, const UiWidget& w)
	{
		return !s_padAt.empty() && !inputs.getVirtualMouse(localClicker())->draw_cursor && widgetName(p.ns, p.id, w.id) == s_padAt;
	}

	void usePad()
	{
		const int me = localClicker();
		if ( !s_heldCursor || !onPad(me) ) { s_padAt.clear(); return; }
		if ( gamePaused || players[me]->gui_mode != GUI_MODE_NONE ) { return; }
		Input& in = Input::inputs[me];
		if ( in.consumeBinaryToggle("MenuCancel") )
		{
			in.consumeBindingsSharedWithBinding("MenuCancel");
			cancelModal();
			return;
		}

		struct Spot { std::string name; SDL_Rect at; Button* button; Frame* list; };
		std::vector<Spot> spots;
		std::size_t now = 0;
		bool kept = false;
		for ( const auto& kv : s_panels )
		{
			const Panel& p = kv.second;
			Frame* f = p.modal ? frameOf(p) : nullptr;
			if ( !f ) { continue; }
			for ( const UiWidget& w : p.widgets )
			{
				const std::string name = widgetName(p.ns, p.id, w.id);
				const bool list = w.kind == UiWidget::LIST && !w.rows.empty();
				Button* b = ( w.kind == UiWidget::BUTTON || w.kind == UiWidget::ITEM ) && !w.off ? f->findButton(name.c_str()) : nullptr;
				Frame* l = list ? f->findFrame(name.c_str()) : nullptr;
				if ( !b && !l ) { continue; }
				if ( name == s_padAt ) { now = spots.size(); kept = true; }
				spots.push_back({ name, b ? b->getAbsoluteSize() : l->getAbsoluteSize(), b, l });
			}
		}
		if ( spots.empty() ) { s_padAt.clear(); return; }

		auto pressed = [&in](const char* menu, const char* stick) { const bool a = in.consumeBinaryToggle(menu); return in.consumeBinaryToggle(stick) || a; };
		const int dx = (int)pressed("MenuRight", "AltMenuRight") - (int)pressed("MenuLeft", "AltMenuLeft");
		const int dy = (int)pressed("MenuDown", "AltMenuDown") - (int)pressed("MenuUp", "AltMenuUp");
		if ( !kept ) { s_padRow = 0; }
		if ( kept && ( dx || dy ) )
		{
			const Spot& from = spots[now];
			const int row = from.list ? s_padRow + dy : -1;
			if ( !dx && from.list && row >= 0 && row < (int)from.list->getEntries().size() ) { s_padRow = row; }
			else
			{
				// The nearest one that way: how far off, and three times over how far to the side.
				int best = 0;
				std::size_t to = now;
				const SDL_Rect a = from.at;
				for ( std::size_t i = 0; i < spots.size(); ++i )
				{
					const SDL_Rect b = spots[i].at;
					const int cx = ( b.x * 2 + b.w ) - ( a.x * 2 + a.w ), cy = ( b.y * 2 + b.h ) - ( a.y * 2 + a.h );
					if ( i == now || ( dx ? cx * dx : cy * dy ) <= 0 ) { continue; }
					const int gapX = std::max(0, std::max(b.x - a.x - a.w, a.x - b.x - b.w)), gapY = std::max(0, std::max(b.y - a.y - a.h, a.y - b.y - b.h));
					const int far = ( dx ? gapX + 3 * gapY : gapY + 3 * gapX ) * 1000 + std::abs(dx ? cy : cx);
					if ( to == now || far < best ) { best = far; to = i; }
				}
				if ( to != now ) { s_padRow = dy < 0 && spots[to].list ? (int)spots[to].list->getEntries().size() - 1 : 0; }
				now = to;
			}
			playSound(495, 64);   // the game's own sound for it
		}
		if ( !kept || dx || dy ) { inputs.getVirtualMouse(me)->draw_cursor = false; }
		const Spot& at = spots[now];
		s_padAt = at.name;
		Widget* focus = at.button ? static_cast<Widget*>(at.button) : at.list;
		if ( !focus->isSelected() ) { focus->select(); }
		for ( const Spot& s : spots )
		{
			if ( s.list ) { s.list->setSelectedEntryColor(&s == &at ? makeColor(96, 80, 48, 255) : 0); }
		}
		if ( at.list )
		{
			s_padRow = std::max(0, std::min(s_padRow, (int)at.list->getEntries().size() - 1));
			at.list->setSelection(s_padRow);
			if ( in.consumeBinaryToggle("MenuConfirm") )   // a button's is the engine's
			{
				in.consumeBindingsSharedWithBinding("MenuConfirm");
				at.list->activateSelection();
			}
		}
	}

	// Barony's own item box beside the item button under the mouse. The numbers are the viewing player's,
	// as for an item in their own backpack. It has frames of its own in our root, as the compendium
	// has, so that it lies over the panel.
	bool s_tipShown = false;

	void showItemTip(Frame* r, bool mayShow)
	{
		if ( !r || (!mayShow && !s_tipShown) ) { return; }
		const int player = localClicker();
		const char* const kTip = "player tooltip container 0";   // the name updateFrameTooltip looks for
		Frame* box = r->findFrame(kTip);
		static std::string s_said;
		// The inventory clears its own box's state every frame while it is closed, so ours is kept apart:
		// which item it shows, and whether the player opened the longer text.
		static Player::Inventory_t::ItemTooltipDisplay_t s_display;
		if ( !mayShow ) { s_display.expanded = false; }
		auto say = [](const std::string& s) { if ( SAMTest::active() && s != s_said ) { s_said = s; SAM_INFO(MOD, s); } };

		const UiWidget* slot = nullptr;
		SDL_Rect at{ 0, 0, 0, 0 };
		if ( mayShow && !gamePaused )
		{
			for ( const auto& kv : s_panels )
			{
				const Panel& p = kv.second;
				Frame* f = frameOf(p);
				if ( !clickable(p, f) || ( p.window < 0 && players[player]->gui_mode != GUI_MODE_NONE ) ) { continue; }
				for ( const UiWidget& w : p.widgets )
				{
					if ( w.kind != UiWidget::ITEM || itemIconPath(w.look).empty() ) { continue; }
					Button* b = f->findButton(widgetName(p.ns, p.id, w.id).c_str());
					if ( b && ( b->isHighlighted() || padFocus(p, w) ) ) { at = b->getAbsoluteSize(); slot = &w; }
				}
			}
		}
		if ( !slot )
		{
			if ( box ) { box->setDisabled(true); }
			if ( s_tipShown ) { say("ITEMTIP hidden"); }
			s_tipShown = false;
			return;
		}

		if ( !box )
		{
			Frame *title = nullptr, *tip = nullptr, *interact = nullptr, *prompt = nullptr;
			createInventoryTooltipFrame(0, r, box, title, tip, interact, prompt);
			if ( !box ) { return; }
			s_display.reset();   // new frames are empty: fill them
			s_display.expanded = false;
		}
		Frame* tip = box->findFrame("player tooltip 0");
		if ( !tip ) { return; }
		box->setDisabled(false);
		box->bringToTop();
		s_tipShown = true;

		Item item = itemFromLook(slot->look);
		const int x = at.x - players[player]->camera_virtualx1();
		const int y = at.y - players[player]->camera_virtualy1();
		auto& hud = players[player]->hud;
		auto& display = players[player]->inventoryUI.itemTooltipDisplay;
		s_display.expandCurrent = s_display.expanded ? 1.0 : 0.0;   // open at once: only the inventory's box unfolds slowly
		std::swap(display, s_display);
		hud.updateFrameTooltip(&item, x + slot->w + 8, y, Player::PANEL_JUSTIFY_LEFT, r);
		if ( tip->getSize().x + tip->getSize().w > players[player]->camera_virtualWidth() )
		{
			hud.updateFrameTooltip(&item, x - 8, y, Player::PANEL_JUSTIFY_RIGHT, r);   // no room: the other side
		}
		std::swap(display, s_display);
		if ( SAMTest::active() )
		{
			auto text = [](Frame* f, const char* n) { Field* t = f ? f->findField(n) : nullptr; return std::string(t && !t->isDisabled() && t->getText() ? t->getText() : ""); };
			auto rect = [](const SDL_Rect& q) { return std::to_string(q.x) + "," + std::to_string(q.y) + "," + std::to_string(q.w) + "," + std::to_string(q.h); };
			say("ITEMTIP " + slot->id + " \"" + text(tip, "inventory mouse tooltip header") + "\" \""
				+ text(tip->findFrame("inventory mouse tooltip value frame"), "inventory mouse tooltip identified value")
				+ "\" tip " + rect(tip->getSize()) + " slot " + rect(SDL_Rect{ x, y, slot->w, slot->h })
				+ " screen " + std::to_string(players[player]->camera_virtualWidth()) + "," + std::to_string(players[player]->camera_virtualHeight()));
		}
	}

	// The game's own small box with words in it (what its sort button shows), over everything of ours.
	// `text` "" hides it. (x, y) is the middle of its bottom edge, kept on the screen.
	void noteBox(const char* name, const std::string& text, int x, int y)
	{
		Frame* r = root(!text.empty());
		Frame* box = r ? r->findFrame(name) : nullptr;
		if ( text.empty() ) { if ( box ) { box->setDisabled(true); } return; }
		if ( !r ) { return; }
		const auto& parts = Player::GUI_t::tooltipEffectBackgroundImages;
		if ( !box )
		{
			box = r->addFrame(name);
			if ( !box ) { return; }
			box->setHollow(true);
			const char* const files[] = { "TL", "TR", "T", "L", "R", "", "BL", "BR", "B" };   // the order of `parts`
			for ( std::size_t i = 0; i < parts.size(); ++i )
			{
				const std::string path = *files[i] ? std::string("*#images/ui/CharSheet/HUD_CharSheet_Tooltip_") + files[i] + "_00.png" : "images/system/white.png";
				box->addImage(SDL_Rect{ 0, 0, 6, 6 }, *files[i] ? 0xFFFFFFFF : makeColor(22, 24, 29, 255), path.c_str(), parts[i].c_str());
			}
			Player::GUI_t::imageSetWidthHeight9x9(box, parts);
			Field* t = box->addField("text", 512);
			t->setFont(kDefaultFont);
			t->setColor(makeColor(188, 154, 114, 255));
			t->setHJustify(Field::justify_t::CENTER);
			t->setVJustify(Field::justify_t::TOP);
		}
		box->setDisabled(false);
		box->bringToTop();
		Field* t = box->findField("text");
		if ( strcmp(t->getText(), text.c_str()) )
		{
			t->setText(text.c_str());
			t->setSize(SDL_Rect{ 16, 8, 320, 400 });
			t->reflowTextToFit(0);
		}
		int w = 0, h = 0;
		if ( Font* f = Font::get(kDefaultFont) )
		{
			f->sizeText(t->getLongestLine().c_str(), &w, &h);
			h = t->getNumTextLines() * f->height(true);
		}
		t->setSize(SDL_Rect{ 16, 8, w, h + 4 });
		SDL_Rect at{ x - (w + 32) / 2, y - (h + 20), w + 32, h + 20 };
		at.x = std::max(0, std::min(at.x, Frame::virtualScreenX - at.w));
		at.y = std::max(0, std::min(at.y, Frame::virtualScreenY - at.h));
		box->setSize(at);
		Player::GUI_t::imageResizeToContainer9x9(box, SDL_Rect{ 0, 0, at.w, at.h }, parts);
	}

	const char* const kTipBox = "sam_ui_tip";
	const char* const kNoteBox = "sam_ui_note";
	bool s_buttonTip = false;

	// The last widget `want` accepts whose button the mouse is over, on panels a click can reach.
	const UiWidget* underMouse(bool (*want)(const UiWidget&), const Panel** on, SDL_Rect& at)
	{
		const UiWidget* found = nullptr;
		const int me = localClicker();
		const bool mouse = inputs.getVirtualMouse(me)->draw_cursor;
		if ( gamePaused || ( !mouse && s_padAt.empty() ) ) { return nullptr; }
		const int mx = inputs.getMouse(me, Inputs::X) * Frame::virtualScreenX / std::max(1, xres);
		const int my = inputs.getMouse(me, Inputs::Y) * Frame::virtualScreenY / std::max(1, yres);
		for ( const auto& kv : s_panels )
		{
			const Panel& p = kv.second;
			for ( const UiWidget& w : p.widgets )
			{
				if ( !want(w) ) { continue; }
				Frame* f = frameOf(p);
				Button* b = clickable(p, f) ? f->findButton(widgetName(p.ns, p.id, w.id).c_str()) : nullptr;
				if ( !b ) { continue; }
				const SDL_Rect r = b->getAbsoluteSize();
				if ( mouse ? mx < r.x || my < r.y || mx >= r.x + r.w || my >= r.y + r.h : !padFocus(p, w) ) { continue; }
				found = &w;
				at = r;
				if ( on ) { *on = &p; }
			}
		}
		return found;
	}

	// The words a mod gave the button under the mouse. A greyed-out button still has them: it can say why.
	void showButtonTip()
	{
		std::string text;
		SDL_Rect at{ 0, 0, 0, 0 };
		if ( const UiWidget* w = underMouse([](const UiWidget& w) { return !w.tip.empty(); }, nullptr, at) ) { text = w->tip; }
		if ( text.empty() && !s_buttonTip ) { return; }
		s_buttonTip = !text.empty();
		noteBox(kTipBox, text, at.x + at.w / 2, at.y - 4);
	}

	// A row in a mod list was clicked.
	void onSamEntry(Frame::entry_t& e)
	{
		const std::string full = e.name;
		const size_t bar = full.find(kRowSep);
		if ( bar == std::string::npos ) { return; }
		std::string ns, panel, id;
		if ( !parseWidgetName(full.substr(0, bar), ns, panel, id) ) { return; }
		fireUi("ui.on_select", ns, panel, id, full.substr(bar + 1));
	}

	// Enter was pressed in a mod text box. Field::callback fires once the text is committed,
	// which is the moment a search should run.
	void onSamField(Field& f)
	{
		std::string ns, panel, id;
		if ( !parseWidgetName(f.getName() ? f.getName() : "", ns, panel, id) ) { return; }
		fireUi("ui.on_submit", ns, panel, id, f.getText() ? f.getText() : "");
	}

	void paintWidget(Frame* panelFrame, const Panel& p, const UiWidget& v)
	{
		const std::string wn = widgetName(p.ns, p.id, v.id);

		if ( v.kind == UiWidget::LABEL )
		{
			Field* f = panelFrame->findField(wn.c_str());
			if ( !f )
			{
				f = panelFrame->addField(wn.c_str(), 512);
				if ( !f ) { return; }
				f->setHJustify(Field::justify_t::LEFT);
				f->setVJustify(Field::justify_t::TOP);
			}
			const std::string lf = v.font.empty() ? (p.font.empty() ? kDefaultFont : p.font) : v.font;
			f->setFont(lf.c_str());
			// Height from the font, not a magic 24: a label in a 32px face was being clipped
			// to a 24px box.
			const int lh = fontLineHeight(lf);
			f->setSize(SDL_Rect{ v.x, v.y, v.w > 0 ? v.w : p.w, lh * 2 });
			f->setText(v.text.c_str());
			f->setColor(v.color);
			return;
		}

		if ( v.kind == UiWidget::BUTTON )
		{
			Button* b = panelFrame->findButton(wn.c_str());
			if ( !b )
			{
				b = panelFrame->addButton(wn.c_str());
				if ( !b ) { return; }
				b->setCallback(&onSamButton);
			}
			b->setSize(SDL_Rect{ v.x, v.y, v.w, v.h });
			b->setFont((v.font.empty() ? (p.font.empty() ? std::string(kDefaultFont) : p.font) : v.font).c_str());
			b->setText(v.text.c_str());
			b->setTextColor(v.color);
			b->setTextHighlightColor(v.off ? v.color : makeColor(255, 255, 255, 255));
			if ( p.window >= 0 )
			{
				// As the game's own sort button: the mouse only, and no key pictures over it.
				b->setHideGlyphs(true);
				b->setHideKeyboardGlyphs(true);
				b->setHideSelectors(true);
				b->setMenuConfirmControlType(0);
				b->setTickCallback([](Widget& w) {
					const int me = w.getOwner();
					if ( w.isSelected() && ( players[me]->shootmode || !inputs.getVirtualMouse(me)->draw_cursor ) ) { w.deselect(); }
				});
			}
			b->setDisabled(v.off);
			const bool styled = !v.path.empty() || v.back || v.off;
			if ( styled || b->getColor() )   // the second: a style that was taken away again
			{
				b->setBackground(v.path.c_str());
				b->setBackgroundHighlighted(v.hover.c_str());
				b->setBackgroundActivated(v.pressed.c_str());
				// a picture is drawn as it is; a plain button keeps the game's own colour (none) unless told
				Uint32 c = v.back ? v.back : v.path.empty() ? 0 : 0xFFFFFFFF;
				if ( v.off && c )
				{
					Uint8 r, g, bl, a;
					getColor(c, &r, &g, &bl, &a);
					c = makeColor(r / 2, g / 2, bl / 2, a * 3 / 4);
				}
				b->setColor(c);
				Uint8 r, g, bl, a;
				getColor(c, &r, &g, &bl, &a);
				// under the mouse: its own picture as it is, else the same one a little warmer
				b->setHighlightColor(!v.hover.empty() || !c ? c : makeColor(r, g * 9 / 10, bl * 7 / 10, a));
			}
			return;
		}

		if ( v.kind == UiWidget::ITEM )
		{
			// A S.A.M button (same callback, same right-click) with pictures under it. Frame::draw
			// paints plain images, then fields, then buttons, and only then on-top fields: so the
			// outline, a dark backing, the icon and the corner picture are plain images (drawn in
			// this creation order), the Button on top of them is see-through and only tints on
			// hover, and the count is an on-top Field that lands above the icon. (On-top images
			// would come after on-top fields and hide the count.) The parts' names end in
			// kRowSep + a letter, which parseWidgetName never sees: only the Button routes a click.
			auto picture = [&](const char* suffix, SDL_Rect pos, Uint32 col, const std::string& path, bool ontop)
			{
				const std::string n = wn + std::string(1, kRowSep) + suffix;
				Frame::image_t* im = panelFrame->findImage(n.c_str());
				if ( !im )
				{
					// Always created (hidden when empty) so the draw order stays o, b, i, c.
					im = panelFrame->addImage(pos, col, path.empty() ? "images/system/white.png" : path.c_str(), n.c_str());
					if ( !im ) { return; }
				}
				im->pos = pos;
				im->color = col;
				if ( !path.empty() ) { im->path = path; }
				im->ontop = ontop;
				im->disabled = path.empty();
			};
			picture("o", SDL_Rect{ v.x - 2, v.y - 2, v.w + 4, v.h + 4 }, v.outline,
				v.outline ? "images/system/white.png" : "", false);
			picture("b", SDL_Rect{ v.x, v.y, v.w, v.h }, makeColor(10, 9, 8, 255), "images/system/white.png", false);
			Button* b = panelFrame->findButton(wn.c_str());
			if ( !b )
			{
				b = panelFrame->addButton(wn.c_str());
				if ( !b ) { return; }
				b->setCallback(&onSamButton);
			}
			b->setSize(SDL_Rect{ v.x, v.y, v.w, v.h });
			b->setText("");
			// See-through: the backing image is the background; the hover tint draws over the icon.
			b->setColor(makeColor(0, 0, 0, 0));
			b->setHighlightColor(makeColor(255, 235, 190, 70));
			const Uint32 white = makeColor(255, 255, 255, 255);
			picture("i", SDL_Rect{ v.x + 2, v.y + 2, v.w - 4, v.h - 4 }, white, itemIconPath(v.look), false);
			const int cs = std::max(8, std::min(v.w, v.h) / 3);
			picture("c", SDL_Rect{ v.x + v.w - cs - 1, v.y + v.h - cs - 1, cs, cs }, white, v.corner, false);
			// The count: bottom-right, or bottom-left while the corner picture is there.
			const std::string nn = wn + std::string(1, kRowSep) + "n";
			Field* f = panelFrame->findField(nn.c_str());
			if ( !f )
			{
				f = panelFrame->addField(nn.c_str(), 16);
				if ( !f ) { return; }
				f->setOntop(true);
				f->setVJustify(Field::justify_t::BOTTOM);
			}
			f->setHJustify(v.corner.empty() ? Field::justify_t::RIGHT : Field::justify_t::LEFT);
			f->setFont((v.font.empty() ? (p.font.empty() ? std::string(kDefaultFont) : p.font) : v.font).c_str());
			f->setSize(SDL_Rect{ v.x + 3, v.y + 2, std::max(0, v.w - 6), std::max(0, v.h - 3) });
			f->setColor(white);
			f->setText(v.look.type >= 0 && v.look.count > 1 ? std::to_string(v.look.count).c_str() : "");
			return;
		}

		if ( v.kind == UiWidget::LIST )
		{
			// A sub-frame holding entries. setActualSize taller than the visible size is what
			// turns scrolling on (Frame.hpp sets allowScrolling from it).
			Frame* lf = panelFrame->findFrame(wn.c_str());
			if ( !lf )
			{
				lf = panelFrame->addFrame(wn.c_str());
				if ( !lf ) { return; }
			}
			lf->setSize(SDL_Rect{ v.x, v.y, v.w, v.h });
			lf->setColor(makeColor(10, 9, 8, 200));
			lf->setBorderColor(makeColor(96, 80, 48, 255));
			lf->setBorder(1);
			lf->setHollow(false);
			lf->setClickable(true);
			lf->setScrollBarsEnabled(true);
			lf->setMenuConfirmControlType(0);   // usePad answers a controller here

			// Rebuild the rows wholesale. A list is redrawn on every keystroke of a search
			// box, so this path has to be simple more than it has to be clever.
			//
			// Safe to clear outright: every caller that could be inside a script dispatch
			// has already returned via deferRepaint(), so the engine is never part-way
			// through processing these entries when we get here.
			lf->clearEntries();
			// 'lf' above is the list Frame; name the font distinctly.
			const std::string rowFont = v.font.empty() ? (p.font.empty() ? kDefaultFont : p.font) : v.font;
			const int rowH = v.rowHeight > 0 ? v.rowHeight : (fontLineHeight(rowFont) + 4);
			// Tell the engine the same two numbers we are about to size the content with.
			// Without these the sub-frame keeps Frame's default 24px face and lays rows out
			// at its own ~36px pitch, while the scroll extent below is computed from OUR
			// 24px -- so the extent came to two thirds of the real content and the last
			// third of every list could not be scrolled to. It also made sam_ui_font and
			// sam_ui_list_row_height silently inert on lists, which the API reference
			// promises they are not.
			lf->setFont(rowFont.c_str());
			lf->setEntrySize(rowH);
			for ( const ListRow& r : v.rows )
			{
				const std::string en = wn + std::string(1, kRowSep) + r.id;
				Frame::entry_t* e = lf->addEntry(en.c_str(), false);
				if ( !e ) { continue; }
				e->text = r.text;
				e->color = r.color;
				e->clickable = true;
				e->click = &onSamEntry;
			}
			const int contentH = (int)v.rows.size() * rowH;
			lf->setActualSize(SDL_Rect{ 0, 0, v.w, contentH > v.h ? contentH : v.h });
			return;
		}

		if ( v.kind == UiWidget::INPUT )
		{
			Field* f = panelFrame->findField(wn.c_str());
			if ( !f )
			{
				f = panelFrame->addField(wn.c_str(), 128);
				if ( !f ) { return; }
				f->setHJustify(Field::justify_t::LEFT);
				f->setVJustify(Field::justify_t::CENTER);
				f->setEditable(true);
				f->setCallback(&onSamField);
			}
			f->setFont((v.font.empty() ? (p.font.empty() ? std::string(kDefaultFont) : p.font) : v.font).c_str());
			f->setSize(SDL_Rect{ v.x, v.y, v.w, v.h });
			f->setColor(v.color);
			f->setBackgroundColor(makeColor(10, 9, 8, 220));
			// Only seed the text when the script sets it; otherwise a repaint would wipe what
			// the player is halfway through typing.
			if ( !v.text.empty() && (!f->getText() || f->getText()[0] == '\0') )
			{
				f->setText(v.text.c_str());
			}
			return;
		}

		// IMAGE
		Frame::image_t* img = panelFrame->findImage(wn.c_str());
		if ( !img )
		{
			panelFrame->addImage(SDL_Rect{ v.x, v.y, v.w, v.h }, v.color, v.path.c_str(), wn.c_str());
			return;
		}
		img->pos = SDL_Rect{ v.x, v.y, v.w, v.h };
		img->color = v.color;
		img->path = v.path;
	}

	// Build (or rebuild) one panel's Frame from its retained description.
	Frame* paintPanel(const Panel& p)
	{
		Frame* r = hostOf(p, true);
		if ( !r ) { return nullptr; }   // ensure() paints it when there is somewhere to
		const std::string fn = panelFrameName(p.ns, p.id);
		Frame* f = r->findFrame(fn.c_str());
		if ( !f )
		{
			f = r->addFrame(fn.c_str());
			if ( !f ) { return nullptr; }
		}
		f->setSize(SDL_Rect{ p.x, p.y, p.w, p.h });
		f->setActualSize(SDL_Rect{ 0, 0, p.w, p.h });
		const bool attached = p.window >= 0;   // part of the game's window: nothing of its own shows unless asked for
		f->setColor(p.bg ? p.bg : attached ? 0 : makeColor(18, 16, 14, 236));
		f->setBorderColor(p.border ? p.border : makeColor(160, 132, 74, 255));
		f->setBorder(p.borderWidth >= 0 ? p.borderWidth : attached ? 0 : 2);
		// This is the whole point of the module: a panel is NOT hollow, so it receives input.
		f->setHollow(attached && !p.bg);
		f->setClickable(true);

		if ( !p.title.empty() )
		{
			Field* t = f->findField("~title");
			if ( !t )
			{
				t = f->addField("~title", 128);
				if ( t )
				{
					t->setHJustify(Field::justify_t::CENTER);
					t->setVJustify(Field::justify_t::TOP);
				}
			}
			if ( t )
			{
				t->setSize(SDL_Rect{ 0, 6, p.w, 24 });
				t->setText(p.title.c_str());
				t->setColor(makeColor(214, 184, 116, 255));
			}
		}
		for ( const UiWidget& v : p.widgets ) { paintWidget(f, p, v); }
		if ( attached ) { placeAttached(p, f); }
		return f;
	}

	Panel* find(const std::string& ns, const std::string& id)
	{
		auto it = s_panels.find(keyOf(ns, id));
		return ( it != s_panels.end() ) ? &it->second : nullptr;
	}

	// Add or update a widget in the retained description, then draw it if the tree is up.
	bool setWidget(const std::string& ns, const std::string& panelId, const UiWidget& v)
	{
		if ( v.id.empty() ) { return false; }
		Panel* p = find(ns, panelId);
		if ( !p )
		{
			SAM_WARN(MOD, "[" + ns + "] tried to add widget '" + v.id + "' to panel '" + panelId
				+ "', which is not open. Call sam_ui_open first.");
			return false;
		}
		bool replaced = false;
		bool kindChanged = false;
		for ( UiWidget& existing : p->widgets )
		{
			if ( existing.id == v.id )
			{
				kindChanged = ( existing.kind != v.kind );
				existing = v; replaced = true; break;
			}
		}
		if ( !replaced ) { p->widgets.push_back(v); }

		// A widget id reused with a different KIND has to rebuild the panel: paintWidget
		// finds engine widgets by name, so a label turned into a text box found the old
		// non-editable Field and kept it -- a box nobody could type into -- and the reverse
		// left a 'label' that still ate the keyboard. A full repaint recreates by kind.
		if ( kindChanged ) { s_dirty.insert(keyOf(ns, panelId)); return true; }
		if ( deferRepaint(ns, panelId) ) { return true; }   // repainted next frame
		if ( Frame* pf = paintPanel(*p) ) { paintWidget(pf, *p, v); }   // else recorded; ensure() paints it when the UI exists
		return true;
	}
#endif
}

// ---- panels ----------------------------------------------------------------------------

bool SAMUi::open(const std::string& ns, const std::string& id,
	int x, int y, int w, int h, const std::string& title, bool modal)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)id; (void)x; (void)y; (void)w; (void)h; (void)title; (void)modal;
	return false;
#else
	if ( id.empty() ) { return false; }
	if ( w < 16 ) { w = 16; }
	if ( h < 16 ) { h = 16; }

	Panel& p = s_panels[keyOf(ns, id)];
	const bool isNew = p.id.empty();
	p.ns = ns; p.id = id; p.title = title;
	p.x = x; p.y = y; p.w = w; p.h = h; p.modal = modal && p.window < 0;
	if ( isNew ) { p.widgets.clear(); }

	// Panel coordinates are VIRTUAL screen units, not the player's device resolution:
	// 1280x720 on a 16:9 display at the default UI scale, regardless of monitor size. A
	// panel placed past that edge is not merely clipped -- Frame::draw computes a negative
	// width and returns early (Frame.cpp), so nothing is drawn at all: no panel, no
	// widgets, no input. Since this call still succeeds, and the framework exposes no way to
	// ask how big the screen is, a modder who assumed device pixels sees their mod do
	// nothing with no explanation. Say so.
	if ( x >= Frame::virtualScreenX || y >= Frame::virtualScreenY || x + w <= 0 || y + h <= 0 )
	{
		SAM_WARN(MOD, "[" + ns + "] panel '" + id + "' is placed at ("
			+ std::to_string(x) + "," + std::to_string(y) + ") which is outside the "
			+ std::to_string(Frame::virtualScreenX) + "x" + std::to_string(Frame::virtualScreenY)
			+ " virtual screen, so it will not be drawn. These are virtual units, not your"
			" monitor's pixels -- they do not change with resolution.");
	}

	if ( deferRepaint(ns, id) ) { return true; }   // repainted next frame by ensure()
	paintPanel(p);
	SAM_INFO(MOD, "[" + ns + "] opened panel '" + id + "' " + std::to_string(w) + "x"
		+ std::to_string(h) + " at (" + std::to_string(x) + "," + std::to_string(y) + ")"
		+ (modal ? " (modal)" : ""));
	return true;
#endif
}

bool SAMUi::close(const std::string& ns, const std::string& id)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)id;
	return false;
#else
	auto it = s_panels.find(keyOf(ns, id));
	if ( it == s_panels.end() ) { return false; }
	removeFrames(it->second);
	s_panels.erase(it);
	return true;
#endif
}

void SAMUi::closeNamespace(const std::string& ns)
{
#ifdef SAM_UI_HAVE_ENGINE
	const std::string prefix = ns + std::string(1, '\0');
	for ( auto it = s_panels.begin(); it != s_panels.end(); )
	{
		if ( it->first.compare(0, prefix.size(), prefix) != 0 ) { ++it; continue; }
		removeFrames(it->second);
		it = s_panels.erase(it);
	}
#else
	(void)ns;
#endif
}

void SAMUi::closeAll()
{
	const bool had = !s_panels.empty();
	s_panels.clear();
#ifdef SAM_UI_HAVE_ENGINE
	for ( Frame* r : { root(false), inventoryRoot(false) } ) { if ( r ) { r->removeSelf(); } }
#endif
	if ( had ) { SAM_INFO(MOD, "Closed every mod panel."); }
}

bool SAMUi::isOpen(const std::string& ns, const std::string& id)
{
	return s_panels.find(keyOf(ns, id)) != s_panels.end();
}

bool SAMUi::isOpenFor(int player, const std::string& ns, const std::string& id)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)player;
	return isOpen(ns, id);
#else
	if ( player >= MAXPLAYERS ) { return false; }
	if ( player < 0 ) { player = SAMNet::defaultScreenPlayer(); }
	// A player on this machine: this machine's panels (splitscreen players share them).
	if ( players[player] && players[player]->isLocalPlayer() ) { return isOpen(ns, id); }
	// A player on another machine: what their game last reported, which only the host keeps.
	if ( multiplayer == SERVER && SAMNet::isRemotePlayer(player) )
	{
		return s_remote[player].open.find(keyOf(ns, id)) != s_remote[player].open.end();
	}
	return false;
#endif
}

std::string SAMUi::inputTextFor(int player, const std::string& ns, const std::string& panel, const std::string& id)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)player;
	return inputText(ns, panel, id);
#else
	if ( player >= MAXPLAYERS ) { return ""; }
	if ( player < 0 ) { player = SAMNet::defaultScreenPlayer(); }
	if ( players[player] && players[player]->isLocalPlayer() ) { return inputText(ns, panel, id); }
	if ( multiplayer == SERVER && SAMNet::isRemotePlayer(player) )
	{
		const auto p = s_remote[player].open.find(keyOf(ns, panel));
		if ( p == s_remote[player].open.end() ) { return ""; }
		const auto t = p->second.find(id);
		return ( t != p->second.end() ) ? t->second : std::string();
	}
	return "";
#endif
}

bool SAMUi::clearWidgets(const std::string& ns, const std::string& id)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)id;
	return false;
#else
	Panel* p = find(ns, id);
	if ( !p ) { return false; }
	p->widgets.clear();
	// Drop and rebuild the Frame: removing individual children one kind at a time is fiddly
	// and this is the path a search box takes on every keystroke, so it must be simple.
	if ( deferRepaint(ns, id) ) { return true; }   // repainted next frame by ensure()
	removeFrames(*p);
	paintPanel(*p);
	return true;
#endif
}

// ---- widgets ---------------------------------------------------------------------------

bool SAMUi::label(const std::string& ns, const std::string& panel, const std::string& id,
	int x, int y, int w, const std::string& text, unsigned int rgba)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)x; (void)y; (void)w; (void)text; (void)rgba;
	return false;
#else
	UiWidget v; v.kind = UiWidget::LABEL; v.id = id;
	v.x = x; v.y = y; v.w = w; v.text = text; v.color = rgba;
	return setWidget(ns, panel, v);
#endif
}

bool SAMUi::button(const std::string& ns, const std::string& panel, const std::string& id,
	int x, int y, int w, int h, const std::string& text)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)x; (void)y; (void)w; (void)h; (void)text;
	return false;
#else
	UiWidget v; v.kind = UiWidget::BUTTON; v.id = id;
	v.x = x; v.y = y; v.w = w; v.h = h; v.text = text;
	v.color = makeColor(214, 184, 116, 255);
	// Keep the style, as itemButton does, so changing the words does not lose the picture.
	if ( Panel* p = find(ns, panel) )
	{
		for ( const UiWidget& e : p->widgets )
		{
			if ( e.id != id || e.kind != UiWidget::BUTTON ) { continue; }
			v.path = e.path; v.hover = e.hover; v.pressed = e.pressed; v.tip = e.tip;
			v.back = e.back; v.color = e.color; v.off = e.off; v.font = e.font;
			break;
		}
	}
	return setWidget(ns, panel, v);
#endif
}

bool SAMUi::buttonStyle(const std::string& ns, const std::string& panel, const std::string& id,
	const SamValue& opts, std::string& why)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)opts; (void)why;
	return false;
#else
	Panel* p = find(ns, panel);
	const UiWidget* was = nullptr;
	if ( p ) { for ( const UiWidget& e : p->widgets ) { if ( e.id == id && e.kind == UiWidget::BUTTON ) { was = &e; } } }
	if ( !was ) { why = p ? "the panel has no button '" + id + "'." : "the panel '" + panel + "' is not open."; return false; }
	if ( !opts.isNil() && !opts.isMap() ) { why = "the style must be a table of options."; return false; }
	UiWidget v = *was;
	v.path = v.hover = v.pressed = v.tip = "";
	v.back = 0;
	v.off = false;
	v.color = makeColor(214, 184, 116, 255);
	for ( const auto& kv : opts.map )
	{
		std::string key = kv.first;
		for ( char& c : key ) { c = (char)tolower((unsigned char)c); }
		const SamValue& o = kv.second;
		if ( o.isNil() ) { continue; }
		std::string* const picture = key == "image" ? &v.path : key == "hover" ? &v.hover : key == "pressed" ? &v.pressed : nullptr;
		if ( picture || key == "tip" )
		{
			if ( o.type != SamValue::Type::Str ) { why = key + " must be a string."; return false; }
			if ( !picture ) { v.tip = o.s; continue; }
			*picture = SAMImages::resolve(ns, o.s);
			if ( picture->empty() ) { why = "the picture '" + o.s + "' was not found."; return false; }
		}
		else if ( key == "color" || key == "text_color" )
		{
			if ( !o.isNumber() ) { why = key + " must be a colour (0xRRGGBBAA)."; return false; }
			const unsigned long long c = (unsigned long long)opts.whole(kv.first, 0);
			(key == "color" ? v.back : v.color) = makeColor((Uint8)(c >> 24), (Uint8)(c >> 16), (Uint8)(c >> 8), (Uint8)c);
		}
		else if ( key == "disabled" )
		{
			if ( o.type != SamValue::Type::Bool ) { why = "disabled must be true or false."; return false; }
			v.off = o.b;
		}
		else { why = "there is no option '" + kv.first + "'; those are image, hover, pressed, color, text_color, disabled and tip."; return false; }
	}
	return setWidget(ns, panel, v);
#endif
}

bool SAMUi::attach(const std::string& ns, const std::string& panel, const std::string& window,
	const std::string& corner, int x, int y, std::string& why)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)window; (void)corner; (void)x; (void)y; (void)why;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { why = "the panel '" + panel + "' is not open. Call sam_ui_open first."; return false; }
	const int win = window.empty() ? -1 : SAMWindows::find(window);
	if ( win < 0 && !window.empty() ) { why = "the game has no window '" + window + "'; those are " + SAMWindows::names() + "."; return false; }
	const std::string at = corner.empty() ? "topleft" : corner;
	static const std::map<std::string, std::pair<int, int>> corners = {
		{ "topleft", { 0, 0 } }, { "top", { 1, 0 } }, { "topright", { 2, 0 } }, { "left", { 0, 1 } }, { "center", { 1, 1 } },
		{ "right", { 2, 1 } }, { "bottomleft", { 0, 2 } }, { "bottom", { 1, 2 } }, { "bottomright", { 2, 2 } } };
	const auto c = corners.find(at);
	if ( c == corners.end() ) { why = "there is no corner '" + at + "'; those are topleft, top, topright, left, center, right, bottomleft, bottom and bottomright."; return false; }
	const bool moves = ( win < 0 ) != ( p->window < 0 ) || SAMWindows::inInventory(win) != SAMWindows::inInventory(p->window);
	if ( moves && !s_inDispatch ) { removeFrames(*p); }
	p->window = win;
	p->cornerX = c->second.first; p->cornerY = c->second.second;
	p->offX = x; p->offY = y;
	if ( win >= 0 ) { p->modal = false; }   // its window frees the mouse; a hidden modal panel would keep it for good
	if ( deferRepaint(ns, panel) ) { return true; }
	paintPanel(*p);
	return true;
#endif
}

bool SAMUi::takeDrop(int player, std::string& ns, std::string& panel, std::string& id)
{
#ifdef SAM_UI_HAVE_ENGINE
	const Panel* p = nullptr;
	SDL_Rect at{ 0, 0, 0, 0 };
	const UiWidget* w = s_panels.empty() || player != localClicker() ? nullptr
		: underMouse([](const UiWidget& w) { return ( w.kind == UiWidget::BUTTON || w.kind == UiWidget::ITEM ) && !w.off; }, &p, at);
	if ( !w ) { return false; }
	ns = p->ns;
	panel = p->id;
	id = w->id;
	s_droppedOn = true;
	return true;
#else
	(void)player; (void)ns; (void)panel; (void)id;
	return false;
#endif
}

void SAMUi::note(const std::string& text)
{
#ifdef SAM_UI_HAVE_ENGINE
	noteBox(kNoteBox, text, Frame::virtualScreenX / 2, 96);
#else
	(void)text;
#endif
}

bool SAMUi::image(const std::string& ns, const std::string& panel, const std::string& id,
	int x, int y, int w, int h, const std::string& path, unsigned int rgba)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)x; (void)y; (void)w; (void)h; (void)path; (void)rgba;
	return false;
#else
	if ( path.empty() ) { return false; }
	UiWidget v; v.kind = UiWidget::IMAGE; v.id = id;
	v.x = x; v.y = y; v.w = w; v.h = h; v.path = path; v.color = rgba;
	return setWidget(ns, panel, v);
#endif
}

bool SAMUi::itemButton(const std::string& ns, const std::string& panel, const std::string& id,
	int x, int y, int w, int h, const ItemLook& look)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)x; (void)y; (void)w; (void)h; (void)look;
	return false;
#else
	UiWidget v; v.kind = UiWidget::ITEM; v.id = id;
	v.x = x; v.y = y; v.w = w; v.h = h; v.look = look;
	// Keep the style, so a mod that refreshes a selected item does not lose its outline.
	if ( Panel* p = find(ns, panel) )
	{
		for ( const UiWidget& e : p->widgets )
		{
			if ( e.id == id && e.kind == UiWidget::ITEM ) { v.outline = e.outline; v.corner = e.corner; v.font = e.font; break; }
		}
	}
	return setWidget(ns, panel, v);
#endif
}

bool SAMUi::itemButtonStyle(const std::string& ns, const std::string& panel, const std::string& id,
	unsigned int outlineRgba, const std::string& cornerPath)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)outlineRgba; (void)cornerPath;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { return false; }
	for ( const UiWidget& e : p->widgets )
	{
		if ( e.id != id || e.kind != UiWidget::ITEM ) { continue; }
		UiWidget v = e;
		v.outline = outlineRgba;
		v.corner = cornerPath;
		return setWidget(ns, panel, v);
	}
	return false;
#endif
}

bool SAMUi::itemLookOfUid(std::uint32_t uid, ItemLook& out)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)uid; (void)out;
	return false;
#else
	if ( uid == 0 ) { return false; }
	auto inList = [uid](list_t* l) -> const Item*
	{
		for ( node_t* n = l ? l->first : nullptr; n; n = n->next )
		{
			const Item* it = (const Item*)n->element;
			if ( it && it->uid == uid ) { return it; }
		}
		return nullptr;
	};
	// Equipping takes a monster's item out of its pockets, so the slots are searched too.
	auto inSlots = [uid](const Stat* s) -> const Item*
	{
		if ( !s ) { return nullptr; }
		for ( const Item* it : { s->helmet, s->breastplate, s->gloves, s->shoes, s->shield,
			s->weapon, s->cloak, s->amulet, s->ring, s->mask } )
		{
			if ( it && it->uid == uid ) { return it; }
		}
		return nullptr;
	};
	const Item* found = nullptr;
	for ( int pl = 0; pl < MAXPLAYERS && !found; ++pl )
	{
		found = inList(SAMMpInventory::listFor(pl));
		if ( !found && players[pl] && players[pl]->isLocalPlayer() ) { found = inSlots(stats[pl]); }
	}
	for ( node_t* n = map.creatures ? map.creatures->first : nullptr; n && !found; n = n->next )
	{
		Entity* e = (Entity*)n->element;
		if ( !e || e->behavior != &actMonster ) { continue; }
		Stat* s = e->getStats();
		if ( !s ) { continue; }
		found = inList(&s->inventory);
		if ( !found ) { found = inSlots(s); }
	}
	if ( !found ) { return false; }
	out.type = (int)found->type;
	out.appearance = (int)found->appearance;
	out.identified = found->identified;
	out.beatitude = (int)found->beatitude;
	out.status = (int)found->status;
	out.count = (int)found->count;
	return true;
#endif
}

std::string SAMUi::itemRowWire(double uid)
{
#ifdef SAM_UI_HAVE_ENGINE
	ItemLook look;
	if ( uid >= 1 && uid <= 4294967295.0 ) { itemLookOfUid((std::uint32_t)uid, look); }
	SAMNet::Writer w;
	auto key = [&w](const char* k) { w.u8(SAMNet::Tag::Str); w.str16(k); };
	w.u8(SAMNet::Tag::Map);
	w.u16(6);
	key("type");       w.u8(SAMNet::Tag::Int); w.i64(look.type);
	key("appearance"); w.u8(SAMNet::Tag::Int); w.i64(look.appearance);
	key("identified"); w.u8(look.identified ? SAMNet::Tag::True : SAMNet::Tag::False);
	key("beatitude");  w.u8(SAMNet::Tag::Int); w.i64(look.beatitude);
	key("status");     w.u8(SAMNet::Tag::Int); w.i64(look.status);
	key("count");      w.u8(SAMNet::Tag::Int); w.i64(look.count);
	return std::move(w.buf);
#else
	(void)uid;
	return std::string();
#endif
}

bool SAMUi::list(const std::string& ns, const std::string& panel, const std::string& id,
	int x, int y, int w, int h)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)x; (void)y; (void)w; (void)h;
	return false;
#else
	UiWidget v; v.kind = UiWidget::LIST; v.id = id;
	v.x = x; v.y = y; v.w = w; v.h = h;
	// Keep any rows already added, so re-declaring a list to move it does not empty it.
	if ( Panel* p = find(ns, panel) )
	{
		for ( const UiWidget& e : p->widgets )
		{
			if ( e.id == id && e.kind == UiWidget::LIST ) { v.rows = e.rows; break; }
		}
	}
	return setWidget(ns, panel, v);
#endif
}

bool SAMUi::listAdd(const std::string& ns, const std::string& panel, const std::string& id,
	const std::string& rowId, const std::string& text, unsigned int rgba)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)rowId; (void)text; (void)rgba;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { return false; }
	for ( UiWidget& v : p->widgets )
	{
		if ( v.id != id || v.kind != UiWidget::LIST ) { continue; }
		ListRow r; r.id = rowId; r.text = text; r.color = rgba;
		bool replaced = false;
		for ( ListRow& existing : v.rows )
		{
			if ( existing.id == rowId ) { existing = r; replaced = true; break; }
		}
		if ( !replaced ) { v.rows.push_back(r); }
		// Same rule as setWidget: while a script handler is running, the engine is part-way
		// through its own widget processing and still holds a pointer into the very entry
		// that was clicked. Rebuilding the list here freed it under the engine's feet -- a
		// ui.on_select handler that refills its own list is the ordinary case. Defer.
		if ( deferRepaint(ns, panel) ) { return true; }
		if ( Frame* pf = frameOf(*p) ) { paintWidget(pf, *p, v); }
		return true;
	}
	SAM_WARN(MOD, "[" + ns + "] sam_ui_list_add: no list '" + id + "' on panel '" + panel + "'.");
	return false;
#endif
}

bool SAMUi::listClear(const std::string& ns, const std::string& panel, const std::string& id)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { return false; }
	for ( UiWidget& v : p->widgets )
	{
		if ( v.id != id || v.kind != UiWidget::LIST ) { continue; }
		v.rows.clear();
		// Same rule as setWidget: while a script handler is running, the engine is part-way
		// through its own widget processing and still holds a pointer into the very entry
		// that was clicked. Rebuilding the list here freed it under the engine's feet -- a
		// ui.on_select handler that refills its own list is the ordinary case. Defer.
		if ( deferRepaint(ns, panel) ) { return true; }
		if ( Frame* pf = frameOf(*p) ) { paintWidget(pf, *p, v); }
		return true;
	}
	return false;
#endif
}

bool SAMUi::input(const std::string& ns, const std::string& panel, const std::string& id,
	int x, int y, int w, int h, const std::string& text)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)x; (void)y; (void)w; (void)h; (void)text;
	return false;
#else
	UiWidget v; v.kind = UiWidget::INPUT; v.id = id;
	v.x = x; v.y = y; v.w = w; v.h = h; v.text = text;
	v.color = makeColor(230, 222, 205, 255);
	return setWidget(ns, panel, v);
#endif
}

std::string SAMUi::inputText(const std::string& ns, const std::string& panel, const std::string& id)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id;
	return "";
#else
	// Read the live Field rather than the retained copy: the player has been typing into the
	// widget, and the description only holds what the SCRIPT last set.
	const Panel* p = find(ns, panel);
	Frame* pf = p ? frameOf(*p) : nullptr;
	Field* f = pf ? pf->findField(widgetName(ns, panel, id).c_str()) : nullptr;
	return f && f->getText() ? f->getText() : "";
#endif
}

bool SAMUi::panelStyle(const std::string& ns, const std::string& panel,
	unsigned int bg, unsigned int border, int borderWidth)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)bg; (void)border; (void)borderWidth;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { return false; }
	if ( bg ) { p->bg = bg; }
	if ( border ) { p->border = border; }
	if ( borderWidth >= 0 ) { p->borderWidth = borderWidth; }
	if ( deferRepaint(ns, panel) ) { return true; }   // repainted next frame by ensure()
	paintPanel(*p);
	return true;
#endif
}

bool SAMUi::font(const std::string& ns, const std::string& panel, const std::string& id,
	const std::string& fontName)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)fontName;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { return false; }
	// The game draws with whatever it is given, and a font that did not load is a null pointer there.
	if ( !fontName.empty() && !SAMNametags::fontLoads(fontName, 1, 999) )
	{
		SAM_WARN("UI", "sam_ui_font refused: the font '" + fontName + "' does not load. Use \"path\", \"path#size\" or \"path#size#outline\".");
		return false;
	}
	if ( id.empty() )
	{
		// Panel-wide: applies to what is there and to anything added later.
		p->font = fontName;
		for ( UiWidget& v : p->widgets ) { v.font.clear(); }
	}
	else
	{
		bool found = false;
		for ( UiWidget& v : p->widgets ) { if ( v.id == id ) { v.font = fontName; found = true; break; } }
		if ( !found ) { return false; }
	}
	// Drop and rebuild: a font change moves every metric on the panel.
	if ( deferRepaint(ns, panel) ) { return true; }   // repainted next frame by ensure()
	removeFrames(*p);
	paintPanel(*p);
	return true;
#endif
}

bool SAMUi::listRowHeight(const std::string& ns, const std::string& panel,
	const std::string& id, int px)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)ns; (void)panel; (void)id; (void)px;
	return false;
#else
	Panel* p = find(ns, panel);
	if ( !p ) { return false; }
	for ( UiWidget& v : p->widgets )
	{
		if ( v.id != id || v.kind != UiWidget::LIST ) { continue; }
		v.rowHeight = px > 0 ? px : 0;
		if ( Frame* pf = frameOf(*p) ) { paintWidget(pf, *p, v); }
		return true;
	}
	return false;
#endif
}

bool SAMUi::textSize(const std::string& text, const std::string& fontName, int& w, int& h)
{
	w = 0; h = 0;
#ifndef SAM_UI_HAVE_ENGINE
	(void)text; (void)fontName;
	return false;
#else
	const std::string name = fontName.empty() ? kDefaultFont : fontName;
	return SAMNametags::fontLoads(name, 1, 999) && Font::get(name.c_str())->sizeText(text.c_str(), &w, &h) == 0;
#endif
}

// ---- engine hooks -----------------------------------------------------------------------

bool SAMUi::keyboardCaptured()
{
#ifndef SAM_UI_HAVE_ENGINE
	return false;
#else
	if ( s_panels.empty() ) { return false; }   // free in vanilla and for most mods
	for ( const auto& kv : s_panels )
	{
		const Panel& p = kv.second;
		for ( const UiWidget& v : p.widgets )
		{
			if ( v.kind != UiWidget::INPUT ) { continue; }
			Frame* pf = frameOf(p);
			if ( !pf ) { break; }
			Field* f = pf->findField(widgetName(p.ns, p.id, v.id).c_str());
			if ( f && f->isActivated() ) { return true; }
		}
	}
	return false;
#endif
}

bool SAMUi::keyboardCapturedFor(int player)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)player;
	return false;
#else
	if ( s_panels.empty() ) { return false; }   // the vanilla path: one test
	return player == keyboardPlayer() && keyboardCaptured();
#endif
}

void SAMUi::ensure()
{
#ifdef SAM_UI_HAVE_ENGINE
	// Cursor ownership, before the early-out: a panel may have been closed since last frame,
	// and if we cleared shootmode for it we still owe the player their mouse back.
	{
		const bool wantCursor = modalActive();
		if ( wantCursor )
		{
			// Re-assert EVERY frame rather than only on the rising edge. The engine sets
			// shootmode back to true in a dozen places of its own -- closing an inventory,
			// finishing a level load, doNewGame -- so a flag set once and never rechecked
			// left a modal panel still drawn but permanently unclickable, with the player
			// unable to recover it from inside the game. The first floor change was enough
			// to trigger it.
			//
			// Still yield to a vanilla GUI the player opened themselves: while gui_mode is
			// anything other than NONE the engine owns the cursor, and fighting it every
			// frame would break their inventory instead.
			// Scoped to the player who actually owns the mouse. A panel has no owner, so
			// taking the cursor from every local player meant one splitscreen player opening
			// a mod window disabled the OTHER player's aiming as well.
			const int kbOwner = keyboardPlayer();
			for ( int c = 0; c < MAXPLAYERS; ++c )
			{
				if ( players[c] && players[c]->isLocalPlayer()
					&& ( kbOwner < 0 || c == kbOwner )
					&& players[c]->gui_mode == GUI_MODE_NONE && players[c]->shootmode )
				{
					players[c]->shootmode = false;
				}
			}
			s_heldCursor = true;
		}
		else if ( !wantCursor && s_heldCursor )
		{
			// Only restore what we took, and only to the player who actually has the mouse.
			// A panel has no owner, so an unscoped restore handed the cursor back to every
			// local player in splitscreen -- and handed it back at all in situations where
			// the engine had deliberately taken it, such as the death and gameover screens.
			// gui_mode covers an open inventory; isLocalPlayerAlive covers the rest.
			const int owner = keyboardPlayer();
			for ( int c = 0; c < MAXPLAYERS; ++c )
			{
				if ( players[c] && players[c]->isLocalPlayer()
					&& ( owner < 0 || c == owner )
					&& players[c]->gui_mode == GUI_MODE_NONE
					&& players[c]->isLocalPlayerAlive() )
				{
					players[c]->shootmode = true;
				}
			}
			s_heldCursor = false;
		}
		if ( wantCursor )
		{
			rightClickSamButtons();
		}
	}
	if ( s_droppedOn && !mousestatus[SDL_BUTTON_LEFT] ) { s_droppedOn = false; }
	SAMWindows::step();
	SAMPick::step();

	// Repaint anything a script changed while we were inside its own event handler. Doing it
	// here rather than there is what keeps the engine's widget processing off our backs.
	if ( !s_dirty.empty() )
	{
		for ( const std::string& k : s_dirty )
		{
			auto it = s_panels.find(k);
			if ( it == s_panels.end() ) { continue; }   // closed since
			const Panel& dp = it->second;
			// The rebuild below destroys every widget on the panel, including a text box
			// the player is halfway through typing into. Carry the live text and the
			// keyboard focus across, or a script that updates one label wipes the
			// player's input and hands their keystrokes back to the game's bindings.
			struct LiveInput { std::string name; std::string text; bool active; };
			std::vector<LiveInput> live;
			if ( Frame* f = frameOf(dp) )
			{
				for ( const UiWidget& w : dp.widgets )
				{
					if ( w.kind != UiWidget::INPUT ) { continue; }
					const std::string wn = widgetName(dp.ns, dp.id, w.id);
					if ( Field* fld = f->findField(wn.c_str()) )
					{
						live.push_back({ wn, fld->getText() ? fld->getText() : "", fld->isActivated() });
					}
				}
			}
			removeFrames(dp);
			if ( Frame* nf = paintPanel(dp) )
			{
				for ( const LiveInput& li : live )
				{
					if ( Field* fld = nf->findField(li.name.c_str()) )
					{
						fld->setText(li.text.c_str());
						if ( li.active ) { fld->activate(); }
					}
				}
			}
		}
		s_dirty.clear();
	}

	// A floor change deletes the engine's whole widget tree, and every panel is put back exactly as the
	// script left it -- same reasoning as SAMHud::ensure. Attached ones follow their windows.
	bool attached = false;
	for ( const auto& kv : s_panels )
	{
		const Panel& p = kv.second;
		Frame* f = frameOf(p);
		if ( !f ) { f = paintPanel(p); }
		else if ( p.window >= 0 ) { placeAttached(p, f); }
		attached |= p.window >= 0 && f && !f->isDisabled();
	}
	if ( attached && !s_heldCursor ) { rightClickSamButtons(); }   // a modal panel's were looked at above

	usePad();

	// After the panels, which would lie over the box.
	const bool clicks = s_heldCursor || attached;
	if ( clicks || s_tipShown ) { showItemTip(root(clicks), clicks); }
	if ( clicks || s_buttonTip ) { showButtonTip(); }
#endif
}

bool SAMUi::modalActive()
{
#ifdef SAM_UI_HAVE_ENGINE
	if ( s_panels.empty() ) { return false; }
	if ( intro ) { return false; }   // never hold the cursor over a menu
	for ( const auto& kv : s_panels ) { if ( kv.second.modal ) { return true; } }
#endif
	return false;
}

bool SAMUi::takeEscape(int player)
{
#ifndef SAM_UI_HAVE_ENGINE
	(void)player;
	return false;
#else
	if ( s_panels.empty() ) { return false; }   // the vanilla path: one test
	if ( intro || player != keyboardPlayer() ) { return false; }
	return cancelModal();
#endif
}

int SAMUi::count() { return (int)s_panels.size(); }
