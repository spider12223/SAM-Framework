/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_shots.cpp
	Desc: shots that bounce, chase, pierce, circle, return and fall; and a glow. See sam_shots.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_shots.hpp"
#include "sam_bodies.hpp"       // the model a machine draws for an entity
#include "sam_logger.hpp"
#include "sam_models.hpp"
#include "sam_lua_runtime.hpp"  // dispatchProjectileHit
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "collision.hpp"
#include "player.hpp"
#include "net.hpp"
#include "light.hpp"
#include "monster.hpp"
#include "magic/magic.hpp"      // spawnMagicParticle

#include <algorithm>
#include <cmath>
#include <map>
#include <unordered_map>
#include <vector>

namespace
{
	constexpr std::uint8_t OP_GLOW = SAMNet::Op::EntityFirst + 9;
	constexpr std::uint8_t F_SET = 1u << 0, F_BRIGHT = 1u << 1;
	constexpr double PIX = 3.14159265358979323846;
	constexpr double FLOOR_Z = 7.5;       // where a falling shot lands
	constexpr double OVERHEAD_Z = -11.0;  // above this it passes over everybody
	constexpr double REACH = 2.0;         // a shot is a point; this is how wide it feels

	struct Rule
	{
		int bounces = 0, pierce = 0;
		double homing = 0.0, range = 128.0;       // radians a tick, world pixels
		bool friends = false, returns = false, back = false, ghost = false;   // ghost: walls do not stop it
		double orbit = 0.0, angle = 0.0, fall = 0.0;
		int turnBack = 0;                         // a returning shot turns when this much life is left
		std::vector<Uint32> struck;               // creatures it has gone through
	};
	std::unordered_map<Uint32, Rule> s_rules;

	struct Glow
	{
		std::string light, spark;   // spark: the model of its sparks, by name; empty: its own
		std::uint8_t sparks = 0;
		bool bright = true;
		light_t* lit = nullptr;   // this machine's
		int tx = -1, ty = -1;
		Uint32 since = 0;
	};
	std::map<std::uint32_t, Glow> s_glows;
	std::uint64_t s_floor = 0;   // client: the floor the table belongs to

	std::uint64_t floorKey()
	{
		return ((std::uint64_t)(std::uint32_t)mapseed << 32) | ((std::uint64_t)(currentlevel & 0xFFFF) << 1) | (secretlevel ? 1u : 0u);
	}

	Entity* entityFor(std::uint32_t uid)
	{
		if ( uid == 0 || uid > 0x7FFFFFFFu ) { return nullptr; }
		return uidToEntity((Sint32)uid);
	}

	bool solid(double x, double y)
	{
		const int tx = (int)std::floor(x / 16.0), ty = (int)std::floor(y / 16.0);
		if ( tx < 0 || ty < 0 || tx >= (int)map.width || ty >= (int)map.height ) { return true; }
		return map.tiles[OBSTACLELAYER + ty * MAPLAYERS + tx * MAPLAYERS * map.height] != 0;
	}

	bool clearLine(double x1, double y1, double x2, double y2)
	{
		const double dx = x2 - x1, dy = y2 - y1;
		const int steps = std::max(1, (int)(std::sqrt(dx * dx + dy * dy) / 6.0));
		for ( int i = 1; i < steps; ++i )
		{
			if ( solid(x1 + dx * i / steps, y1 + dy * i / steps) ) { return false; }
		}
		return true;
	}

	bool isCreature(const Entity* e) { return e->behavior == &actMonster || e->behavior == &actPlayer; }

	bool wasStruck(const Rule& r, const Entity* e)
	{
		return std::find(r.struck.begin(), r.struck.end(), e->getUID()) != r.struck.end();
	}

	void head(Entity* my, double vx, double vy)
	{
		my->fskill[2] = vx;
		my->fskill[3] = vy;
		// What clients reckon with between updates; ENTU packs it as (Sint16)(v * 32).
		my->vel_x = std::max(-1023.0, std::min(1023.0, vx));
		my->vel_y = std::max(-1023.0, std::min(1023.0, vy));
		if ( vx != 0.0 || vy != 0.0 ) { my->yaw = std::atan2(vy, vx); }
	}

	// A sudden turn: clients would fly on for up to six ticks, through the wall.
	void sendNow(Entity* my)
	{
		if ( multiplayer != SERVER ) { return; }
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( !client_disconnected[c] && players[c] && !players[c]->isLocalPlayer() ) { sendEntityUDP(my, c, false); }
		}
	}

	void gone(Uint32 uid)
	{
		s_rules.erase(uid);
		Entity* e = entityFor(uid);
		if ( e && e->mynode ) { list_RemoveNode(e->mynode); }
	}

	// Tell the scripts. A handler may remove the shot, spawn others or change its rules, so the
	// caller touches neither `my` nor its rules afterwards.
	void tell(Entity* my, Entity* struck, bool fliesOn)
	{
		SAMLua::dispatchProjectileHit(my->getUID(), struck ? struck->getUID() : 0,
			(int)std::floor(my->x / 16.0), (int)std::floor(my->y / 16.0), my->skill[17], fliesOn);
	}

	void finish(Entity* my, Entity* struck)
	{
		const Uint32 uid = my->getUID();
		tell(my, struck, false);
		gone(uid);
	}

	void turnBack(Rule& r)
	{
		r.back = true;
		r.struck.clear();
	}

	Entity* prey(const Entity* my, const Rule& r, Entity* owner)
	{
		Entity* best = nullptr;
		double nearest = r.range * r.range;
		for ( node_t* n = map.creatures->first; n; n = n->next )
		{
			Entity* e = (Entity*)n->element;
			if ( !e || (Uint32)my->parent == e->getUID() || !isCreature(e) ) { continue; }
			const double dx = e->x - my->x, dy = e->y - my->y, d = dx * dx + dy * dy;
			if ( d >= nearest || wasStruck(r, e) ) { continue; }
			const Stat* st = e->getStats();
			if ( !st || st->HP <= 0 || e->isInertMimic() ) { continue; }   // chasing a mimic would give it away
			if ( owner ? !owner->checkEnemy(e) : e->behavior == &actPlayer ) { continue; }
			if ( !r.ghost && !clearLine(my->x, my->y, e->x, e->y) ) { continue; }
			nearest = d;
			best = e;
		}
		return best;
	}

	bool readOptions(const SamValue& o, std::string& why)
	{
		if ( !o.isMap() ) { why = "the options must be a table."; return false; }
		for ( const char* k : { "bounces", "pierce", "homing", "homing_range", "orbit", "height", "fall", "owner", "skip", "angle", "speed", "damage", "lifetime" } )
		{
			if ( o.wrongType(k, SamValue::Type::Num) ) { why = std::string(k) + " must be a number."; return false; }
			if ( !std::isfinite(o.real(k, 0.0)) ) { why = std::string(k) + " must be a real number."; return false; }
		}
		for ( const char* k : { "friends", "returns", "through_walls" } )
		{
			if ( o.wrongType(k, SamValue::Type::Bool) ) { why = std::string(k) + " must be true or false."; return false; }
		}
		return true;
	}

	double clampTo(double v, double lo, double hi) { return std::max(lo, std::min(hi, v)); }
}

bool SAMShots::configure(Entity* my, const SamValue& o, bool fresh, std::string& why)
{
	if ( !readOptions(o, why) ) { return false; }
	Rule& r = s_rules[my->getUID()];
	r.bounces = (int)clampTo(o.real("bounces", r.bounces), 0, 1000);
	r.pierce = (int)clampTo(o.real("pierce", r.pierce), 0, 1000);
	if ( o.get("pierce") ) { r.struck.clear(); }   // told again: the ones it went through count again
	if ( o.get("skip") ) { r.struck.push_back((Uint32)std::max(0LL, o.whole("skip", 0))); }
	r.homing = clampTo(o.real("homing", r.homing), 0, PIX);
	r.range = clampTo(o.real("homing_range", r.range / 16.0), 0, 64) * 16.0;
	r.friends = o.flag("friends", r.friends);
	r.ghost = o.flag("through_walls", r.ghost);
	const bool circled = r.orbit > 0.0;
	r.orbit = clampTo(o.real("orbit", r.orbit / 16.0), 0, 16) * 16.0;
	r.fall = clampTo(o.real("fall", r.fall), 0, 16);
	if ( o.get("height") ) { my->z = clampTo(o.real("height", 0), -64, FLOOR_Z); }
	if ( o.get("owner") )
	{
		Entity* owner = entityFor((std::uint32_t)std::max(0LL, o.whole("owner", 0)));
		if ( !owner ) { why = "owner names nothing."; if ( fresh ) { s_rules.erase(my->getUID()); } return false; }
		my->parent = owner->getUID();
	}
	if ( !fresh )
	{
		if ( o.get("damage") ) { my->skill[17] = (int)clampTo(o.real("damage", 0), 0, 100000); }
		if ( o.get("lifetime") ) { my->skill[18] = (int)clampTo(o.real("lifetime", 100), 1, 1000); }
		if ( o.get("angle") || o.get("speed") )
		{
			const double vx = my->fskill[2], vy = my->fskill[3];
			const double angle = o.real("angle", (vx != 0.0 || vy != 0.0) ? std::atan2(vy, vx) : my->yaw);
			const double speed = clampTo(o.real("speed", std::sqrt(vx * vx + vy * vy)), 0, 256);
			head(my, std::cos(angle) * speed, std::sin(angle) * speed);
			my->yaw = angle;   // a shot that stands still still points somewhere
			sendNow(my);
		}
	}
	if ( const SamValue* v = o.get("returns") ) { r.returns = v->b; r.turnBack = my->skill[18] / 2; }
	if ( r.orbit > 0.0 && !circled ) { r.angle = my->yaw; }   // a new radius keeps its place on the circle
	return true;
}

void SAMShots::strike(Entity* my, Entity* struck, int dmg)
{
	Stat* hitstats = struck->getStats();
	if ( dmg <= 0 || !hitstats ) { return; }
	Entity* owner = my->parent ? uidToEntity((Sint32)my->parent) : nullptr;
	struck->modHP(-dmg);
	// modHP installs a generic "mysterious causes" death message, so say what
	// actually happened whether or not the shooter is still around -- an
	// unowned or monster-fired shot used to leave the victim's death unexplained.
	struck->setObituary("was shot down.");

	// Attribute the hit the way the engine attributes an arrow (actarrow.cpp:1272
	// and :1288). Without this a projectile kill granted NO experience, no
	// compendium credit, and left the victim placidly unaware of who shot it --
	// so a mod's ranged enemy could be farmed for free, and a mod's ranged weapon
	// levelled nothing.
	if ( !owner ) { return; }
	hitstats->killer_uid = owner->getUID();   // on_monster_died's killer
	if ( hitstats->HP <= 0 )
	{
		owner->awardXP(struck, true, true);
	}
	else if ( struck->behavior == &actMonster )
	{
		// The trailing type test is the engine's boss guard, applied by every
		// other damage source in the game (actarrow.cpp:1286 and eleven more).
		// Bosses between LICH and SHOPKEEPER run their own scripted state
		// machines, and forcing an attack target yanks them out of it -- so a
		// mod projectile could break a Lich, Minotaur or Devil fight.
		if ( struck->monsterAlertBeforeHit(owner)
			&& struck->monsterState != MONSTER_STATE_ATTACK
			&& ( hitstats->type < LICH || hitstats->type >= SHOPKEEPER ) )
		{
			struck->monsterAcquireAttackTarget(*owner, MONSTER_STATE_PATH, true);
		}
	}
}

bool SAMShots::fly(Entity* my)
{
	const Uint32 uid = my->getUID();
	auto it = s_rules.find(uid);
	if ( it == s_rules.end() ) { return false; }
	Rule& r = it->second;
	Entity* owner = my->parent ? entityFor((Uint32)my->parent) : nullptr;

	double vx = my->fskill[2], vy = my->fskill[3];
	const double speed = std::sqrt(vx * vx + vy * vy);

	if ( r.fall > 0.0 && (my->z += r.fall) >= FLOOR_Z )
	{
		my->z = FLOOR_Z;
		finish(my, nullptr);
		return true;
	}
	if ( r.orbit > 0.0 )
	{
		if ( !owner ) { gone(uid); return true; }
		r.angle += speed / r.orbit;
		vx = owner->x + std::cos(r.angle) * r.orbit - my->x;
		vy = owner->y + std::sin(r.angle) * r.orbit - my->y;
		// Clients reckon along the circle's edge; the heading itself keeps the speed the script gave.
		my->vel_x = -std::sin(r.angle) * speed;
		my->vel_y = std::cos(r.angle) * speed;
		my->yaw = r.angle + PIX / 2;
	}
	else
	{
		if ( r.returns && !r.back && my->skill[18] <= r.turnBack ) { turnBack(r); }
		if ( r.back )
		{
			const double dx = owner ? owner->x - my->x : 0, dy = owner ? owner->y - my->y : 0, d = std::sqrt(dx * dx + dy * dy);
			if ( !owner || d <= std::max(10.0, speed) ) { gone(uid); return true; }   // caught
			vx = dx / d * speed;
			vy = dy / d * speed;
			head(my, vx, vy);
		}
		else if ( r.homing > 0.0 && speed > 0.0 )
		{
			if ( const Entity* e = prey(my, r, owner) )
			{
				const double now = std::atan2(vy, vx);
				double turn = std::remainder(std::atan2(e->y - my->y, e->x - my->x) - now, 2 * PIX);
				turn = clampTo(turn, -r.homing, r.homing);
				vx = std::cos(now + turn) * speed;
				vy = std::sin(now + turn) * speed;
				head(my, vx, vy);
			}
		}
	}

	if ( r.ghost && !r.back && r.orbit <= 0.0 && (my->x < 0 || my->y < 0 || my->x >= map.width * 16.0 || my->y >= map.height * 16.0) )
	{
		finish(my, nullptr);   // out of the map
		return true;
	}
	const bool ghostly = r.back || r.orbit > 0.0 || r.ghost;   // on its own track: walls and furniture do not count
	const int steps = std::min(64, std::max(1, (int)std::ceil(std::sqrt(vx * vx + vy * vy) / 4.0)));
	const double dx = vx / steps, dy = vy / steps;
	std::vector<Entity*> close;
	if ( my->z > OVERHEAD_Z )
	{
		const int around = 2 + (int)(std::sqrt(vx * vx + vy * vy) / 16.0);
		for ( list_t* l : TileEntityList.getEntitiesWithinRadiusAroundEntity(my, around) )
		{
			for ( node_t* n = l ? l->first : nullptr; n; n = n->next )
			{
				Entity* e = (Entity*)n->element;
				if ( !e || e == my || e->flags[PASSABLE] || (Uint32)my->parent == e->getUID() ) { continue; }
				if ( ghostly && !isCreature(e) ) { continue; }
				if ( isCreature(e) )
				{
					if ( wasStruck(r, e) || (!r.friends && owner && owner->checkFriend(e)) ) { continue; }
				}
				close.push_back(e);
			}
		}
	}

	for ( int i = 0; i < steps; ++i )
	{
		if ( !ghostly )
		{
			bool wallX = dx != 0.0 && solid(my->x + dx + (dx > 0 ? 1 : -1), my->y);
			bool wallY = dy != 0.0 && solid(my->x, my->y + dy + (dy > 0 ? 1 : -1));
			if ( !wallX && !wallY && (dx != 0.0 || dy != 0.0) && solid(my->x + dx, my->y + dy) ) { wallX = wallY = true; }   // a corner
			if ( wallX || wallY )
			{
				if ( r.bounces > 0 )
				{
					--r.bounces;
					r.struck.clear();
					head(my, wallX ? -vx : vx, wallY ? -vy : vy);
					sendNow(my);
					tell(my, nullptr, true);
				}
				else if ( r.returns ) { turnBack(r); }
				else { finish(my, nullptr); }
				return true;
			}
		}
		const double wasX = my->x;
		my->x += dx;
		my->y += dy;
		for ( Entity* e : close )
		{
			const double wide = e->sizex + REACH, deep = e->sizey + REACH;
			if ( std::fabs(my->x - e->x) >= wide || std::fabs(my->y - e->y) >= deep ) { continue; }
			if ( ghostly && solid(my->x, my->y) ) { continue; }
			if ( isCreature(e) )
			{
				const Stat* st = e->getStats();
				if ( !st || st->HP <= 0 ) { continue; }
				strike(my, e, my->skill[17]);
				const bool on = r.pierce > 0 || r.back || r.returns;
				if ( !on ) { finish(my, e); return true; }
				r.struck.push_back(e->getUID());
				if ( r.pierce > 0 ) { --r.pierce; }
				else if ( !r.back ) { turnBack(r); r.struck.push_back(e->getUID()); }
				tell(my, e, true);
				return true;   // the rest of this tick's step is not worth trusting any pointer for
			}
			if ( r.bounces > 0 )
			{
				--r.bounces;
				const bool side = std::fabs(wasX - e->x) >= wide;   // came in from the left or the right
				my->x -= dx;
				my->y -= dy;
				head(my, side ? -vx : vx, side ? vy : -vy);
				sendNow(my);
				tell(my, e, true);
			}
			else if ( r.returns ) { turnBack(r); }
			else { finish(my, e); }
			return true;
		}
	}
	return true;
}

// ------------------------------------------------------------------------------------- the glow

namespace
{
	std::string body(std::uint32_t uid, const Glow* g)
	{
		SAMNet::Writer w;
		w.u32(uid);
		w.u8(g ? (std::uint8_t)(F_SET | (g->bright ? F_BRIGHT : 0)) : 0);
		w.u8(g ? g->sparks : 0);
		w.str8(g ? g->light : std::string());
		w.str8(g ? g->spark : std::string());
		return w.buf;
	}

	void sendAll(const std::string& b)
	{
		if ( multiplayer != SERVER ) { return; }
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			SAMNet::sendToClient(c, OP_GLOW, b);
		}
	}

	void dark(Glow& g)
	{
		if ( g.lit ) { list_RemoveNode(g.lit->node); }
		g.lit = nullptr;
		g.tx = g.ty = -1;
	}

	void put(std::uint32_t uid, Glow g)
	{
		auto it = s_glows.find(uid);
		if ( it != s_glows.end() ) { dark(it->second); }
		g.since = ticks;
		s_glows[uid] = g;
	}

	void take(std::uint32_t uid)
	{
		auto it = s_glows.find(uid);
		if ( it == s_glows.end() ) { return; }
		dark(it->second);
		if ( Entity* e = entityFor(uid) ) { e->lightBonus = vec4(0.f, 0.f, 0.f, 0.f); }
		s_glows.erase(it);
	}

	// The map frees its lights itself, so a table that belongs to another floor is only forgotten.
	void forget() { s_glows.clear(); }

	void onGlowOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const std::uint8_t flags = r.u8();
		Glow g;
		g.sparks = r.u8();
		g.light = r.str8();
		g.spark = r.str8();
		g.bright = (flags & F_BRIGHT) != 0;
		if ( !r.ok || multiplayer != CLIENT || uid == 0 || uid > 0x7FFFFFFFu ) { return; }
		if ( s_floor != floorKey() ) { forget(); s_floor = floorKey(); }
		if ( flags & F_SET ) { put(uid, g); } else { take(uid); }
	}

	void hello(int player)
	{
		for ( auto& kv : s_glows ) { SAMNet::sendToClient(player, OP_GLOW, body(kv.first, &kv.second)); }
	}

	void clearAll() { forget(); s_rules.clear(); }   // a game ended

	struct Hooks { Hooks() { SAMNet::onClientOp(OP_GLOW, &onGlowOp); } };
	Hooks s_hooks;
	SAMNet::ClearHook s_clearHook(&clearAll);
	SAMNet::HelloHook s_helloHook(&hello);
	SAMNet::ForgetHook s_forgetHook(&clearAll);
}

bool SAMShots::setGlow(std::uint32_t uid, const SamValue& o, const std::string& ns, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( !entityFor(uid) ) { why = "uid " + std::to_string(uid) + " names nothing."; return false; }
	if ( o.isNil() )
	{
		if ( s_glows.count(uid) ) { take(uid); sendAll(body(uid, nullptr)); }
		return true;
	}
	if ( !o.isMap() ) { why = "the options must be a table { light, sparks, spark, bright }."; return false; }
	if ( o.wrongType("light", SamValue::Type::Str) ) { why = "light must be the name of one of the game's lights."; return false; }
	if ( o.wrongType("sparks", SamValue::Type::Num) ) { why = "sparks must be a number: ticks between two sparks."; return false; }
	if ( o.wrongType("spark", SamValue::Type::Str) ) { why = "spark must be the name of a model."; return false; }
	if ( o.wrongType("bright", SamValue::Type::Bool) ) { why = "bright must be true or false."; return false; }
	Glow g;
	g.light = o.str("light", "");
	if ( !g.light.empty() )
	{
		light_t* probe = addLight(1, 1, g.light.c_str());
		if ( !probe ) { why = "the game has no light called \"" + g.light + "\" (data/lights.json lists them)."; return false; }
		list_RemoveNode(probe->node);
	}
	g.spark = o.str("spark", "");
	if ( !g.spark.empty() )
	{
		if ( SAMModels::modelIndexForId(g.spark) < 0 ) { g.spark = ns + ":" + g.spark; }
		if ( SAMModels::modelIndexForId(g.spark) < 0 ) { why = "no model is called \"" + o.str("spark", "") + "\"."; return false; }
	}
	g.sparks = (std::uint8_t)clampTo(o.real("sparks", 0), 0, 250);
	g.bright = o.flag("bright", true);
	put(uid, g);
	sendAll(body(uid, &g));
	return true;
}

void SAMShots::tick()
{
	if ( !s_rules.empty() && ticks % 50 == 0 )   // shots something else removed
	{
		for ( auto it = s_rules.begin(); it != s_rules.end(); ) { if ( entityFor(it->first) ) { ++it; } else { it = s_rules.erase(it); } }
	}
	if ( s_glows.empty() ) { return; }
	if ( multiplayer == CLIENT && s_floor != floorKey() ) { forget(); return; }
	for ( auto it = s_glows.begin(); it != s_glows.end(); )
	{
		Glow& g = it->second;
		Entity* e = entityFor(it->first);
		if ( !e )
		{
			// On a client the glow can arrive before the thing that glows.
			if ( multiplayer == CLIENT && !g.lit && ticks - g.since < 100 ) { ++it; continue; }
			dark(g);
			it = s_glows.erase(it);
			continue;
		}
		if ( g.bright ) { e->lightBonus = vec4(0.5f, 0.5f, 0.5f, 0.f); }
		const int tx = (int)(e->x / 16.0), ty = (int)(e->y / 16.0);
		if ( !g.light.empty() && (tx != g.tx || ty != g.ty) )   // only when it reaches another tile: a light is not cheap
		{
			dark(g);
			g.lit = addLight(tx, ty, g.light.c_str());
			g.tx = tx;
			g.ty = ty;
		}
		if ( g.sparks && ticks % g.sparks == 0 && !e->flags[INVISIBLE] )
		{
			if ( Entity* p = spawnMagicParticle(e) )
			{
				const int own = g.spark.empty() ? -1 : SAMModels::modelIndexForId(g.spark);
				const int drawn = own > 0 ? own : SAMBodies::modelForEntity(e);
				if ( drawn > 0 ) { p->sprite = drawn; }
				p->scalex = p->scaley = p->scalez = 0.55 * (own > 0 ? 1.0 : e->scalex);
				p->lightBonus = e->lightBonus;
			}
		}
		++it;
	}
}

void SAMShots::onFloorChange() { clearAll(); }

int SAMShots::glows() { return (int)s_glows.size(); }
