/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_tuning.cpp
	Desc: numbers a mod puts on one player or one creature. See sam_tuning.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_tuning.hpp"
#include "sam_colors.hpp"   // partOfParent
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "player.hpp"
#include "net.hpp"

#include <algorithm>
#include <climits>
#include <map>

namespace
{
	constexpr std::uint8_t OP_SCALE = SAMNet::Op::EntityFirst + 7;
	constexpr std::uint8_t OP_PLAYER = SAMNet::Op::EntityFirst + 8;
	constexpr double FLOOR_Z = 7.5;   // where feet stand; z grows downwards

	struct Row
	{
		double v[SAMTuning::WHICH_COUNT] = { 1.0, 1.0, 1.0, 1.0, 1.0 };
		double owed = 0.0;   // the part of a swing step not given yet
	};
	Row s_rows[MAXPLAYERS];

	std::map<std::uint32_t, double> s_scales;
	std::uint64_t s_floor = 0;   // client: the floor the table belongs to

	std::uint64_t floorKey()
	{
		return ((std::uint64_t)(std::uint32_t)mapseed << 32) | ((std::uint64_t)(currentlevel & 0xFFFF) << 1) | (secretlevel ? 1u : 0u);
	}

	Entity* entityFor(std::uint32_t uid)
	{
		return ( uid == 0 || uid > 0x7FFFFFFFu ) ? nullptr : uidToEntity((Sint32)uid);
	}

	std::string scaleBody(std::uint32_t uid, double scale)
	{
		SAMNet::Writer w;
		w.u32(uid);
		w.f64(scale);
		return w.buf;
	}

	std::string playerBody(int player, int which)
	{
		SAMNet::Writer w;
		w.u8((std::uint8_t)player);
		w.u8((std::uint8_t)which);
		w.f64(s_rows[player].v[which]);
		return w.buf;
	}

	void sendAll(std::uint8_t op, const std::string& b)
	{
		if ( multiplayer != SERVER ) { return; }
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			SAMNet::sendToClient(c, op, b);
		}
	}

	bool inRange(int which, double v)
	{
		return which == SAMTuning::ATTACK_SPEED ? ( v >= 0.25 && v <= 4.0 ) : ( v >= 0.0 && v <= 10.0 );   // false for NaN
	}
	bool scaleInRange(double s) { return s >= 0.2 && s <= 5.0; }

	void onPlayerOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const int player = r.u8(), which = r.u8();
		const double v = r.f64();
		if ( !r.ok || multiplayer != CLIENT || player >= MAXPLAYERS || which >= SAMTuning::WHICH_COUNT || !inRange(which, v) ) { return; }
		s_rows[player].v[which] = v;
	}

	void onScaleOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const double scale = r.f64();
		if ( !r.ok || multiplayer != CLIENT || !scaleInRange(scale) ) { return; }
		if ( s_floor != floorKey() ) { s_scales.clear(); }
		s_floor = floorKey();
		if ( scale == 1.0 ) { s_scales.erase(uid); } else { s_scales[uid] = scale; }
	}

	void tick()
	{
		if ( s_scales.empty() ) { return; }
		if ( multiplayer == CLIENT )
		{
			if ( s_floor != floorKey() ) { s_scales.clear(); }   // as in sam_colors.cpp
			return;
		}
		for ( auto it = s_scales.begin(); it != s_scales.end(); )
		{
			if ( entityFor(it->first) ) { ++it; continue; }
			sendAll(OP_SCALE, scaleBody(it->first, 1.0));
			it = s_scales.erase(it);
		}
	}

	void hello(int player)
	{
		for ( const auto& kv : s_scales ) { SAMNet::sendToClient(player, OP_SCALE, scaleBody(kv.first, kv.second)); }
		for ( int p = 0; p < MAXPLAYERS; ++p )
		{
			for ( int w = 0; w < SAMTuning::WHICH_COUNT; ++w )
			{
				if ( s_rows[p].v[w] != 1.0 ) { SAMNet::sendToClient(player, OP_PLAYER, playerBody(p, w)); }
			}
		}
	}

	void clearAll()   // a run began or ended
	{
		s_scales.clear();
		for ( Row& r : s_rows ) { r = Row(); }
	}

	struct Hooks
	{
		Hooks() { SAMNet::onClientOp(OP_SCALE, &onScaleOp); SAMNet::onClientOp(OP_PLAYER, &onPlayerOp); }
	};
	Hooks s_hooks;
	SAMNet::TickHook s_tickHook(&tick);
	SAMNet::ClearHook s_clearHook(&clearAll);
	SAMNet::HelloHook s_helloHook(&hello);
	SAMNet::ForgetHook s_forgetHook(&clearAll);
}

double SAMTuning::get(int player, Which which)
{
	return ( player < 0 || player >= MAXPLAYERS ) ? 1.0 : s_rows[player].v[which];
}

bool SAMTuning::allows(int player, Which which, double value, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( player < 0 || player >= MAXPLAYERS ) { why = "there is no player " + std::to_string(player) + "."; return false; }
	if ( !inRange(which, value) ) { why = which == ATTACK_SPEED ? "the speed must be 0.25 to 4." : "the number must be 0 to 10."; return false; }
	return true;
}

bool SAMTuning::set(int player, Which which, double value, std::string& why)
{
	if ( !allows(player, which, value, why) ) { return false; }
	if ( s_rows[player].v[which] == value ) { return true; }
	s_rows[player].v[which] = value;
	sendAll(OP_PLAYER, playerBody(player, which));
	return true;
}

int SAMTuning::swingSteps(int player)
{
	Row& r = s_rows[player];
	if ( r.v[ATTACK_SPEED] == 1.0 ) { return 1; }
	r.owed += r.v[ATTACK_SPEED];
	const int steps = (int)r.owed;
	r.owed -= steps;
	return steps;
}

double SAMTuning::attackSpeedOf(const Stat* who)
{
	for ( int i = 0; i < MAXPLAYERS; ++i )
	{
		if ( stats[i] == who ) { return s_rows[i].v[ATTACK_SPEED]; }
	}
	return 1.0;
}

int SAMTuning::hungerTicks(const Stat* who, int ticks)
{
	for ( int i = 0; i < MAXPLAYERS; ++i )
	{
		if ( stats[i] != who || s_rows[i].v[HUNGER_RATE] == 1.0 ) { continue; }
		const double rate = s_rows[i].v[HUNGER_RATE];
		return rate <= 0.0 ? INT_MAX : (int)std::min(1.0e9, std::max(1.0, ticks / rate));
	}
	return ticks;
}

int SAMTuning::price(int player, Which which, int gold)
{
	const double k = get(player, which);
	return k == 1.0 ? gold : (int)std::min(1.0e9, gold * k);
}

bool SAMTuning::setBodyScale(std::uint32_t uid, double scale, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( !entityFor(uid) ) { why = "uid " + std::to_string(uid) + " names nothing."; return false; }
	if ( !scaleInRange(scale) ) { why = "the scale must be 0.2 to 5."; return false; }
	if ( bodyScale(uid) == scale ) { return true; }
	if ( scale == 1.0 ) { s_scales.erase(uid); } else { s_scales[uid] = scale; }
	sendAll(OP_SCALE, scaleBody(uid, scale));
	return true;
}

double SAMTuning::bodyScale(std::uint32_t uid)
{
	const auto it = s_scales.find(uid);
	return it == s_scales.end() ? 1.0 : it->second;
}

bool SAMTuning::scaleModel(const Entity* e, double& x, double& y, double& z, double& scale)
{
	if ( s_scales.empty() || !e ) { return false; }
	const Entity* whole = e;
	double s = bodyScale((std::uint32_t)e->getUID());
	if ( s == 1.0 && e->parent && SAMColors::partOfParent(e) )
	{
		whole = entityFor((std::uint32_t)e->parent);
		s = bodyScale((std::uint32_t)e->parent);
	}
	if ( s == 1.0 || !whole ) { return false; }
	x = whole->x + (x - whole->x) * s;
	y = whole->y + (y - whole->y) * s;
	z = FLOOR_Z + (z - FLOOR_Z) * s;
	scale = s;
	return true;
}

void SAMTuning::onFloorChange() { s_scales.clear(); }
