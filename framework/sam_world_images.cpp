/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_world_images.cpp
	Desc: a mod's own pictures and shapes in the world. See sam_world_images.hpp.

-------------------------------------------------------------------------------*/

#include "sam_world_images.hpp"

#include <algorithm>
#include <cmath>
#include <map>
#include <memory>
#include <vector>

#include "sam_images.hpp"
#include "sam_logger.hpp"
#include "sam_net.hpp"
#include "sam_view.hpp"

#include "main.hpp"        // umbrella
#include "game.hpp"
#include "draw.hpp"        // spriteMesh, spriteUIShader, TempTexture
#include "entity.hpp"
#include "net.hpp"
#include "player.hpp"
#include "ui/Image.hpp"

namespace SAMWorldImages
{
namespace
{
	constexpr int MOST = 2000;                 // pictures at once, all mods together
	constexpr std::size_t MOST_TEXTURES = 160;
	constexpr float FLOOR = -16.f;             // the renderer's height of the floor, 32 to a tile
	constexpr double RAD = 3.14159265358979323846;

	constexpr int INSIDE = 110;                // how solid the filled part of a shape is, of 255

	enum Shape { PICTURE = 0, CIRCLE, RING, CONE, LINE, SQUARE };

	struct Pic
	{
		std::string ns, id, path;
		int player = -1;
		Shape shape = PICTURE;
		double x = 0, y = 0, height = 0;       // tiles
		double vx = 0, vy = 0, rise = 0;       // tiles a second
		double size = 1.0, sizeY = 0;          // tiles; sizeY 0 = the picture's own proportion
		double radius = 1, arc = 1.5, length = 3, width = 1;
		double grow = 0;                       // sizes a second (1 = twice as large after a second)
		double angle = 0, spin = 0;            // radians
		bool stand = false, over = false, lit = false, flip = false;
		bool faces = false, walls = false, seen = false, once = false;
		Uint32 color = 0xFFFFFFFF;             // RRGGBBAA
		double fadeIn = 0, fadeOut = 0, life = 0, fill = 0, fps = 10;
		int frames = 1;
		std::uint32_t follow = 0;
		double born = 0;
		std::uint32_t order = 0;               // floor pictures: the later one lies on top
	};

	struct Baked { std::unique_ptr<TempTexture> tex; double left = 0, top = 0; double used = 0; };   // units from the origin

	std::map<std::string, Pic> s_pics;         // "player|ns|id"
	std::map<std::string, Baked> s_baked;
	std::map<std::pair<int, int>, std::unique_ptr<Mesh>> s_strips;
	std::unique_ptr<TempTexture> s_white;
	std::uint32_t s_order = 0;
	double s_clock = 0;
	Uint32 s_last = 0;

	std::string keyOf(const std::string& ns, const std::string& id, int player) { return std::to_string(player) + "|" + ns + "|" + id; }

	void runClock()
	{
		const Uint32 now = SDL_GetTicks();
		if ( !(gamePaused && multiplayer == SINGLE) ) { s_clock += std::min(250u, now - s_last) / 1000.0; }
		s_last = now;
	}

	// How far a point (units from the origin, turned to the shape's own right) is inside the shape.
	double inside(const Pic& p, double grown, double x, double y)
	{
		const double r = p.radius * grown * 32.0;
		switch ( p.shape )
		{
			case CIRCLE: return r - std::sqrt(x * x + y * y);
			case RING:
			{
				const double d = std::sqrt(x * x + y * y), half = p.width * 16.0;
				return half - std::fabs(d - r);
			}
			case CONE:
			{
				const double d = std::sqrt(x * x + y * y), half = p.arc * 0.5;
				const double off = std::fabs(std::atan2(y, x)) - half;              // past the side of the cone
				const double side = off >= RAD / 2.0 ? -d : -d * std::sin(off);
				return std::min(r - d, half >= RAD ? 1e9 : side);
			}
			case LINE: return std::min({ x, p.length * grown * 32.0 - x, p.width * 16.0 - std::fabs(y) });
			case SQUARE:
			{
				const double w = p.size * grown * 16.0, h = (p.sizeY > 0 ? p.sizeY : p.size) * grown * 16.0;
				return std::min(w - std::fabs(x), h - std::fabs(y));
			}
			default: return -1.0;
		}
	}

	// A shape's texture, baked at its angle so that every edge is a clean row of pixels.
	// part 0 = the edge and a faint inside, 1 = the inside filled.
	Baked* bake(const Pic& p, double grown, double angle, int part)
	{
		const int turn = p.shape == CIRCLE || p.shape == RING ? 0 : (int)std::lround(std::fmod(std::fmod(angle, 2 * RAD) + 2 * RAD, 2 * RAD) * 90.0 / RAD) % 180;   // 2 degrees
		char key[160];
		snprintf(key, sizeof(key), "%d|%d|%d|%.2f|%.2f|%.2f|%.2f|%.2f|%.2f", (int)p.shape, turn, part,
			p.radius * grown, p.arc, p.length * grown, p.width, p.size * grown, p.sizeY * grown);
		auto found = s_baked.find(key);
		if ( found != s_baked.end() ) { found->second.used = s_clock; return &found->second; }

		if ( s_baked.size() >= MOST_TEXTURES )
		{
			auto oldest = std::min_element(s_baked.begin(), s_baked.end(),
				[](const std::pair<const std::string, Baked>& a, const std::pair<const std::string, Baked>& b) { return a.second.used < b.second.used; });
			s_baked.erase(oldest);
		}

		const double a = turn * RAD / 90.0, ca = std::cos(a), sa = std::sin(a);
		double x1 = 0, y1 = 0, x2 = 0, y2 = 0;
		auto reach = [&](double x, double y) {
			const double wx = x * ca - y * sa, wy = x * sa + y * ca;
			x1 = std::min(x1, wx); x2 = std::max(x2, wx); y1 = std::min(y1, wy); y2 = std::max(y2, wy);
		};
		const double r = p.radius * grown * 32.0 + (p.shape == RING ? p.width * 16.0 : 0.0);
		if ( p.shape == LINE )
		{
			for ( double x : { 0.0, p.length * grown * 32.0 } ) { reach(x, -p.width * 16.0); reach(x, p.width * 16.0); }
		}
		else if ( p.shape == SQUARE )
		{
			const double w = p.size * grown * 16.0, h = (p.sizeY > 0 ? p.sizeY : p.size) * grown * 16.0;
			for ( double x : { -w, w } ) { reach(x, -h); reach(x, h); }
		}
		else { x1 = y1 = -r; x2 = y2 = r; }
		x1 = std::floor(x1) - 1; y1 = std::floor(y1) - 1; x2 = std::ceil(x2) + 1; y2 = std::ceil(y2) + 1;
		const int w = std::max(1, std::min(2048, (int)(x2 - x1))), h = std::max(1, std::min(2048, (int)(y2 - y1)));

		SDL_Surface* surf = SDL_CreateRGBSurface(0, w, h, 32, 0x000000ff, 0x0000ff00, 0x00ff0000, 0xff000000);
		if ( !surf ) { return nullptr; }
		SDL_LockSurface(surf);
		for ( int py = 0; py < h; ++py )
		{
			Uint32* row = (Uint32*)((Uint8*)surf->pixels + py * surf->pitch);
			for ( int px = 0; px < w; ++px )
			{
				const double wx = x1 + px + 0.5, wy = y1 + py + 0.5;
				const double x = wx * ca + wy * sa, y = -wx * sa + wy * ca;
				const double in = inside(p, grown, x, y);
				Uint8 alpha = 0;
				if ( in > 0.0 ) { alpha = part ? INSIDE : in < 2.0 ? 255 : 46; }
				row[px] = 0x00ffffff | ((Uint32)alpha << 24);
			}
		}
		SDL_UnlockSurface(surf);
		Baked made;
		made.tex.reset(new TempTexture());
		made.tex->load(surf, true, true);
		SDL_FreeSurface(surf);
		made.left = x1; made.top = y1; made.used = s_clock;
		return &(s_baked[key] = std::move(made));
	}

	struct Now { double x, y, height, angle, alpha, grown; };

	// Where a picture is at this moment. False once it is over.
	bool now(const Pic& p, Now& out)
	{
		const double age = s_clock - p.born;
		if ( p.life > 0 && age >= p.life ) { return false; }
		out.x = p.x + p.vx * age; out.y = p.y + p.vy * age; out.height = p.height + p.rise * age;
		out.angle = p.angle + p.spin * age;
		if ( p.follow )
		{
			Entity* e = uidToEntity((Sint32)p.follow);
			if ( !e ) { return false; }
			if ( p.faces )
			{
				const double c = std::cos(e->yaw), s = std::sin(e->yaw), fx = out.x, fy = out.y;
				out.x = fx * c - fy * s; out.y = fx * s + fy * c;
				out.angle += e->yaw;
			}
			out.x += e->x / 16.0; out.y += e->y / 16.0;
		}
		if ( p.walls )
		{
			const int tx = (int)std::floor(out.x), ty = (int)std::floor(out.y);
			if ( tx < 0 || ty < 0 || tx >= (int)map.width || ty >= (int)map.height
				|| map.tiles[OBSTACLELAYER + ty * MAPLAYERS + tx * MAPLAYERS * map.height] ) { return false; }
		}
		out.grown = std::max(0.0, 1.0 + p.grow * age);
		out.alpha = 1.0;
		if ( p.fadeIn > 0 && age < p.fadeIn ) { out.alpha = age / p.fadeIn; }
		if ( p.fadeOut > 0 && p.life > 0 && p.life - age < p.fadeOut ) { out.alpha = std::min(out.alpha, (p.life - age) / p.fadeOut); }
		return true;
	}

	void quad(const mat4x4_t& model, const Pic& p, double alpha, double bright, Mesh& mesh)
	{
		auto& shader = spriteUIShader;
		GL_CHECK_ERR(glUniformMatrix4fv(shader.uniform("uModel"), 1, false, (float*)&model));
		const GLfloat factor[4] = { (p.color >> 24) / 255.f, ((p.color >> 16) & 0xff) / 255.f, ((p.color >> 8) & 0xff) / 255.f, (GLfloat)((p.color & 0xff) / 255.0 * alpha) };
		GL_CHECK_ERR(glUniform4fv(shader.uniform("uLightFactor"), 1, factor));
		const GLfloat light[4] = { (GLfloat)bright, (GLfloat)bright, (GLfloat)bright, 1.f };
		GL_CHECK_ERR(glUniform4fv(shader.uniform("uLightColor"), 1, light));
		mesh.draw();
	}

	// Lying on the floor: the texture's right is `angle`, its top points to the left of that.
	mat4x4_t lying(double x, double y, float up, double w, double h, double angle, bool flip)
	{
		mat4x4_t m(0.f);
		const float c = (float)std::cos(angle), s = (float)std::sin(angle);
		m.x.x = (float)(w * c) * (flip ? -1.f : 1.f); m.x.z = (float)(w * s) * (flip ? -1.f : 1.f);
		m.y.x = (float)(h * s);  m.y.z = (float)(-h * c);
		m.z.y = 1.f;
		m.w.x = (float)(x * 32.0); m.w.y = up; m.w.z = (float)(y * 32.0); m.w.w = 1.f;
		return m;
	}

	// Standing up, or lying on its back so a camera from above sees it: right is the camera's right.
	mat4x4_t standing(const view_t* camera, double x, double y, float up, double w, double h, double turn, bool onBack, bool flip)
	{
		mat4x4_t m(0.f);
		const double rx = -std::sin(camera->ang), rz = std::cos(camera->ang);          // the camera's right
		const double ux = onBack ? std::cos(camera->ang) : 0.0, uz = onBack ? std::sin(camera->ang) : 0.0, uy = onBack ? 0.0 : 1.0;
		const double c = std::cos(turn), s = std::sin(turn), f = flip ? -1.0 : 1.0;
		m.x.x = (float)(w * f * (rx * c + ux * s)); m.x.y = (float)(w * f * uy * s); m.x.z = (float)(w * f * (rz * c + uz * s));
		m.y.x = (float)(h * (ux * c - rx * s)); m.y.y = (float)(h * uy * c); m.y.z = (float)(h * (uz * c - rz * s));
		m.z.x = (float)-ux; m.z.y = 1.f; m.z.z = (float)-uz;
		m.w.x = (float)(x * 32.0); m.w.y = up; m.w.z = (float)(y * 32.0); m.w.w = 1.f;
		return m;
	}

	// One frame of a strip: the same square with a slice of the picture on it.
	Mesh& square(int frame, int frames)
	{
		if ( frames <= 1 ) { return spriteMesh; }
		std::unique_ptr<Mesh>& mesh = s_strips[{ frame, frames }];
		if ( !mesh )
		{
			const float a = (float)frame / frames, b = (float)(frame + 1) / frames;
			mesh.reset(new Mesh{ { -.5f, -.5f, 0.f, .5f, -.5f, 0.f, .5f, .5f, 0.f, -.5f, -.5f, 0.f, .5f, .5f, 0.f, -.5f, .5f, 0.f },
				{ a, 1.f, b, 1.f, b, 0.f, a, 1.f, b, 0.f, a, 0.f }, {} });
		}
		mesh->init();                      // does nothing the second time
		return *mesh;
	}

	GLuint white()
	{
		if ( !s_white )
		{
			SDL_Surface* surf = SDL_CreateRGBSurface(0, 1, 1, 32, 0x000000ff, 0x0000ff00, 0x00ff0000, 0xff000000);
			SDL_FillRect(surf, nullptr, 0xffffffff);
			s_white.reset(new TempTexture());
			s_white->load(surf, true, true);
			SDL_FreeSurface(surf);
		}
		return s_white->texid;
	}

	SAMNet::ClearHook s_clearHook(&SAMWorldImages::clear);
}

bool any() { return !s_pics.empty(); }

bool set(const std::string& ns, const std::string& id, const std::string& image, double x, double y,
	const SamValue& opts, int player, std::string& why)
{
	if ( id.empty() ) { why = "the picture needs an id"; return false; }
	if ( !std::isfinite(x) || !std::isfinite(y) ) { why = "x and y must be numbers"; return false; }
	if ( !opts.isNil() && !opts.isMap() ) { why = "the options must be a table"; return false; }
	const bool nothingYet = s_pics.empty();
	Pic p;
	p.ns = ns; p.id = id; p.x = x; p.y = y; p.player = player;

	if ( image.compare(0, 6, "shape:") == 0 )
	{
		static const std::pair<const char*, Shape> SHAPES[] = { { "circle", CIRCLE }, { "ring", RING }, { "cone", CONE }, { "line", LINE }, { "square", SQUARE } };
		for ( const auto& s : SHAPES ) { if ( image.substr(6) == s.first ) { p.shape = s.second; } }
		if ( p.shape == PICTURE ) { why = "there is no \"" + image + "\"; the shapes are circle, ring, cone, line and square"; return false; }
		if ( p.shape == RING ) { p.width = 0.25; }
	}
	else
	{
		p.path = SAMImages::resolve(ns, image);
		if ( p.path.empty() ) { why = "there is no picture \"" + image + "\""; return false; }
		if ( p.path[0] != '*' && p.path[0] != '#' ) { p.path = "*" + p.path; }
	}

	if ( !opts.onlyKeys({ "height", "vx", "vy", "rise", "size", "size_y", "radius", "arc", "length", "width", "grow", "angle", "spin",
		"fade_in", "fade_out", "life", "fill", "frames", "fps", "stand", "over", "lit", "flip", "turn_with", "walls", "seen", "once", "color", "follow" }, why) ) { return false; }
	struct Num { const char* key; double* to; double lo, hi; };
	const double BIG = 1e6;
	double angle = 0, spin = 0, frames = 1;
	const Num NUMS[] = {
		{ "height", &p.height, -4, 16 }, { "vx", &p.vx, -200, 200 }, { "vy", &p.vy, -200, 200 }, { "rise", &p.rise, -50, 50 },
		{ "size", &p.size, 0.01, 64 }, { "size_y", &p.sizeY, 0, 64 }, { "radius", &p.radius, 0.05, 30 }, { "arc", &p.arc, 0.02, 2 * RAD },
		{ "length", &p.length, 0.05, 60 }, { "width", &p.width, 0.03, 30 }, { "grow", &p.grow, -100, 100 },
		{ "angle", &angle, -BIG, BIG }, { "spin", &spin, -1000, 1000 },
		{ "fade_in", &p.fadeIn, 0, 600 }, { "fade_out", &p.fadeOut, 0, 600 }, { "life", &p.life, 0, BIG }, { "fill", &p.fill, 0, 600 },
		{ "frames", &frames, 1, 256 }, { "fps", &p.fps, 0, 120 } };
	for ( const Num& n : NUMS )
	{
		if ( opts.wrongType(n.key, SamValue::Type::Num) ) { why = std::string(n.key) + " must be a number"; return false; }
		const double v = opts.real(n.key, *n.to);
		if ( !(v >= n.lo && v <= n.hi) )
		{
			char range[96];
			snprintf(range, sizeof(range), "%s must be from %g to %g", n.key, n.lo, n.hi);
			why = range;
			return false;
		}
		*n.to = v;
	}
	p.angle = angle; p.spin = spin; p.frames = (int)frames;
	for ( const char* k : { "stand", "over", "lit", "flip", "turn_with", "walls", "seen", "once" } )
	{
		if ( opts.wrongType(k, SamValue::Type::Bool) ) { why = std::string(k) + " must be true or false"; return false; }
	}
	p.stand = opts.flag("stand", false); p.over = opts.flag("over", false); p.lit = opts.flag("lit", false);
	p.flip = opts.flag("flip", false); p.faces = opts.flag("turn_with", false); p.walls = opts.flag("walls", false);
	p.seen = opts.flag("seen", false); p.once = opts.flag("once", false);
	if ( p.shape != PICTURE ) { p.stand = false; }
	if ( const SamValue* c = opts.get("color") )
	{
		if ( c->type != SamValue::Type::Int || c->i < 0 || c->i > 0xFFFFFFFFll ) { why = "color must be 0xRRGGBBAA"; return false; }
		p.color = (Uint32)c->i;
	}
	p.follow = (std::uint32_t)opts.whole("follow", 0);

	const std::string key = keyOf(ns, id, player);
	if ( !s_pics.count(key) && (int)s_pics.size() >= MOST ) { why = "there are already " + std::to_string(MOST) + " pictures in the world"; return false; }
	if ( nothingYet ) { s_last = SDL_GetTicks(); }
	runClock();
	p.born = s_clock;
	p.order = ++s_order;
	s_pics[key] = p;
	return true;
}

int remove(const std::string& ns, const std::string& id, int player)
{
	int gone = 0;
	runClock();
	for ( auto it = s_pics.begin(); it != s_pics.end(); )
	{
		const Pic& p = it->second;
		if ( p.ns != ns || (!id.empty() && p.id != id) || (player >= 0 && p.player != player) ) { ++it; continue; }
		Now n;
		if ( now(p, n) ) { ++gone; }
		it = s_pics.erase(it);
	}
	return gone;
}

// The flat view's walls: their inside in one colour, and a line where they meet a floor the player sees,
// as bright as the light on that floor. The inside lies on the ground, so a wall's own front covers it.
void drawWalls(const view_t* camera, int player)
{
	Uint32 fill = 0, edges = 0;
	if ( intro || !SAMView::walls(camera, fill, edges) || !map.tiles || !camera->vismap ) { return; }
	const int w = map.width, h = map.height;
	auto wall = [&](int x, int y) { return map.tiles[OBSTACLELAYER + y * MAPLAYERS + x * MAPLAYERS * h] != 0; };
	auto floorSeen = [&](int x, int y) { return x >= 0 && y >= 0 && x < w && y < h && !wall(x, y) && camera->vismap[y + x * h]; };

	auto& shader = spriteUIShader;
	shader.bind();
	const GLfloat empty[4] = { 0.f, 0.f, 0.f, 0.f };
	GL_CHECK_ERR(glUniform4fv(shader.uniform("uColorAdd"), 1, empty));
	const float cameraPos[4] = { (float)camera->x * 32.f, -(float)camera->z, (float)camera->y * 32.f, 1.f };
	GL_CHECK_ERR(glUniform4fv(shader.uniform("uCameraPos"), 1, cameraPos));
	GL_CHECK_ERR(glBindTexture(GL_TEXTURE_2D, white()));
	GL_CHECK_ERR(glEnable(GL_BLEND));
	const GLboolean culled = glIsEnabled(GL_CULL_FACE);
	GL_CHECK_ERR(glDisable(GL_CULL_FACE));
	const float glow = samPictureLight(camera);
	const double THICK = 2.0;                  // units: two of the art's own pixels
	Pic in, line;
	in.color = fill; line.color = edges;

	for ( int y = std::max(0, (int)camera->y - 50); y < std::min(h, (int)camera->y + 50); ++y )
	{
		int from = -1;                         // a row of wall tiles is one long quad
		for ( int x = std::max(0, (int)camera->x - 50); x <= std::min(w, (int)camera->x + 50); ++x )
		{
			bool near = false;
			if ( x < w && wall(x, y) && !SAMView::offScreen(camera, x + 0.5, y + 0.5) )
			{
				for ( int i = -1; i <= 1 && !near; ++i ) { for ( int j = -1; j <= 1 && !near; ++j ) { near = floorSeen(x + i, y + j); } }
			}
			if ( near && from < 0 ) { from = x; }
			if ( !near && from >= 0 )
			{
				if ( fill & 0xff ) { quad(lying((from + x) * 0.5, y + 0.5, FLOOR + 0.1f, (x - from) * 32.0, 32.0, 0.0, false), in, 1.0, glow, spriteMesh); }
				from = -1;
			}
			if ( !near || !(edges & 0xff) ) { continue; }
			static const int SIDES[4][2] = { { 1, 0 }, { -1, 0 }, { 0, -1 }, { 0, 1 } };
			for ( const auto& s : SIDES )
			{
				const int ox = x + s[0], oy = y + s[1];
				if ( !floorSeen(ox, oy) ) { continue; }
				const vec4_t& l = lightmaps[player + 1][oy + ox * h];
				double rgb = std::max({ l.x, l.y, l.z }) / 255.0;
				float least[3];
				if ( SAMView::ambient(player, least) ) { rgb = std::max(rgb, (double)std::max({ least[0], least[1], least[2] })); }
				const double bright = glow * std::max(0.15, std::min(1.0, rgb));
				const double off = 0.5 - THICK / 64.0;
				const bool side = s[0] != 0;
				// the floor in front of the wall: the line runs along the top of the wall's face
				const float up = FLOOR + 0.2f + (s[1] == 1 ? 32.f : 0.f);
				quad(lying(x + 0.5 + s[0] * off, y + 0.5 + s[1] * off, up, side ? THICK : 32.0, side ? 32.0 : THICK, 0.0, false), line, 1.0, bright, spriteMesh);
			}
		}
	}
	GL_CHECK_ERR(glDisable(GL_BLEND));
	if ( culled ) { GL_CHECK_ERR(glEnable(GL_CULL_FACE)); }
}

void draw(const view_t* camera, int player)
{
	if ( s_pics.empty() || intro ) { return; }
	runClock();

	struct Item { const Pic* p; Now at; double away; };
	std::vector<Item> floor, up;
	for ( auto it = s_pics.begin(); it != s_pics.end(); )
	{
		const Pic& p = it->second;
		Now n;
		if ( !now(p, n) ) { it = s_pics.erase(it); continue; }
		++it;
		if ( p.player >= 0 && p.player != player ) { continue; }
		if ( n.alpha <= 0.0 || n.grown <= 0.0 ) { continue; }
		if ( p.seen && camera->vismap )
		{
			const int tx = (int)std::floor(n.x), ty = (int)std::floor(n.y);
			if ( tx < 0 || ty < 0 || tx >= (int)map.width || ty >= (int)map.height || !camera->vismap[ty + tx * map.height] ) { continue; }
		}
		const double dx = n.x - camera->x, dy = n.y - camera->y;
		(p.stand ? up : floor).push_back({ &p, n, dx * dx + dy * dy });
	}
	std::sort(floor.begin(), floor.end(), [](const Item& a, const Item& b) { return a.p->order < b.p->order; });
	std::sort(up.begin(), up.end(), [](const Item& a, const Item& b) { return a.away > b.away; });
	if ( floor.empty() && up.empty() ) { return; }

	const float glow = samPictureLight(camera);
	const bool onBack = SAMView::lieDown(camera);

	auto& shader = spriteUIShader;
	shader.bind();
	const GLfloat empty[4] = { 0.f, 0.f, 0.f, 0.f };
	GL_CHECK_ERR(glUniform4fv(shader.uniform("uColorAdd"), 1, empty));
	const float cameraPos[4] = { (float)camera->x * 32.f, -(float)camera->z, (float)camera->y * 32.f, 1.f };
	GL_CHECK_ERR(glUniform4fv(shader.uniform("uCameraPos"), 1, cameraPos));
	GL_CHECK_ERR(glEnable(GL_BLEND));
	GL_CHECK_ERR(glDepthMask(GL_FALSE));
	const GLboolean culled = glIsEnabled(GL_CULL_FACE);
	GL_CHECK_ERR(glDisable(GL_CULL_FACE));

	int layer = 0;
	for ( const std::vector<Item>* list : { &floor, &up } )
	{
		for ( const Item& item : *list )
		{
			const Pic& p = *item.p;
			const Now& n = item.at;
			double bright = glow;
			if ( p.lit )
			{
				const int tx = (int)std::floor(n.x), ty = (int)std::floor(n.y);
				if ( tx >= 0 && ty >= 0 && tx < (int)map.width && ty < (int)map.height && player >= 0 )
				{
					const vec4_t& l = lightmaps[player + 1][ty + tx * map.height];
					double rgb = std::max({ l.x, l.y, l.z });
					float least[3];
					if ( SAMView::ambient(player, least) ) { rgb = std::max(rgb, 255.0 * std::max({ least[0], least[1], least[2] })); }
					bright *= std::max(0.0, std::min(1.0, rgb / 255.0));
				}
			}
			GL_CHECK_ERR(glDepthRange(0.f, p.over ? 0.1f : 1.f));
			// 0.4 keeps it off the floor, and the later pictures a hair above the earlier ones
			const float height = FLOOR + (float)(n.height * 32.0) + 0.4f + (p.stand ? 0.f : std::min(1.5f, 0.01f * layer++));
			if ( p.shape != PICTURE )
			{
				if ( p.fill > 0.0 )   // first, so the edge stays on top of it
				{
					const double full = std::min(1.0, (s_clock - p.born) / p.fill);
					if ( p.shape == LINE )
					{
						const double len = p.length * n.grown * full;
						GL_CHECK_ERR(glBindTexture(GL_TEXTURE_2D, white()));
						quad(lying(n.x + std::cos(n.angle) * len * 0.5, n.y + std::sin(n.angle) * len * 0.5, height, len * 32.0, p.width * 32.0, n.angle, false), p, n.alpha * INSIDE / 255.0, bright, spriteMesh);
					}
					else if ( Baked* b = bake(p, n.grown, n.angle, 1) )
					{
						const double k = p.shape == RING ? 1.0 : full, w = b->tex->w * k, h = b->tex->h * k;
						GL_CHECK_ERR(glBindTexture(GL_TEXTURE_2D, b->tex->texid));
						quad(lying(n.x + (b->left * k + w * 0.5) / 32.0, n.y + (b->top * k + h * 0.5) / 32.0, height, w, h, 0.0, false), p,
							p.shape == RING ? n.alpha * full : n.alpha, bright, spriteMesh);
					}
				}
				if ( Baked* b = bake(p, n.grown, n.angle, 0) )
				{
					GL_CHECK_ERR(glBindTexture(GL_TEXTURE_2D, b->tex->texid));
					const double w = b->tex->w, h = b->tex->h;
					quad(lying(n.x + (b->left + w * 0.5) / 32.0, n.y + (b->top + h * 0.5) / 32.0, height + 0.005f, w, h, 0.0, false), p, n.alpha, bright, spriteMesh);
				}
				continue;
			}
			Image* image = Image::get(p.path.c_str());
			if ( !image || !image->getWidth() || !image->getHeight() ) { continue; }
			const double w = p.size * n.grown * 32.0;
			const double h = p.sizeY > 0 ? p.sizeY * n.grown * 32.0 : w * image->getHeight() / image->getWidth() * p.frames;
			GL_CHECK_ERR(glBindTexture(GL_TEXTURE_2D, image->getTexID()));
			const mat4x4_t m = p.stand
				? standing(camera, n.x, n.y, height, w, h, n.angle, onBack, p.flip)
				: lying(n.x, n.y, height, w, h, n.angle, p.flip);
			quad(m, p, n.alpha, bright, square(p.once ? std::min(p.frames - 1, (int)((s_clock - p.born) * p.fps)) : (int)((s_clock - p.born) * p.fps) % p.frames, p.frames));
		}
	}
	GL_CHECK_ERR(glDepthRange(0.f, 1.f));
	GL_CHECK_ERR(glDepthMask(GL_TRUE));
	GL_CHECK_ERR(glDisable(GL_BLEND));
	if ( culled ) { GL_CHECK_ERR(glEnable(GL_CULL_FACE)); }
}

void clear()
{
	s_pics.clear();
	s_order = 0;
}

void dropTextures()
{
	s_baked.clear();
	s_white.reset();
	for ( auto& strip : s_strips ) { strip.second->destroy(); }
	s_strips.clear();
}
}
