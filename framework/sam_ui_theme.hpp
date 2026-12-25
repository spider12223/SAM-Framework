/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_ui_theme.hpp
	Desc: the game's own interface pictures, swapped or repainted by a script
	      (sam_set_ui_image, sam_set_ui_color).

	Everything Barony draws in its interface asks Image::get for a picture by path, so that one
	lookup is the hook: while a mod has a rule for the path, the lookup is answered with the mod's
	picture, or with the game's own picture under a name that ends in "|RRGGBBAA", which
	Image::Image loads and repaints once. After that it is an ordinary cached picture: nothing is
	recoloured per frame.

	A target is a path ("images/ui/HUD/hotbar/HUD_Quickbar_Slot_Box_02.png") or the start of one
	followed by * ("images/ui/HUD/hotbar/" and a star). The exact path beats a star, and the
	longest star beats a shorter one.

	This machine's screen only. No-op without a mod: active() is one bool, false until a rule exists.

	Main thread only, like Image::get. Game build only (GAME_SOURCES).

-------------------------------------------------------------------------------*/

#pragma once

#include <cstddef>
#include <cstdint>
#include <string>

struct SDL_Surface;

namespace SAMUiTheme
{
	// `picture` as SAMImages::resolve returned it; "" takes the rule away. False with `why` for a
	// target the game has no picture for.
	bool setImage(const std::string& target, const std::string& picture, std::string& why);
	// 0xRRGGBBAA, AA the strength; on = false takes the rule away.
	bool setColor(const std::string& target, bool on, std::uint32_t rgba, std::string& why);
	void clear();   // mods are being loaded or unloaded

	bool active();
	struct Swap { std::string from, to; std::size_t hash = 0; };
	// Image::get: what to draw instead of `name`; nullptr for the game's own picture.
	const Swap* find(std::size_t hash, const char* name);

	// Image::Image: takes "|RRGGBBAA" off a path. False when there is none.
	bool splitPaint(std::string& path, std::uint32_t& rgba);
	// The colour on a 32-bit RGBA surface. A pixel keeps its brightness and its transparency, so
	// white becomes the colour itself and black stays black.
	void paint(SDL_Surface* surf, std::uint32_t rgba);
}
