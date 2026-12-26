/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_windows.hpp
	Desc: the game's own windows by name: which are open, where they are, and
	      opening one from a script (sam_open_window, sam_is_window_open,
	      sam_ui_attach, ui.on_window_open, ui.on_window_close).

	Everything here is about ONE machine's screen, except isOpen() and
	reported(): a joiner's game says which windows it has open together with its
	panels (sam_ui.cpp), and the host answers and fires the events from that.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

class Frame;

namespace SAMWindows
{
	int find(const std::string& name);   // -1: no such window
	std::string names();                 // for a refusal: "inventory, character, ..."

	// The window's own frame while the player at THIS machine sees it, else nullptr.
	Frame* frame(int player, int window);
	// It is drawn inside the inventory's frame, so what is attached to it has to be there too, or it
	// would cover the item box and the item being dragged.
	bool inInventory(int window);

	// One bit for each window that opens and closes (the bars and the hotbar are always there).
	std::uint32_t openHere(int player);
	bool isOpen(int player, int window);
	// Host: what a joiner's game says is open; fires the events for what changed.
	void reported(int player, std::uint32_t open);
	void forget(int player);   // that player left or joined: nothing is open, and no events for it

	// "" closes everything. False with `why` for a window only the game can open (a chest, a shop).
	bool open(int player, const std::string& name, std::string& why);

	// Once a frame: the events for the players at this machine. Free without scripts.
	void step();
}
