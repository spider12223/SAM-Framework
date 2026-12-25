/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_colors.cpp
	Desc: a mod's colour on one entity. See sam_colors.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_colors.hpp"
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "entity.hpp"
#include "player.hpp"
#include "net.hpp"
#include "monster.hpp"      // actMonster
#include "magic/magic.hpp"  // actMagicParticle: a flame's embers

#include <algorithm>
#include <map>

namespace
{
	constexpr std::uint8_t OP_COLOR = SAMNet::Op::EntityFirst + 5;
	constexpr std::uint8_t F_SET = 1u << 0, F_MODEL = 1u << 1, F_FIRE = 1u << 2, F_FILL = 1u << 3;

	std::map<std::uint32_t, SAMColors::Color> s_colors;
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

	const SAMColors::Color* find(std::uint32_t uid)
	{
		if ( s_colors.empty() || uid == 0 ) { return nullptr; }
		auto it = s_colors.find(uid);
		return it == s_colors.end() ? nullptr : &it->second;
	}

	std::string body(std::uint32_t uid, const SAMColors::Color* c)
	{
		SAMNet::Writer w;
		w.u32(uid);
		w.u8(c ? (std::uint8_t)(F_SET | (c->model ? F_MODEL : 0) | (c->fire ? F_FIRE : 0) | (c->fill ? F_FILL : 0)) : 0);
		w.u32(c ? c->rgba : 0);
		return w.buf;
	}

	void sendAll(const std::string& b)
	{
		if ( multiplayer != SERVER ) { return; }
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			SAMNet::sendToClient(c, OP_COLOR, b);
		}
	}

	void onColorOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const std::uint8_t flags = r.u8();
		const std::uint32_t rgba = r.u32();
		if ( !r.ok || multiplayer != CLIENT || uid == 0 || uid > 0x7FFFFFFFu ) { return; }
		if ( !(flags & F_SET) ) { s_colors.erase(uid); return; }
		SAMColors::Color c;
		c.rgba = rgba;
		c.model = (flags & F_MODEL) != 0;
		c.fire = (flags & F_FIRE) != 0;
		c.fill = (flags & F_FILL) != 0;
		if ( s_floor != floorKey() ) { s_colors.clear(); }   // the first colour of a new floor
		s_colors[uid] = c;
		s_floor = floorKey();
	}

	void tick()
	{
		if ( s_colors.empty() ) { return; }
		if ( multiplayer == CLIENT )
		{
			// The host clears in onFloorChange; each machine drops its own table, so no op is needed.
			// An entity that is not here yet keeps its colour: the op may come before the entity.
			if ( s_floor != floorKey() ) { s_colors.clear(); }
			return;
		}
		for ( auto it = s_colors.begin(); it != s_colors.end(); )
		{
			if ( entityFor(it->first) ) { ++it; continue; }
			sendAll(body(it->first, nullptr));
			it = s_colors.erase(it);
		}
	}

	void hello(int player)
	{
		for ( auto& kv : s_colors ) { SAMNet::sendToClient(player, OP_COLOR, body(kv.first, &kv.second)); }
	}

	void clearAll() { s_colors.clear(); }   // a game ended

	struct Hooks
	{
		Hooks() { SAMNet::onClientOp(OP_COLOR, &onColorOp); }
	};
	Hooks s_hooks;
	SAMNet::TickHook s_tickHook(&tick);
	SAMNet::ClearHook s_clearHook(&clearAll);
	SAMNet::HelloHook s_helloHook(&hello);

	// Is this drawn as part of its parent? A creature's limbs and gear are its bodyparts; what it drops,
	// shoots, bleeds or summons names it as parent too, and keeps its own colours. A prop has no such
	// list, so everything that names it (a chest's lid) counts.
	bool partOfParent(const Entity* e)
	{
		const Entity* parent = entityFor((std::uint32_t)e->parent);
		if ( !parent ) { return false; }
		if ( parent->behavior != &actMonster && parent->behavior != &actPlayer ) { return true; }
		return std::find(parent->bodyparts.begin(), parent->bodyparts.end(), e) != parent->bodyparts.end();
	}

	void channels(std::uint32_t rgba, float& r, float& g, float& b, float& a)
	{
		r = (float)((rgba >> 24) & 0xFF) / 255.f;
		g = (float)((rgba >> 16) & 0xFF) / 255.f;
		b = (float)((rgba >> 8) & 0xFF) / 255.f;
		a = (float)(rgba & 0xFF) / 255.f;
	}
}

void SAMColors::onFloorChange() { s_colors.clear(); }

bool SAMColors::set(std::uint32_t uid, std::uint32_t rgba, const SamValue& opts, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( !entityFor(uid) ) { why = "uid " + std::to_string(uid) + " names nothing."; return false; }
	if ( !opts.isNil() && !opts.isMap() ) { why = "the options must be a table { model, fire, mode }."; return false; }
	if ( opts.wrongType("model", SamValue::Type::Bool) ) { why = "model must be true or false."; return false; }
	if ( opts.wrongType("fire", SamValue::Type::Bool) ) { why = "fire must be true or false."; return false; }
	if ( opts.wrongType("mode", SamValue::Type::Str) ) { why = "mode must be \"tint\" or \"fill\"."; return false; }
	Color c;
	c.rgba = rgba;
	c.model = opts.flag("model", true);
	c.fire = opts.flag("fire", true);
	const std::string mode = opts.str("mode", "tint");
	if ( mode != "tint" && mode != "fill" ) { why = "mode must be \"tint\" or \"fill\", not \"" + mode + "\"."; return false; }
	c.fill = mode == "fill";
	if ( !c.model && !c.fire ) { why = "model and fire are both off: there is nothing to colour."; return false; }
	s_colors[uid] = c;
	sendAll(body(uid, &c));
	return true;
}

bool SAMColors::clear(std::uint32_t uid, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( !entityFor(uid) ) { why = "uid " + std::to_string(uid) + " names nothing."; return false; }
	if ( s_colors.erase(uid) ) { sendAll(body(uid, nullptr)); }
	return true;
}

bool SAMColors::get(std::uint32_t uid, std::uint32_t& rgba)
{
	const Color* c = find(uid);
	if ( !c || !entityFor(uid) ) { return false; }
	rgba = c->rgba;
	return true;
}

void SAMColors::remapModel(const Entity* e, float* m)
{
	if ( s_colors.empty() || !e ) { return; }
	const Color* c = find((std::uint32_t)e->getUID());
	if ( !c && e->parent )   // a limb, a held item
	{
		c = find((std::uint32_t)e->parent);
		if ( c && !partOfParent(e) ) { return; }
	}
	if ( !c || !c->model ) { return; }
	float r, g, b, a;
	channels(c->rgba, r, g, b, a);
	if ( a <= 0.f ) { return; }
	// column i (m[i*4 .. i*4+2]) is the colour input channel i becomes.
	float out[12];
	if ( c->fill )
	{
		// brightness of the input channel, times the colour; a dark colour is lifted (up to 2x)
		// so a fill keeps about the model's own brightness rather than going muddy.
		const float lum = 0.30f * r + 0.59f * g + 0.11f * b;
		const float k = lum > 0.5f ? 1.f / lum : 2.f;
		const float w[3] = { 0.30f, 0.59f, 0.11f };
		for ( int i = 0; i < 3; ++i )
		{
			out[i * 4 + 0] = r * k * w[i];
			out[i * 4 + 1] = g * k * w[i];
			out[i * 4 + 2] = b * k * w[i];
		}
	}
	else
	{
		for ( int i = 0; i < 3; ++i )
		{
			out[i * 4 + 0] = m[i * 4 + 0] * r;
			out[i * 4 + 1] = m[i * 4 + 1] * g;
			out[i * 4 + 2] = m[i * 4 + 2] * b;
		}
	}
	for ( int i = 0; i < 3; ++i )
	{
		for ( int j = 0; j < 3; ++j ) { m[i * 4 + j] = m[i * 4 + j] + (out[i * 4 + j] - m[i * 4 + j]) * a; }
	}
}

bool SAMColors::spriteLook(const Entity* e, float lightFactor[4], float colorAdd[4])
{
	if ( s_colors.empty() || !e || !e->parent ) { return false; }
	// Flames and the embers they leave; a spell bolt is a sprite too, and names its caster as parent.
	if ( e->behavior != &actFlame && e->behavior != &actMagicParticle ) { return false; }
	const Color* c = find((std::uint32_t)e->parent);
	if ( !c || !c->fire ) { return false; }
	float r, g, b, a;
	channels(c->rgba, r, g, b, a);
	if ( a <= 0.f ) { return false; }
	// The flame's own orange is dimmed and the colour is added over it: at full strength a
	// trace of the flame's detail stays, so it still reads as fire. A dark colour adds little,
	// which leaves a dark, smoky flame.
	const float keep = 1.f - 0.75f * a;
	lightFactor[0] = lightFactor[1] = lightFactor[2] = keep;
	lightFactor[3] = 1.f;
	colorAdd[0] = r * 0.8f * a;
	colorAdd[1] = g * 0.8f * a;
	colorAdd[2] = b * 0.8f * a;
	colorAdd[3] = 0.f;
	return true;
}
