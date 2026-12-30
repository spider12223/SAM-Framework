/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_grab.cpp
	Desc: a creature held in somebody's hands, and thrown. See sam_grab.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_grab.hpp"
#include "sam_colors.hpp"   // partOfParent
#include "sam_event.hpp"
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "player.hpp"
#include "net.hpp"
#include "collision.hpp"

#include <algorithm>
#include <cmath>
#include <map>

namespace
{
	constexpr std::uint8_t OP_GRAB = SAMNet::Op::EntityFirst + 12;
	constexpr double TILE = 16.0;
	constexpr double TICKS = 50.0;
	constexpr double GRAVITY = 10.0 * TILE / (TICKS * TICKS);   // 10 tiles a second, every second
	constexpr double UNDER_CEILING = 5.0;                       // a thrown creature's head stays below it
	constexpr double MAX_SPEED = 30.0;

	struct Grab
	{
		std::uint32_t carrier = 0;    // 0: flying
		std::uint32_t by = 0;         // who threw it
		double forward = 0.0, lift = 0.0;
		double x = 0.0, y = 0.0, vx = 0.0, vy = 0.0, vup = 0.0;
		bool told = false;            // the event of this throw is out, or nobody asked for one
		bool seen = false;            // `passable` is what the creature had before
		bool passable = false;
	};
	std::map<std::uint32_t, Grab> s_grabs;
	struct Freed { Uint32 until; bool passable; };
	std::map<std::uint32_t, Freed> s_freed;   // client: let go a moment ago

	Entity* entityFor(std::uint32_t uid)
	{
		return ( uid == 0 || uid > 0x7FFFFFFFu ) ? nullptr : uidToEntity((Sint32)uid);
	}

	Entity* creature(std::uint32_t uid)   // living, or nullptr
	{
		Entity* e = entityFor(uid);
		if ( !e || ( e->behavior != &actMonster && e->behavior != &actPlayer ) ) { return nullptr; }
		if ( multiplayer == CLIENT ) { return e; }   // only the host knows its health
		Stat* st = e->getStats();
		return ( st && st->HP > 0 ) ? e : nullptr;
	}

	std::string grabBody(std::uint32_t uid, const Grab* g)
	{
		SAMNet::Writer w;
		w.u32(uid);
		w.u8(!g ? 0 : g->carrier ? 1 : 2);
		const Grab none;
		if ( !g ) { g = &none; }
		w.u32(g->carrier);
		w.u8(g->passable ? 1 : 0);
		for ( const double v : { g->forward, g->lift, g->x, g->y, g->vx, g->vy, g->vup } ) { w.f64(v); }
		return w.buf;
	}

	void tell(std::uint32_t uid, const Grab* g)
	{
		if ( multiplayer != SERVER ) { return; }
		const std::string b = grabBody(uid, g);
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			SAMNet::sendToClient(c, OP_GRAB, b);
		}
	}

	int tileAt(double x, double y, int layer)   // -1 outside the map
	{
		const int tx = (int)std::floor(x / TILE), ty = (int)std::floor(y / TILE);
		if ( tx < 0 || ty < 0 || tx >= (int)map.width || ty >= (int)map.height ) { return -1; }
		return map.tiles[layer + ty * MAPLAYERS + tx * MAPLAYERS * map.height];
	}

	bool wall(double x, double y, double size)
	{
		for ( const double dx : { -size, size } )
		{
			for ( const double dy : { -size, size } ) { if ( tileAt(x + dx, y + dy, OBSTACLELAYER) != 0 ) { return true; } }
		}
		return false;
	}

	void moveTo(Entity& my, double x, double y)
	{
		for ( Entity* part : my.bodyparts )
		{
			part->x += x - my.x;
			part->y += y - my.y;
		}
		my.x = my.new_x = x;
		my.y = my.new_y = y;
		my.vel_x = my.vel_y = 0.0;
	}

	void hide(Entity& my, Grab& g)   // out of the way of everything
	{
		if ( !g.seen ) { g.passable = my.flags[PASSABLE]; g.seen = true; }
		my.flags[PASSABLE] = true;
		if ( multiplayer != CLIENT ) { my.monsterAttack = my.monsterAttackTime = 0; }   // a swing it had begun
	}

	void letGo(std::uint32_t uid)
	{
		const auto it = s_grabs.find(uid);
		if ( it == s_grabs.end() ) { return; }
		Entity* e = entityFor(uid);
		if ( e && it->second.seen ) { e->flags[PASSABLE] = it->second.passable; }
		if ( multiplayer == CLIENT ) { s_freed[uid] = { ticks + TICKS_PER_SECOND, it->second.passable }; }
		s_grabs.erase(it);
		tell(uid, nullptr);
	}

	// In front of the carrier, or as far as the wall lets it.
	void inHands(Entity& my, const Entity& carrier, Grab& g)
	{
		const double c = std::cos(carrier.yaw), s = std::sin(carrier.yaw);
		double d = g.forward;
		while ( d > 0.0 && wall(carrier.x + c * d, carrier.y + s * d, 3.0) ) { d -= 1.0; }
		d = std::max(0.0, d);
		g.x = carrier.x + c * d;
		g.y = carrier.y + s * d;
		moveTo(my, g.x, g.y);
		my.yaw = my.new_yaw = carrier.yaw;
	}

	void fall(Grab& g)
	{
		if ( g.vup > 0.0 && g.lift >= UNDER_CEILING && tileAt(g.x, g.y, MAPLAYERS - 1) > 0 ) { g.vup = 0.0; }
		g.lift += g.vup;
		g.vup -= GRAVITY;
	}

	Entity* solidAt(Entity& my, const Grab& g)
	{
		for ( list_t* tile : TileEntityList.getEntitiesWithinRadiusAroundEntity(&my, 1) )
		{
			for ( node_t* node = tile->first; node; node = node->next )
			{
				Entity* e = (Entity*)node->element;
				if ( e && e != &my && !e->flags[PASSABLE] && e->getUID() != g.by && entityInsideEntity(&my, e) ) { return e; }
			}
		}
		return nullptr;
	}

	// The nearest place it can stand, never on the other side of a wall. Where it is when there is none.
	void settle(Entity& my)
	{
		if ( barony_clear(my.x, my.y, &my) ) { return; }
		for ( double r = 4.0; r <= 48.0; r += 4.0 )
		{
			for ( int i = 0; i < 16; ++i )
			{
				const double c = std::cos(i * PI / 8.0), s = std::sin(i * PI / 8.0);
				bool open = true;
				for ( double d = 2.0; open && d <= r; d += 2.0 ) { open = !wall(my.x + c * d, my.y + s * d, 0.0); }
				if ( open && barony_clear(my.x + c * r, my.y + s * r, &my) ) { moveTo(my, my.x + c * r, my.y + s * r); return; }
			}
		}
	}

	void fly(Entity& my, std::uint32_t uid, Grab& g)
	{
		const double speed = std::hypot(g.vx, g.vy);
		const int steps = (int)std::ceil(speed / 2.0);
		std::uint32_t struck = 0;
		bool stopped = false;
		for ( int i = 0; i < steps && !stopped; ++i )
		{
			const double wasX = g.x, wasY = g.y;
			g.x += g.vx / steps;
			g.y += g.vy / steps;
			stopped = wall(g.x, g.y, 3.0);
			moveTo(my, g.x, g.y);
			if ( !stopped )
			{
				if ( Entity* e = solidAt(my, g) ) { struck = (std::uint32_t)e->getUID(); stopped = true; }
			}
			if ( stopped ) { g.x = wasX; g.y = wasY; }
		}
		moveTo(my, g.x, g.y);
		fall(g);
		const bool landed = g.lift <= 0.0;
		if ( stopped )
		{
			g.vx = g.vy = 0.0;
			g.vup = std::min(g.vup, 0.0);
			if ( !landed ) { tell(uid, &g); }
		}
		const bool news = ( stopped || landed ) && !g.told;
		const std::uint32_t by = g.by;
		const double x = g.x, y = g.y;
		if ( news ) { g.told = true; }
		if ( landed )
		{
			letGo(uid);   // g is gone
			settle(my);
		}
		if ( !news ) { return; }
		SamEvent ev("world.on_creature_landed");
		ev.i("uid", uid).i("by_uid", by).i("hit_uid", struck).i("hit_wall", stopped && !struck ? 1 : 0)
			.i("floor_x", (long long)(x / TILE)).i("floor_y", (long long)(y / TILE)).n("speed", speed * TICKS / TILE);
		ev.fire();
	}

	void onGrabOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const int kind = r.u8();
		Grab g;
		g.carrier = r.u32();
		g.passable = r.u8() != 0;
		g.seen = true;
		for ( double* v : { &g.forward, &g.lift, &g.x, &g.y, &g.vx, &g.vy, &g.vup } )
		{
			*v = r.f64();
			if ( !std::isfinite(*v) ) { return; }
		}
		if ( !r.ok || multiplayer != CLIENT || kind > 2 || ( kind == 1 && !g.carrier ) ) { return; }
		if ( kind == 0 ) { letGo(uid); return; }
		s_freed.erase(uid);
		s_grabs[uid] = g;
	}

	void tick()   // online only
	{
		for ( auto it = s_freed.begin(); it != s_freed.end(); )
		{
			if ( Entity* e = entityFor(it->first) ) { e->flags[PASSABLE] = it->second.passable; }
			it = ticks >= it->second.until ? s_freed.erase(it) : std::next(it);
		}
		for ( auto it = s_grabs.begin(); it != s_grabs.end(); )
		{
			const std::uint32_t uid = it->first;
			Grab& g = it->second;
			++it;
			Entity* my = entityFor(uid);
			if ( multiplayer != CLIENT )
			{
				if ( !my ) { letGo(uid); }
				else if ( g.carrier && ticks % TICKS_PER_SECOND == 0 ) { tell(uid, &g); }   // for a joiner whose floor was still loading
				continue;
			}
			if ( !my || my->behavior != &actMonster ) { continue; }
			hide(*my, g);
			if ( g.carrier )
			{
				if ( Entity* carrier = entityFor(g.carrier) ) { inHands(*my, *carrier, g); }
				continue;
			}
			if ( !wall(g.x + g.vx, g.y + g.vy, 3.0) ) { g.x += g.vx; g.y += g.vy; }
			moveTo(*my, g.x, g.y);
			fall(g);
			g.lift = std::max(0.0, g.lift);   // the host says when it is down
		}
	}

	void hello(int player)
	{
		for ( const auto& kv : s_grabs ) { SAMNet::sendToClient(player, OP_GRAB, grabBody(kv.first, &kv.second)); }
	}

	struct Hooks { Hooks() { SAMNet::onClientOp(OP_GRAB, &onGrabOp); } };
	Hooks s_hooks;
	SAMNet::TickHook s_tickHook(&tick);
	SAMNet::ClearHook s_clearHook(&SAMGrab::onFloorChange);
	SAMNet::HelloHook s_helloHook(&hello);
	SAMNet::ForgetHook s_forgetHook(&SAMGrab::onFloorChange);
}

void SAMGrab::onFloorChange() { s_grabs.clear(); s_freed.clear(); }

bool SAMGrab::holds(std::uint32_t uid) { return !s_grabs.empty() && s_grabs.count(uid) > 0; }

std::uint32_t SAMGrab::carriedBy(std::uint32_t carrier)
{
	for ( const auto& kv : s_grabs ) { if ( carrier && kv.second.carrier == carrier && entityFor(kv.first) ) { return kv.first; } }
	return 0;
}

double SAMGrab::lift(const Entity* e)
{
	if ( s_grabs.empty() || !e ) { return 0.0; }
	auto it = s_grabs.find((std::uint32_t)e->getUID());
	if ( it == s_grabs.end() && e->parent && SAMColors::partOfParent(e) ) { it = s_grabs.find((std::uint32_t)e->parent); }
	return it == s_grabs.end() ? 0.0 : it->second.lift;
}

bool SAMGrab::carry(std::uint32_t carrier, std::uint32_t uid, double forward, double up, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	Entity* who = creature(carrier);
	Entity* what = creature(uid);
	if ( !who ) { why = "uid " + std::to_string(carrier) + " is no living creature or player that could carry."; return false; }
	if ( !what || what->behavior != &actMonster ) { why = "uid " + std::to_string(uid) + " is no living creature. A player cannot be carried."; return false; }
	if ( !( forward >= 0.0 && forward <= 3.0 ) || !( up >= -0.5 && up <= 1.0 ) ) { why = "forward must be 0 to 3 tiles and up -0.5 to 1."; return false; }
	const auto old = s_grabs.find(uid);
	const std::uint32_t had = carriedBy(carrier);
	if ( who == what || carriedBy(uid) || ( had && had != uid ) || holds(carrier)
		|| ( old != s_grabs.end() && old->second.carrier && old->second.carrier != carrier ) )
	{
		why = "one creature in one pair of hands: it is carried by someone else already, carries something itself, or the carrier's hands are full.";
		return false;
	}
	Grab& g = s_grabs[uid];
	hide(*what, g);
	g.carrier = carrier;
	g.by = carrier;
	g.forward = forward * TILE;
	g.lift = up * TILE;
	inHands(*what, *who, g);
	tell(uid, &g);
	return true;
}

bool SAMGrab::putDown(std::uint32_t uid, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	const auto it = s_grabs.find(uid);
	if ( it == s_grabs.end() || !it->second.carrier ) { why = "nobody carries uid " + std::to_string(uid) + "."; return false; }
	Grab& g = it->second;
	g.carrier = 0;
	g.vx = g.vy = g.vup = 0.0;
	g.told = true;
	tell(uid, &g);
	return true;
}

bool SAMGrab::throwAt(std::uint32_t uid, double yaw, double speed, double up, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	Entity* what = creature(uid);
	if ( !what || what->behavior != &actMonster ) { why = "uid " + std::to_string(uid) + " is no living creature. A player cannot be thrown: sam_apply_force pushes one."; return false; }
	if ( !std::isfinite(yaw) || !( speed >= 0.0 && speed <= MAX_SPEED ) || !( up >= 0.0 && up <= MAX_SPEED ) ) { why = "the speed and up must be 0 to 30 tiles a second."; return false; }
	Grab& g = s_grabs[uid];
	hide(*what, g);
	if ( !g.carrier ) { g.by = 0; }
	g.carrier = 0;
	g.told = false;
	g.x = what->x;
	g.y = what->y;
	g.vx = std::cos(yaw) * speed * TILE / TICKS;
	g.vy = std::sin(yaw) * speed * TILE / TICKS;
	g.vup = up * TILE / TICKS;
	tell(uid, &g);
	return true;
}

void SAMGrab::act(Entity* my, Stat* myStats)
{
	if ( s_grabs.empty() ) { return; }
	const std::uint32_t uid = (std::uint32_t)my->getUID();
	const auto it = s_grabs.find(uid);
	if ( it == s_grabs.end() ) { return; }
	if ( myStats->HP <= 0 ) { letGo(uid); return; }
	Grab& g = it->second;
	hide(*my, g);
	if ( g.carrier )
	{
		Entity* carrier = creature(g.carrier);
		if ( carrier ) { inHands(*my, *carrier, g); return; }
		std::string why;
		putDown(uid, why);   // it falls where it is
	}
	fly(*my, uid, g);
}
