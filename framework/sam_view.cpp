/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_view.cpp
	Desc: the flat view, big pixels, the pointer and the HUD parts. See sam_view.hpp.

	THREE SPACES. "Units" are the renderer's: a tile is 32 of them and the floor lies at height
	-16; heights here are counted from the floor. "Eye" is units turned the way the picture is
	turned: ex to the right of the screen, ey up it. "Points" are the window's own pixels.

-------------------------------------------------------------------------------*/

#include "sam_view.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "sam_camera.hpp"
#include "sam_images.hpp"
#include "sam_logger.hpp"
#include "sam_net.hpp"

#include "main.hpp"        // umbrella
#include "game.hpp"        // cameras[], intro, gamePaused
#include "draw.hpp"        // view_t
#include "stat.hpp"
#include "entity.hpp"
#include "player.hpp"
#include "input.hpp"
#include "collision.hpp"   // lineTrace, hit
#include "net.hpp"
#include "menu.hpp"        // nohud
#include "interface/interface.hpp"
#include "ui/Frame.hpp"
#include "ui/Image.hpp"
#include "ui/GameUI.hpp"

namespace SAMView
{
namespace
{
	constexpr std::uint8_t OP_POINTER = (std::uint8_t)(SAMNet::Op::InputFirst + 2);   // client -> host

	constexpr double TILE = 32.0;             // units
	constexpr double EYE_UP = 240.0;          // where the flat camera hangs, in the renderer's height
	constexpr double FLOOR_UP = -16.0;
	constexpr double TORSO = 12.0;            // aiming goes through the middle of a body, not its feet

	enum Aim { AIM_FACING = 0, AIM_POINTER = 1, AIM_MOVE = 2 };

	struct View
	{
		// what the script asked for
		bool flat = false;
		double tiles = 20.0, tilt = 1.0, turn = 0.0, lead = 0.0, smooth = 0.0;
		bool seeThrough = true, sight = true;
		std::uint32_t walls = 0, edges = 0;   // 0xRRGGBBAA; no alpha = not drawn
		std::uint32_t outline = 0, outlineSelf = 0;
		double pixel = 0.0;                   // for a 720 line screen; 0 = off
		double fov = 0.0;
		bool amb = false;
		float ambient[3] = { 0.f, 0.f, 0.f };

		// worked out for this picture by place()
		bool placed = false;
		double ex = 0.0, ey = 0.0;            // the middle of the screen, eye units
		double unitsPerPixel = 1.0;           // of the drawn picture
		int scale = 1;                        // window points per drawn pixel
		double restX = 0.0, restY = 0.0;      // the part of a drawn pixel the middle is off by
		bool settled = false;                 // sx, sy hold a followed position
		double sx = 0.0, sy = 0.0;            // units, smoothed
		Uint32 last = 0;
	};

	struct Controls
	{
		bool on = false;
		bool screenWalk = false;
		int aim = AIM_FACING;
		std::string picture;                  // "" = the player's own crosshair, "none" = nothing
		double pictureSize = 0.0;             // HUD pixels; 0 = the picture's own
		double reach = 5.0;                   // tiles a stick pushes the pointer out
	};

	struct Remote
	{
		bool known = false;
		double x = 0.0, y = 0.0, angle = 0.0;
		std::uint32_t uid = 0;
	};

	const char* const PARTS[] = { "hp", "mp", "xp", "hotbar", "minimap", "allies", "effects", "enemy_bar",
		"prompts", "level_up", "timer", "crosshair", "log" };
	constexpr int NUM_PARTS = (int)(sizeof(PARTS) / sizeof(PARTS[0]));

	View s_view[MAXPLAYERS];
	Controls s_ctl[MAXPLAYERS];
	Remote s_remote[MAXPLAYERS];
	double s_ptrX[MAXPLAYERS] = { 0.0 }, s_ptrY[MAXPLAYERS] = { 0.0 };   // points from the middle of the player's part, y down
	bool s_hidden[MAXPLAYERS][NUM_PARTS] = { { false } };
	bool s_anyHidden = false;
	bool s_any = false;

	void refresh()
	{
		s_any = false; s_anyHidden = false;
		for ( int p = 0; p < MAXPLAYERS; ++p )
		{
			const View& v = s_view[p];
			if ( v.flat || v.pixel > 0.0 || v.fov > 0.0 || v.amb || s_ctl[p].on ) { s_any = true; }
			for ( bool h : s_hidden[p] ) { if ( h ) { s_any = s_anyHidden = true; } }
		}
	}

	bool here(int player, std::string& why)
	{
		if ( player < 0 || player >= MAXPLAYERS || !players[player] ) { why = std::to_string(player) + " is not a player slot"; return false; }
		if ( !players[player]->isLocalPlayer() ) { why = "player " + std::to_string(player) + " does not play on this machine"; return false; }
		return true;
	}

	bool number(const SamValue& opts, const char* key, double lo, double hi, double& out, std::string& why)
	{
		if ( opts.wrongType(key, SamValue::Type::Num) ) { why = std::string(key) + " must be a number"; return false; }
		const double v = opts.real(key, out);
		if ( !std::isfinite(v) || v < lo || v > hi )
		{
			char range[64];
			snprintf(range, sizeof(range), " must be from %g to %g", lo, hi);
			why = key + std::string(range);
			return false;
		}
		out = v;
		return true;
	}

	int indexOf(const view_t* camera)
	{
		for ( int p = 0; p < MAXPLAYERS; ++p ) { if ( camera == &cameras[p] ) { return p; } }
		return -1;
	}

	const View* flatOf(const view_t* camera)
	{
		if ( !s_any ) { return nullptr; }
		const int p = indexOf(camera);
		return ( p >= 0 && s_view[p].flat && s_view[p].placed && !intro ) ? &s_view[p] : nullptr;
	}

	Entity* bodyOf(int player)
	{
		if ( player < 0 || player >= MAXPLAYERS || !players[player] ) { return nullptr; }
		return Player::getPlayerInteractEntity(player);   // the body, or the ghost of a dead player
	}

	int bigPixel(const View& v) { return v.pixel > 0.0 ? std::max(1, (int)std::lround(v.pixel * yres / 720.0)) : 1; }

	// The picture's own right and up on the floor.
	void axes(double ang, double& rx, double& ry, double& ux, double& uy)
	{
		rx = -std::sin(ang); ry = std::cos(ang);
		ux = std::cos(ang);  uy = std::sin(ang);
	}

	double pointsPerUnit(const View& v) { return v.scale / v.unitsPerPixel; }

	// Points from the middle of a player's part of the window -> the floor (units), on the plane `up`
	// units above it. False when the view looks at the sky there.
	bool floorAt(int player, double dx, double dy, double up, double& x, double& y)
	{
		const view_t& cam = cameras[player];
		const View& v = s_view[player];
		double rx, ry, ux, uy;
		if ( v.flat && v.placed )
		{
			axes(3.0 * PI / 2.0 + v.turn, rx, ry, ux, uy);
			const double k = pointsPerUnit(v);
			const double ex = v.ex + dx / k, ey = v.ey - dy / k - v.tilt * up;
			x = rx * ex + ux * ey; y = ry * ex + uy * ey;
			return true;
		}
		axes(cam.ang, rx, ry, ux, uy);
		const double tall = std::tan(fov(player, ::fov) * PI / 360.0);
		const double wide = tall * cam.winw / std::max(1, cam.winh);
		const double nx = dx / std::max(1.0, cam.winw * 0.5) * wide, ny = -dy / std::max(1.0, cam.winh * 0.5) * tall;
		const double cv = std::cos(cam.vang), sv = std::sin(cam.vang);
		const double fwd = cv + ny * sv, down = sv - ny * cv;
		const double high = -cam.z - FLOOR_UP - up;
		if ( down < 0.01 || high <= 0.0 ) { return false; }
		const double t = high / down;
		x = cam.x * TILE + (ux * fwd + rx * nx) * t;
		y = cam.y * TILE + (uy * fwd + ry * nx) * t;
		return true;
	}

	// A place in the world -> points in the window (y down).
	bool pointsAt(int player, double x, double y, double up, double& px, double& py)
	{
		const view_t& cam = cameras[player];
		const View& v = s_view[player];
		const double midX = cam.winx + cam.winw * 0.5, midY = cam.winy + cam.winh * 0.5;
		double rx, ry, ux, uy;
		if ( v.flat && v.placed )
		{
			axes(3.0 * PI / 2.0 + v.turn, rx, ry, ux, uy);
			const double k = pointsPerUnit(v);
			px = midX + (rx * x + ry * y - v.ex) * k;
			py = midY - (ux * x + uy * y - v.ey + v.tilt * up) * k;
			return true;
		}
		axes(cam.ang, rx, ry, ux, uy);
		const double dx = x - cam.x * TILE, dy = y - cam.y * TILE, dh = up + FLOOR_UP + cam.z;
		const double flat = ux * dx + uy * dy, side = rx * dx + ry * dy;
		const double cv = std::cos(cam.vang), sv = std::sin(cam.vang);
		const double deep = flat * cv - dh * sv;
		if ( deep < 1.0 ) { return false; }
		const double tall = std::tan(fov(player, ::fov) * PI / 360.0);
		px = midX + side / (deep * tall) * cam.winh * 0.5;
		py = midY - (flat * sv + dh * cv) / (deep * tall) * cam.winh * 0.5;
		return true;
	}

	bool steering(int player)   // the pointer moves only while the player plays, not in a window or a pause
	{
		return players[player]->shootmode && !gamePaused && !intro && !players[player]->usingCommand()
			&& players[player]->bControlEnabled;
	}

	// What the player pushes: right and up on the screen, at most 1 long.
	void push(int player, double& right, double& up)
	{
		right = up = 0.0;
		if ( inputs.hasController(player) )
		{
			right = inputs.getController(player)->getLeftXPercent(player);
			up = inputs.getController(player)->getLeftYPercent(player);
		}
		else
		{
			const Input& in = Input::inputs[player];
			right = (double)in.binary("Move Right") - (double)in.binary("Move Left");
			up = (double)in.binary("Move Forward") - (double)in.binary("Move Backward");
		}
		const double len = std::sqrt(right * right + up * up);
		if ( len > 1.0 ) { right /= len; up /= len; }
	}

	double turnOf(int player) { return s_view[player].flat ? 3.0 * PI / 2.0 + s_view[player].turn : cameras[player].ang; }

	// The body under a point of the floor, as it is drawn: a creature stands up the screen from its feet.
	Entity* creatureAt(int player, double x, double y)
	{
		const View& v = s_view[player];
		double rx, ry, ux, uy;
		axes(turnOf(player), rx, ry, ux, uy);
		const double tall = ( v.flat ? v.tilt : 0.6 ) * 28.0;
		Entity* best = nullptr;
		double bestAway = 1e9;
		for ( node_t* node = map.creatures->first; node; node = node->next )
		{
			Entity* e = (Entity*)node->element;
			if ( !e || e == players[player]->entity || e->flags[INVISIBLE] ) { continue; }
			const double dx = x - e->x * 2.0, dy = y - e->y * 2.0;
			const double side = rx * dx + ry * dy, up = ux * dx + uy * dy;
			const double wide = std::max(10.0, e->sizex * 2.0 + 4.0);
			if ( std::fabs(side) > wide || up < -10.0 || up > tall + 4.0 ) { continue; }
			const double away = std::fabs(side) + std::fabs(up - tall * 0.4) * 0.5;
			if ( away < bestAway ) { bestAway = away; best = e; }
		}
		return best;
	}

	bool pointerOf(int player, Remote& out)
	{
		Entity* body = bodyOf(player);
		if ( !players[player]->isLocalPlayer() && s_remote[player].known ) { out = s_remote[player]; return true; }
		if ( players[player]->isLocalPlayer() && s_ctl[player].on && s_ctl[player].aim == AIM_POINTER )
		{
			double x, y, tx, ty;
			if ( !floorAt(player, s_ptrX[player], s_ptrY[player], 0.0, x, y) ) { return false; }
			out.x = x / TILE; out.y = y / TILE;
			if ( Entity* e = creatureAt(player, x, y) ) { out.uid = e->getUID(); }
			out.angle = body ? body->yaw : 0.0;
			if ( body && floorAt(player, s_ptrX[player], s_ptrY[player], TORSO, tx, ty) )
			{
				out.angle = std::atan2(ty - body->y * 2.0, tx - body->x * 2.0);
			}
		}
		else
		{
			// from the eyes: the first wall or thing ahead, or the floor if they look down at it
			if ( !body ) { return false; }
			const auto before = hit;
			double range = lineTrace(body, body->x, body->y, body->yaw, 1024, 0, false) / 16.0;
			Entity* e = hit.entity;
			hit = before;
			if ( body->pitch > 0.02 )
			{
				const double floor = 0.64 / std::tan(body->pitch);
				if ( floor < range ) { range = floor; e = nullptr; }
			}
			out.x = body->x / 16.0 + std::cos(body->yaw) * range;
			out.y = body->y / 16.0 + std::sin(body->yaw) * range;
			out.angle = body->yaw;
			out.uid = e ? e->getUID() : 0;
		}
		out.angle = std::fmod(out.angle, 2.0 * PI);
		if ( out.angle < 0.0 ) { out.angle += 2.0 * PI; }
		out.known = true;
		return true;
	}

	// ---- online: the host hears where a client points

	void onPointer(int from, const std::string& body)
	{
		if ( from <= 0 || from >= MAXPLAYERS ) { return; }
		SAMNet::Reader r(body);
		Remote v;
		v.x = r.f64(); v.y = r.f64(); v.angle = r.f64(); v.uid = r.u32();
		v.known = ( r.u8() & 1 ) != 0;
		if ( !r.ok || !std::isfinite(v.x) || !std::isfinite(v.y) || !std::isfinite(v.angle) ) { return; }
		s_remote[from] = v;
	}

	Remote s_sent;
	void tellHost()
	{
		if ( multiplayer != CLIENT || !s_any || ticks % 2 ) { return; }
		if ( clientnum < 0 || clientnum >= MAXPLAYERS || !players[clientnum] ) { return; }
		Remote now;
		const bool points = s_ctl[clientnum].on && s_ctl[clientnum].aim == AIM_POINTER && pointerOf(clientnum, now);
		if ( !points ) { now = Remote(); }
		if ( now.known == s_sent.known && now.uid == s_sent.uid && std::fabs(now.x - s_sent.x) < 0.03
			&& std::fabs(now.y - s_sent.y) < 0.03 && std::fabs(now.angle - s_sent.angle) < 0.01 ) { return; }
		SAMNet::Writer w;
		w.f64(now.x); w.f64(now.y); w.f64(now.angle); w.u32(now.uid); w.u8(now.known ? 1 : 0);
		if ( SAMNet::sendToHost(OP_POINTER, w.buf) ) { s_sent = now; }
	}

	struct Hooks { Hooks() { SAMNet::onHostOp(OP_POINTER, &onPointer); } } s_hooks;
	SAMNet::TickHook s_tick(&tellHost);
	SAMNet::ClearHook s_clear(&SAMView::clear);
}

bool any() { return s_any; }

// ------------------------------------------------------------------------------ the script side

bool setFlat(int player, const SamValue& opts, std::string& why)
{
	if ( !here(player, why) ) { return false; }
	View& v = s_view[player];
	if ( opts.isNil() || (opts.type == SamValue::Type::Bool && !opts.b) )
	{
		v.flat = v.placed = v.settled = false;
		refresh();
		return true;
	}
	if ( opts.type != SamValue::Type::Bool && !opts.isMap() ) { why = "the options must be a table, or false"; return false; }
	if ( !opts.onlyKeys({ "tiles", "tilt", "turn", "lead", "smooth", "see_through", "sight", "walls", "edges", "outline", "outline_self" }, why) ) { return false; }
	// A call names what it changes: a script can turn the picture without repeating the rest.
	View next = v.flat ? v : View();
	next.pixel = v.pixel; next.fov = v.fov; next.amb = v.amb;
	std::copy(v.ambient, v.ambient + 3, next.ambient);
	if ( !number(opts, "tiles", 4.0, 80.0, next.tiles, why) || !number(opts, "tilt", 0.0, 1.5, next.tilt, why)
		|| !number(opts, "turn", -100.0, 100.0, next.turn, why) || !number(opts, "lead", 0.0, 1.0, next.lead, why)
		|| !number(opts, "smooth", 0.0, 5.0, next.smooth, why) ) { return false; }
	for ( auto& c : { std::make_pair("walls", &next.walls), std::make_pair("edges", &next.edges),
		std::make_pair("outline", &next.outline), std::make_pair("outline_self", &next.outlineSelf) } )
	{
		if ( opts.wrongType(c.first, SamValue::Type::Num) ) { why = std::string(c.first) + " must be a color, 0xRRGGBBAA"; return false; }
		*c.second = (std::uint32_t)opts.whole(c.first, *c.second);
	}
	for ( const char* k : { "see_through", "sight" } ) { if ( opts.wrongType(k, SamValue::Type::Bool) ) { why = std::string(k) + " must be true or false"; return false; } }
	next.seeThrough = opts.flag("see_through", next.seeThrough);
	next.sight = opts.flag("sight", next.sight);
	next.flat = true;
	v = next;
	refresh();
	return true;
}

bool setPixelSize(int player, double size, std::string& why)
{
	if ( !here(player, why) ) { return false; }
	if ( !std::isfinite(size) || size < 0.0 || size > 32.0 ) { why = "size must be from 1 (off) to 32"; return false; }
	s_view[player].pixel = size > 1.0 ? size : 0.0;
	refresh();
	return true;
}

bool setFov(int player, double degrees, std::string& why)
{
	if ( !here(player, why) ) { return false; }
	if ( degrees != 0.0 && !(degrees >= 5.0 && degrees <= 150.0) ) { why = "degrees must be from 5 to 150"; return false; }
	s_view[player].fov = degrees;
	refresh();
	return true;
}

bool setAmbient(int player, bool on, std::uint32_t rrggbbaa, std::string& why)
{
	if ( !here(player, why) ) { return false; }
	View& v = s_view[player];
	v.amb = on;
	for ( int i = 0; i < 3; ++i ) { v.ambient[i] = ((rrggbbaa >> (24 - 8 * i)) & 0xff) / 255.f; }
	refresh();
	return true;
}

bool setControls(int player, const SamValue& opts, const std::string& ns, std::string& why)
{
	if ( !here(player, why) ) { return false; }
	if ( opts.isNil() || (opts.type == SamValue::Type::Bool && !opts.b) ) { s_ctl[player] = Controls(); refresh(); return true; }
	if ( !opts.isMap() ) { why = "the options must be a table, or nil"; return false; }
	if ( !opts.onlyKeys({ "move", "aim", "pointer", "pointer_size", "reach" }, why) ) { return false; }
	for ( const char* k : { "move", "aim" } ) { if ( opts.wrongType(k, SamValue::Type::Str) ) { why = std::string(k) + " must be a text"; return false; } }
	Controls next = s_ctl[player];
	const std::string move = opts.str("move", next.screenWalk ? "screen" : "facing");
	if ( move != "screen" && move != "facing" ) { why = "move is \"facing\" or \"screen\", not \"" + move + "\""; return false; }
	next.screenWalk = move == "screen";
	static const char* const AIMS[] = { "facing", "pointer", "move" };
	const std::string aim = opts.str("aim", AIMS[next.aim]);
	int which = -1;
	for ( int i = 0; i < 3; ++i ) { if ( aim == AIMS[i] ) { which = i; } }
	if ( which < 0 ) { why = "aim is \"facing\", \"pointer\" or \"move\", not \"" + aim + "\""; return false; }
	if ( !number(opts, "reach", 0.5, 30.0, next.reach, why) || !number(opts, "pointer_size", 0.0, 256.0, next.pictureSize, why) ) { return false; }
	if ( const SamValue* picture = opts.get("pointer") )
	{
		if ( picture->type != SamValue::Type::Str ) { why = "pointer must be a picture's name, or \"none\""; return false; }
		if ( picture->s.empty() || picture->s == "none" ) { next.picture = picture->s; }
		else
		{
			next.picture = SAMImages::resolve(ns, picture->s);
			if ( next.picture.empty() ) { why = "there is no picture \"" + picture->s + "\""; return false; }
		}
	}
	if ( which == AIM_POINTER && next.aim != AIM_POINTER ) { s_ptrX[player] = 0.0; s_ptrY[player] = -yres * 0.12; }   // above the head, so it is seen
	next.aim = which;
	next.on = next.screenWalk || next.aim != AIM_FACING;
	s_ctl[player] = next;
	refresh();
	return true;
}

bool setHud(const std::string& part, bool on, int player, std::string& why)
{
	int from = 0, to = NUM_PARTS;
	if ( part != "all" )
	{
		for ( from = 0; from < NUM_PARTS && part != PARTS[from]; ++from ) {}
		if ( from == NUM_PARTS )
		{
			why = "there is no part \"" + part + "\". The parts are: all";
			for ( const char* p : PARTS ) { why += std::string(", ") + p; }
			return false;
		}
		to = from + 1;
	}
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( player >= 0 && p != player ) { continue; }
		for ( int i = from; i < to; ++i ) { s_hidden[p][i] = !on; }
	}
	refresh();
	return true;
}

SamValue pointer(int player)
{
	Remote r;
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || !pointerOf(player, r) ) { return SamValue(); }
	SamValue v;
	v.set("x", SamValue::number(r.x)).set("y", SamValue::number(r.y)).set("angle", SamValue::number(r.angle));
	if ( r.uid && uidToEntity((Sint32)r.uid) ) { v.set("uid", SamValue::integer(r.uid)); }
	int hx = 0, hy = 0;
	if ( players[player]->isLocalPlayer() && pointerOnHud(player, &hx, &hy) )
	{
		v.set("screen_x", SamValue::integer(hx)).set("screen_y", SamValue::integer(hy));
	}
	return v;
}

SamValue toScreen(int player, double x, double y, double height)
{
	std::string why;
	double px = 0.0, py = 0.0;
	if ( !here(player, why) || !std::isfinite(x + y + height) ) { return SamValue(); }
	const view_t& cam = cameras[player];
	SamValue v;
	const bool ahead = pointsAt(player, x * TILE, y * TILE, height * TILE, px, py);
	const bool seen = ahead && px >= cam.winx && py >= cam.winy && px < cam.winx + cam.winw && py < cam.winy + cam.winh;
	v.set("x", SamValue::number(px * Frame::virtualScreenX / std::max(1, xres)));
	v.set("y", SamValue::number(py * Frame::virtualScreenY / std::max(1, yres)));
	v.set("on_screen", SamValue::boolean(seen));
	if ( !ahead ) { v.set("behind", SamValue::boolean(true)); }
	return v;
}

SamValue room(double x, double y, int most)
{
	const int w = map.width, h = map.height;
	const int sx = (int)std::floor(x), sy = (int)std::floor(y);
	auto wall = [&](int tx, int ty) {
		return tx < 0 || ty < 0 || tx >= w || ty >= h || map.tiles[OBSTACLELAYER + ty * MAPLAYERS + tx * MAPLAYERS * h] != 0;
	};
	if ( !map.tiles || wall(sx, sy) ) { return SamValue(); }

	std::vector<std::pair<std::pair<int, int>, Entity*>> doors;
	for ( node_t* node = map.entities->first; node; node = node->next )
	{
		Entity* e = (Entity*)node->element;
		if ( e->behavior == &actDoor || e->behavior == &actIronDoor || e->behavior == &actGate )
		{
			doors.push_back({ { (int)(e->x / 16), (int)(e->y / 16) }, e });
		}
	}
	auto doorAt = [&](int tx, int ty) -> Entity* {
		for ( auto& d : doors ) { if ( d.first.first == tx && d.first.second == ty ) { return d.second; } }
		return nullptr;
	};
	auto narrow = [&](int tx, int ty) {
		return (wall(tx - 1, ty) && wall(tx + 1, ty)) || (wall(tx, ty - 1) && wall(tx, ty + 1));
	};
	if ( doorAt(sx, sy) || narrow(sx, sy) ) { return SamValue(); }   // between two rooms, in neither

	std::set<std::pair<int, int>> seen;
	std::vector<std::pair<int, int>> open;
	seen.insert({ sx, sy });
	open.push_back({ sx, sy });
	SamValue outDoors = SamValue::array(), outGaps = SamValue::array(), outFloor = SamValue::array();
	int x1 = sx, y1 = sy, x2 = sx, y2 = sy, tiles = 0;
	bool closed = true;
	auto spot = [](int tx, int ty) {
		SamValue v;
		v.set("x", SamValue::integer(tx)).set("y", SamValue::integer(ty));
		return v;
	};
	for ( std::size_t at = 0; at < open.size(); ++at )   // breadth first, so a cut-off room is round, not a snake
	{
		const int tx = open[at].first, ty = open[at].second;
		++tiles;
		x1 = std::min(x1, tx); x2 = std::max(x2, tx); y1 = std::min(y1, ty); y2 = std::max(y2, ty);
		const int floor = map.tiles[ty * MAPLAYERS + tx * MAPLAYERS * h];
		if ( floor > 0 && floor < (int)numtiles && !swimmingtiles[floor] && !lavatiles[floor] ) { outFloor.push(spot(tx, ty)); }
		if ( tiles >= most ) { closed = false; break; }
		static const int STEP[4][2] = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } };
		for ( const auto& s : STEP )
		{
			const int nx = tx + s[0], ny = ty + s[1];
			if ( wall(nx, ny) || !seen.insert({ nx, ny }).second ) { continue; }
			if ( Entity* door = doorAt(nx, ny) )
			{
				SamValue d = spot(nx, ny);
				d.set("uid", SamValue::integer(door->getUID())).set("open", SamValue::boolean(door->flags[PASSABLE]));
				outDoors.push(d);
			}
			else if ( narrow(nx, ny) ) { outGaps.push(spot(nx, ny)); }
			else { open.push_back({ nx, ny }); }
		}
	}
	SamValue v;
	v.set("x1", SamValue::integer(x1)).set("y1", SamValue::integer(y1)).set("x2", SamValue::integer(x2)).set("y2", SamValue::integer(y2));
	v.set("tiles", SamValue::integer(tiles)).set("closed", SamValue::boolean(closed));
	v.set("doors", outDoors).set("gaps", outGaps).set("floor", outFloor);
	return v;
}

// ------------------------------------------------------------------------------ the picture

unsigned int fov(int player, unsigned int own)
{
	return ( player >= 0 && player < MAXPLAYERS && s_view[player].fov > 0.0 ) ? (unsigned int)std::lround(s_view[player].fov) : own;
}

bool isFlat(const view_t* camera) { return flatOf(camera) != nullptr; }

bool place(int player, view_t& camera, double shakeX, double shakeY)
{
	View& v = s_view[player];
	if ( intro || !players[player] ) { v.placed = false; return false; }
	v.scale = bigPixel(v);
	if ( !v.flat ) { v.placed = false; return false; }

	// How much of the world a drawn pixel is. Close to a whole texel, make it one: the game's art
	// then keeps its own pixels instead of losing every seventh.
	v.unitsPerPixel = v.tiles * TILE * 9.0 / 16.0 * v.scale / std::max(1, yres);
	if ( v.scale > 1 )
	{
		for ( double whole : { 0.5, 1.0, 2.0 } )
		{
			if ( std::fabs(v.unitsPerPixel / whole - 1.0) < 0.2 ) { v.unitsPerPixel = whole; break; }
		}
	}

	double rx, ry, ux, uy;
	const double ang = 3.0 * PI / 2.0 + v.turn;
	axes(ang, rx, ry, ux, uy);
	double tx = camera.x * TILE, ty = camera.y * TILE;
	if ( !SAMCamera::fixed(player) )
	{
		if ( Entity* body = bodyOf(player) ) { tx = body->x * 2.0; ty = body->y * 2.0; }
	}
	if ( v.lead > 0.0 && s_ctl[player].aim == AIM_POINTER )
	{
		const double k = pointsPerUnit(v);
		const double a = s_ptrX[player] / k * v.lead, b = -s_ptrY[player] / k * v.lead;
		tx += rx * a + ux * b; ty += ry * a + uy * b;
	}
	const Uint32 now = SDL_GetTicks();
	const double gone = std::min(250u, now - v.last) / 1000.0;
	v.last = now;
	if ( v.smooth <= 0.0 || !v.settled || std::fabs(tx - v.sx) + std::fabs(ty - v.sy) > 10.0 * TILE ) { v.sx = tx; v.sy = ty; }
	else
	{
		const double part = 1.0 - std::exp(-gone / (v.smooth * 0.33));   // `smooth` seconds to be 95% there
		v.sx += (tx - v.sx) * part; v.sy += (ty - v.sy) * part;
	}
	v.settled = true;
	v.ex = rx * v.sx + ry * v.sy + shakeX * 120.0;
	v.ey = ux * v.sx + uy * v.sy + shakeY * 1.2;

	double ex = v.ex, ey = v.ey;
	v.restX = v.restY = 0.0;
	if ( v.scale > 1 )
	{
		ex = std::floor(v.ex / v.unitsPerPixel + 0.5) * v.unitsPerPixel;
		ey = std::floor(v.ey / v.unitsPerPixel + 0.5) * v.unitsPerPixel;
		v.restX = (v.ex - ex) / v.unitsPerPixel; v.restY = (v.ey - ey) / v.unitsPerPixel;
	}
	camera.x = (rx * ex + ux * ey) / TILE;
	camera.y = (ry * ex + uy * ey) / TILE;
	camera.z = -EYE_UP;
	camera.ang = ang;
	camera.vang = PI / 2.0;
	v.placed = true;
	return true;
}

bool canvas(const view_t* camera, int* w, int* h)
{
	if ( !s_any ) { return false; }
	const int p = indexOf(camera);
	if ( p < 0 || intro || s_view[p].pixel <= 0.0 || s_view[p].scale <= 1 ) { return false; }
	const View& v = s_view[p];
	const int more = v.flat ? 2 : 0;
	*w = (camera->winw + v.scale - 1) / v.scale + more;
	*h = (camera->winh + v.scale - 1) / v.scale + more;
	if ( v.flat ) { *w += *w & 1; *h += *h & 1; }   // even, so a drawn pixel looks at the middle of a texel, not at the seam of two
	return true;
}

void spread(const view_t* camera, int* x, int* y, int* w, int* h)
{
	int cw = camera->winw, ch = camera->winh;
	const int left = camera->winx, bottom = yres - camera->winh - camera->winy;
	if ( !canvas(camera, &cw, &ch) ) { *x = left; *y = bottom; *w = camera->winw; *h = camera->winh; return; }
	const View& v = s_view[indexOf(camera)];
	*w = cw * v.scale; *h = ch * v.scale;
	*x = left + (int)std::lround(camera->winw * 0.5 - (v.restX + cw * 0.5) * v.scale);
	*y = bottom + (int)std::lround(camera->winh * 0.5 - (v.restY + ch * 0.5) * v.scale);
}

void projection(const view_t* camera, float* m, bool window)
{
	const View* v = flatOf(camera);
	if ( !v ) { return; }
	int cw = camera->winw, ch = camera->winh;
	double hw = cw * 0.5 / pointsPerUnit(*v), hh = ch * 0.5 / pointsPerUnit(*v), offX = 0.0, offY = 0.0;
	if ( window ) { offX = v->restX * v->unitsPerPixel / hw; offY = v->restY * v->unitsPerPixel / hh; }
	else if ( canvas(camera, &cw, &ch) ) { hw = cw * v->unitsPerPixel * 0.5; hh = ch * v->unitsPerPixel * 0.5; }
	const double zn = 2.0, zf = 2000.0;
	std::fill(m, m + 16, 0.f);
	m[0] = (float)(1.0 / hw);
	m[5] = (float)(1.0 / hh);
	m[9] = (float)(v->tilt / hh);                                    // height goes up the screen
	m[10] = (float)(-2.0 / (zf - zn));
	m[12] = (float)-offX;
	m[13] = (float)(v->tilt * (EYE_UP - FLOOR_UP) / hh - offY);      // counted from the floor
	m[14] = (float)(-(zf + zn) / (zf - zn));
	m[15] = 1.f;
}

bool ambient(int player, float rgb[3])
{
	if ( !s_any || intro || player < 0 || player >= MAXPLAYERS || !s_view[player].amb ) { return false; }
	std::copy(s_view[player].ambient, s_view[player].ambient + 3, rgb);
	return true;
}

bool lieDown(const view_t* camera)
{
	const View* v = flatOf(camera);
	return v && v->tilt < 0.6;
}

bool offScreen(const view_t* camera, double x, double y)
{
	const View* v = flatOf(camera);
	if ( !v ) { return false; }
	double rx, ry, ux, uy;
	axes(camera->ang, rx, ry, ux, uy);
	const double k = pointsPerUnit(*v);
	const double dx = (x - camera->x) * TILE, dy = (y - camera->y) * TILE;
	return std::fabs(rx * dx + ry * dy) > camera->winw * 0.5 / k + 2.0 * TILE
		|| std::fabs(ux * dx + uy * dy) > camera->winh * 0.5 / k + 4.0 * TILE;   // tall things reach up into the picture
}

int seesFrom(const view_t* camera, double* x, double* y)
{
	const View* v = flatOf(camera);
	if ( !v ) { return 0; }
	Entity* body = bodyOf(indexOf(camera));
	if ( !body || !v->sight ) { return 2; }
	*x = body->x / 16.0; *y = body->y / 16.0;
	return 1;
}

bool walls(const view_t* camera, std::uint32_t& fill, std::uint32_t& edges)
{
	const View* v = flatOf(camera);
	if ( !v ) { return false; }
	fill = v->walls; edges = v->edges;
	return ( (fill | edges) & 0xff ) != 0;
}

// Every creature once more in one colour, a drawn pixel to each side. The camera looks straight down, so
// that moves nothing up or down: a wall still hides it, and the body is drawn over its middle.
void drawOutlines(view_t* camera)
{
	const View* v = flatOf(camera);
	if ( !v || !((v->outline | v->outlineSelf) & 0xff) ) { return; }
	Entity* self = bodyOf(indexOf(camera));
	double rx, ry, ux, uy;
	axes(camera->ang, rx, ry, ux, uy);
	const float px = (float)(v->unitsPerPixel * ( v->scale > 1 ? 1.0 : std::max(1.0, yres / 540.0) ));
	const float steps[4][2] = { { (float)rx, (float)ry }, { (float)-rx, (float)-ry }, { (float)ux, (float)uy }, { (float)-ux, (float)-uy } };
	for ( node_t* node = map.creatures->first; node; node = node->next )
	{
		Entity* body = (Entity*)node->element;
		const std::uint32_t color = body == self && (v->outlineSelf & 0xff) ? v->outlineSelf : v->outline;
		if ( !body || !(color & 0xff) || offScreen(camera, body->x / 16.0, body->y / 16.0) ) { continue; }
		auto draw = [&](Entity* part)
		{
			if ( !part || part->flags[INVISIBLE] || part->flags[SPRITE] || part->flags[OVERDRAW] || part->dithering[camera].value <= 0 ) { return; }
			SamInk ink;
			for ( int i = 0; i < 3; ++i ) { ink.rgb[i] = ((color >> (24 - 8 * i)) & 0xff) / 255.f; }
			for ( const auto& s : steps ) { ink.x = s[0] * px; ink.y = s[1] * px; samDrawInk(camera, part, ink); }
		};
		draw(body);
		for ( Entity* limb : body->bodyparts ) { draw(limb); }
	}
}

int fade(const view_t* camera, Entity* entity, int full)
{
	const View* v = flatOf(camera);
	if ( !v || !v->seeThrough || v->tilt < 0.3 || entity->flags[SPRITE] ) { return full; }
	const int p = indexOf(camera);
	Entity* body = bodyOf(p);
	if ( !body || entity == body || entity->behavior == &actPlayerLimb || entity->behavior == &actMonster
		|| entity->behavior == &actPlayer || entity->behavior == &actItem ) { return full; }
	if ( entity->sprite < 0 || entity->sprite >= nummodels || !models[entity->sprite] ) { return full; }
	double rx, ry, ux, uy;
	axes(camera->ang, rx, ry, ux, uy);
	const double dx = (entity->x - body->x) * 2.0, dy = (entity->y - body->y) * 2.0;
	const double side = std::fabs(rx * dx + ry * dy), south = -(ux * dx + uy * dy);
	const voxel_t& m = *models[entity->sprite];
	const double wide = std::max(m.sizex, m.sizey) * 0.5 * entity->scalex;
	if ( south <= 1.0 || side > wide + 5.0 ) { return full; }
	const double top = -entity->z * 2.0 - 1.0 - entity->focalz * 2.0 + m.sizez * 0.5 * entity->scalez - FLOOR_UP;
	return ( top * v->tilt - south > 8.0 ) ? std::min(full, 4) : full;
}

bool ears(int player, double* x, double* y, double* z)
{
	if ( !s_any || player < 0 || player >= MAXPLAYERS || !s_view[player].flat || !s_view[player].placed ) { return false; }
	Entity* body = bodyOf(player);
	if ( !body ) { return false; }
	*x = body->x / 16.0; *y = body->y / 16.0; *z = body->z * 2.0 - 2.5;
	return true;
}

// ------------------------------------------------------------------------------ the player's hands

bool aims(int player) { return s_ctl[player].on && s_ctl[player].aim != AIM_FACING; }
bool walks(int player) { return s_ctl[player].on && s_ctl[player].screenWalk; }
bool pointing(int player) { return s_ctl[player].on && s_ctl[player].aim == AIM_POINTER; }

static void keepInside(int player)
{
	const double w = std::max(16, cameras[player].winw) * 0.5 - 6.0, h = std::max(16, cameras[player].winh) * 0.5 - 6.0;
	s_ptrX[player] = std::max(-w, std::min(w, s_ptrX[player]));
	s_ptrY[player] = std::max(-h, std::min(h, s_ptrY[player]));
}

void mouseMoved(double xrel, double yrel)
{
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( !pointing(p) || !players[p]->isLocalPlayer() || !inputs.bPlayerUsingKeyboardControl(p) || !steering(p) ) { continue; }
		const double speed = std::max(0.2, std::min(4.0, playerSettings[multiplayer ? 0 : p].mousespeed / 32.0)) * yres / 1080.0;
		s_ptrX[p] += xrel * speed; s_ptrY[p] += yrel * speed;
		keepInside(p);
	}
}

void aim(Entity* my, int player)
{
	if ( !my || !steering(player) || !my->isMobile() ) { return; }
	double right, up;
	push(player, right, up);
	double rx, ry, ux, uy;
	axes(turnOf(player), rx, ry, ux, uy);
	const bool stick = inputs.hasController(player);
	double sx = right, sy = up;                                      // where to look, on the screen
	if ( stick && s_ctl[player].aim == AIM_POINTER )
	{
		const double ax = inputs.getController(player)->getRightXPercent(player), ay = -inputs.getController(player)->getRightYPercent(player);
		if ( ax * ax + ay * ay > 0.09 ) { sx = ax; sy = ay; }
	}
	const double len = std::sqrt(sx * sx + sy * sy);
	if ( s_ctl[player].aim == AIM_POINTER )
	{
		if ( stick && len > 0.1 )
		{
			const double far = s_ctl[player].reach * TILE * std::min(1.0, std::max(0.4, len)) / len;
			double px, py;
			if ( pointsAt(player, my->x * 2.0 + (rx * sx + ux * sy) * far, my->y * 2.0 + (ry * sx + uy * sy) * far, TORSO, px, py) )
			{
				s_ptrX[player] = px - cameras[player].winx - cameras[player].winw * 0.5;
				s_ptrY[player] = py - cameras[player].winy - cameras[player].winh * 0.5;
				keepInside(player);
			}
		}
		double tx, ty;
		if ( floorAt(player, s_ptrX[player], s_ptrY[player], TORSO, tx, ty) )
		{
			tx -= my->x * 2.0; ty -= my->y * 2.0;
			if ( tx * tx + ty * ty > 4.0 ) { my->yaw = std::atan2(ty, tx); }
		}
	}
	else if ( len > 0.1 ) { my->yaw = std::atan2(ry * sx + uy * sy, rx * sx + ux * sy); }
	if ( my->yaw < 0.0 ) { my->yaw += 2.0 * PI; }
	my->pitch = 0.0;
}

// The engine moves a player by y_force ahead and x_force aside, aside at half the strength. Give it the
// two that add up to the way they push on the screen, at full speed whatever way they look.
void walk(int player, double yaw, bool confused, float& x_force, float& y_force)
{
	double right, up;
	push(player, right, up);
	if ( confused ) { right = -right; up = -up; }
	double rx, ry, ux, uy;
	axes(turnOf(player), rx, ry, ux, uy);
	const double wx = rx * right + ux * up, wy = ry * right + uy * up;
	y_force = (float)(wx * std::cos(yaw) + wy * std::sin(yaw));
	x_force = (float)(2.0 * (-wx * std::sin(yaw) + wy * std::cos(yaw)));
}

double pointerDistance(int player, double x, double y)
{
	double fx, fy;
	if ( !floorAt(player, s_ptrX[player], s_ptrY[player], 6.0, fx, fy) ) { return 1e6; }
	return std::sqrt((fx - x * 2.0) * (fx - x * 2.0) + (fy - y * 2.0) * (fy - y * 2.0)) * 0.5;
}

bool pointerOnHud(int player, int* x, int* y)
{
	if ( player < 0 || player >= MAXPLAYERS || !pointing(player) ) { return false; }
	const view_t& cam = cameras[player];
	*x = (int)std::lround((cam.winx + cam.winw * 0.5 + s_ptrX[player]) * Frame::virtualScreenX / std::max(1, xres));
	*y = (int)std::lround((cam.winy + cam.winh * 0.5 + s_ptrY[player]) * Frame::virtualScreenY / std::max(1, yres));
	return true;
}

// ------------------------------------------------------------------------------ the HUD

bool hudHidden(int player, const char* part)
{
	if ( !s_anyHidden || player < 0 || player >= MAXPLAYERS ) { return false; }
	for ( int i = 0; i < NUM_PARTS; ++i ) { if ( !std::strcmp(part, PARTS[i]) ) { return s_hidden[player][i]; } }
	return false;
}

void hideHud(int player)
{
	auto& hud = players[player]->hud;
	auto off = [](Frame* f) { if ( f ) { f->setDisabled(true); } };
	if ( s_anyHidden )
	{
		if ( hudHidden(player, "hp") ) { off(hud.hpFrame); }
		if ( hudHidden(player, "mp") ) { off(hud.mpFrame); }
		if ( hudHidden(player, "xp") ) { off(hud.xpFrame); }
		if ( hudHidden(player, "hotbar") && players[player]->shootmode ) { off(players[player]->hotbar.hotbarFrame); }
		if ( hudHidden(player, "minimap") ) { off(hud.minimapFrame); off(hud.mapPromptFrame); if ( player == 0 ) { off(::minimapFrame); } }
		if ( hudHidden(player, "allies") ) { off(hud.allyFollowerFrame); off(hud.allyFollowerTitleFrame); off(hud.allyFollowerGlyphFrame); off(hud.allyPlayerFrame); }
		if ( hudHidden(player, "effects") ) { off(StatusEffectQueue[player].statusEffectFrame); }
		if ( hudHidden(player, "enemy_bar") ) { off(hud.enemyBarFrame); off(hud.enemyBarFrameHUD); }
		if ( hudHidden(player, "prompts") ) { off(hud.actionPromptsFrame); off(hud.calloutPromptFrame); off(hud.voicePromptFrame); off(hud.uiNavFrame);
			if ( Frame* tip = hud.worldTooltipFrame )   // "Pick up item" by the crosshair: all but the crosshair itself
			{
				for ( auto field : tip->getFields() ) { field->setDisabled(true); }
				for ( auto image : tip->getImages() ) { if ( image->name != "cursor img" ) { image->disabled = true; } }
			}
		}
		if ( hudHidden(player, "level_up") ) { off(hud.levelupFrame); off(hud.skillupFrame); }
		if ( hudHidden(player, "timer") ) { off(hud.gameTimerFrame); }
		if ( hudHidden(player, "log") && players[player]->messageZone.chatFrame ) { off(players[player]->messageZone.chatFrame->findFrame("message box")); }   // not the line you type in
	}
	// The pointer is the crosshair now, drawn by drawPointers.
	if ( hud.worldTooltipFrame && (pointing(player) || hudHidden(player, "crosshair")) )
	{
		if ( auto cursor = hud.worldTooltipFrame->findImage("cursor img") ) { cursor->disabled = true; }
		if ( pointing(player) && !hud.worldTooltipFrame->isDisabled() )   // "Pick up item" belongs next to what does the pointing
		{
			SDL_Rect at = hud.worldTooltipFrame->getSize();   // the game sets it anew every picture
			at.x += (int)std::lround(s_ptrX[player] * Frame::virtualScreenX / std::max(1, xres));
			at.y += (int)std::lround(s_ptrY[player] * Frame::virtualScreenY / std::max(1, yres));
			hud.worldTooltipFrame->setSize(at);
		}
	}
}

void drawPointers()
{
	if ( !s_any || nohud || intro || gamePaused ) { return; }
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( !pointing(p) || !players[p]->isLocalPlayer() || !players[p]->shootmode || !bodyOf(p) ) { continue; }
		const Controls& c = s_ctl[p];
		if ( c.picture == "none" || hudHidden(p, "crosshair") ) { continue; }
		std::string path = c.picture;
		if ( path.empty() )
		{
			const char* own = players[p]->hud.getCrosshairPath();
			path = own && own[0] ? own : "";
		}
		if ( path.empty() ) { continue; }
		if ( path[0] != '*' && path[0] != '#' ) { path = "*" + path; }
		Image* image = Image::get(path.c_str());
		if ( !image || !image->getWidth() ) { continue; }
		const double k = (double)yres / Frame::virtualScreenY;
		const double wide = c.pictureSize > 0.0 ? c.pictureSize : image->getWidth();
		SDL_Rect at;
		at.w = (int)std::lround(wide * k);
		at.h = (int)std::lround(wide * image->getHeight() / image->getWidth() * k);
		at.x = (int)std::lround(cameras[p].winx + cameras[p].winw * 0.5 + s_ptrX[p]) - at.w / 2;
		at.y = (int)std::lround(cameras[p].winy + cameras[p].winh * 0.5 + s_ptrY[p]) - at.h / 2;
		image->draw(nullptr, at, SDL_Rect{ 0, 0, xres, yres });
	}
}

void clear()
{
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		s_view[p] = View();
		s_ctl[p] = Controls();
		s_remote[p] = Remote();
		for ( bool& h : s_hidden[p] ) { h = false; }
	}
	s_sent = Remote();
	refresh();
}
}
