/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_view.hpp
	Desc: how a player's picture of the world is made and steered: a flat (2D) view, big
	      pixels, the field of view, the least light there is, walking and aiming on the
	      screen instead of from the eyes, the pointer, and which of the game's own HUD parts
	      are drawn.

	Everything here is per player and off until a script asks for it. Every engine hook starts
	with any(), one test of a bool that is false in a game without mods.

	THE FLAT VIEW. No perspective: every tile is the same size wherever it is on the screen. The
	camera looks straight down and the picture is SHEARED, so height goes up the screen: a thing
	h high is drawn h*tilt further up. tilt 1 shows the walls of a room at their full height
	(the look of a 2D adventure), tilt 0 is a plan from above. The floor itself is never
	squashed, so a tile is a square at any tilt, and the point under the pointer is exact.
	`turn` turns the picture: a quarter of a circle by 45 degrees is the isometric look.
	Tops of walls are not in the game's level mesh, so the space inside a wall stays black unless
	`walls` and `edges` give it a colour and a line where it meets the floor.

	WHERE IT IS CENTRED. On the player, or on sam_set_camera_position's x and y if a script put
	the camera somewhere (a fixed screen, a room). `lead` slides it toward the pointer.

	BIG PIXELS. The world is drawn into a small picture and enlarged by a whole number, so names,
	bars and numbers drawn by the HUD stay sharp. The size is given for a 720 line screen and
	scaled, so a mod looks the same on every monitor. The small picture is a little larger than
	needed and the enlarged one is shifted by the part of a pixel the camera moved, which is what
	keeps a slow walk smooth instead of making everything jump a big pixel at a time.

	THE POINTER lives on the player's own machine and is reported to the host, so a script asks
	for it the same way for everybody.

	OP -- InputFirst+2, client -> host: [f64 x][f64 y][f64 angle][u32 uid][u8 flags: bit0 aims].

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

#include "sam_value.hpp"

class Entity;
struct view_t;

namespace SAMView
{
	// ---- the script side. False with the reason in `why`.
	bool setFlat(int player, const SamValue& opts, std::string& why);          // nil or false: off
	bool setPixelSize(int player, double size, std::string& why);              // 1 or less: off
	bool setFov(int player, double degrees, std::string& why);                 // 0: the player's own setting
	bool setAmbient(int player, bool on, std::uint32_t rrggbbaa, std::string& why);
	bool setControls(int player, const SamValue& opts, const std::string& ns, std::string& why);   // nil: the game's own
	bool setHud(const std::string& part, bool on, int player, std::string& why);

	SamValue pointer(int player);                                              // nil when there is none
	SamValue toScreen(int player, double x, double y, double height);          // nil without a camera here
	SamValue room(double x, double y, int most);                               // nil inside a wall

	// ---- the engine side
	bool any();

	// game.cpp, once per rendered picture and player. True when the view is flat: the camera has
	// been put in place and the shake is in the picture, so the engine must not turn the camera.
	bool place(int player, view_t& camera, double shakeX, double shakeY);
	bool isFlat(const view_t* camera);
	unsigned int fov(int player, unsigned int own);

	// opengl.cpp
	// Only when isFlat. `window`: for turning places into window points; otherwise for the picture that is drawn.
	void projection(const view_t* camera, float* m16, bool window);
	bool canvas(const view_t* camera, int* w, int* h);                         // the size to draw the world at; true: big pixels
	void spread(const view_t* camera, int* x, int* y, int* w, int* h);         // where that picture goes on the screen (GL, from the bottom)
	bool ambient(int player, float rgb[3]);
	bool lieDown(const view_t* camera);                                        // pictures that face the camera lie on their back

	// draw.cpp
	bool offScreen(const view_t* camera, double x, double y);                  // tiles; only when flat
	int seesFrom(const view_t* camera, double* x, double* y);                  // 0 not flat, 1 from here, 2 see everything
	bool walls(const view_t* camera, std::uint32_t& fill, std::uint32_t& edges);   // 0xRRGGBBAA; false: nothing to draw
	int fade(const view_t* camera, Entity* entity, int full);                  // how solid a thing in front of the player is drawn
	void drawOutlines(view_t* camera);

	// sound.cpp: where this player's ears are (tiles, height the way the engine wants it)
	bool ears(int player, double* x, double* y, double* z);

	// the player's own machine
	void mouseMoved(double xrel, double yrel);
	bool aims(int player);                                                     // the mouse moves a pointer, not the head
	void aim(Entity* my, int player);
	bool walks(int player);
	void walk(int player, double yaw, bool confused, float& x_force, float& y_force);
	bool pointing(int player);
	double pointerDistance(int player, double x, double y);                    // world units from the pointer to a thing
	bool pointerOnHud(int player, int* x, int* y);                             // HUD pixels inside this player's part

	void hideHud(int player);                                                  // after the HUD was updated
	bool hudHidden(int player, const char* part);
	void drawPointers();

	void clear();
}
