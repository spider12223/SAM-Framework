/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_world_images.hpp
	Desc: a mod's own pictures and shapes IN the world: a warning on the floor, a bullet, a
	      shadow under a creature, a slash, a sign standing in a room.

	A picture is a texture on a flat square, drawn after the world and its creatures. It is not an
	entity: nothing can hit it, it costs no entity slot and no per-tick message. It moves, grows,
	spins, fades, fills up and dies by itself on every machine, from the numbers it was made with,
	so online only its making and its clearing are sent.

	The shapes (shape:circle, ring, cone, line, square) are drawn by code at 32 pixels a tile with a
	hard edge, and `fill` makes the inside grow from nothing to full in that many seconds: the
	"get out of here" warning that 2D action games use, in one call.

	Game build only.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>

#include "sam_value.hpp"

struct view_t;

namespace SAMWorldImages
{
	// The same id again replaces the picture. `player`: whose screen, -1 for everybody on this machine.
	bool set(const std::string& ns, const std::string& id, const std::string& image, double x, double y,
		const SamValue& opts, int player, std::string& why);
	// An empty id clears every picture of the mod. Returns how many there were.
	int remove(const std::string& ns, const std::string& id, int player);

	bool any();
	void drawWalls(const view_t* camera, int player);   // draw.cpp, before the creatures: the inside of walls in a flat view
	void draw(const view_t* camera, int player);   // draw.cpp, at the end of the creatures' pass
	void clear();
	void dropTextures();                           // the window's graphics were rebuilt
}
