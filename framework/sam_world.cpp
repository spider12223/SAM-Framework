/*-------------------------------------------------------------------------------
	S.A.M Framework — world queries, terrain and mechanisms. See sam_world.hpp.
-------------------------------------------------------------------------------*/

#include "sam_world.hpp"
#include "sam_logger.hpp"

#include <algorithm>   // std::min/std::max on the lightmap channels
#include <cstring>     // strncmp (the fortress ambient check, copied from entityLight)

#ifndef EDITOR
#	include "main.hpp"        // map, MAPLAYERS, OBSTACLELAYER, swimmingtiles, lavatiles
#	include "game.hpp"
#	include "entity.hpp"
#	include "collision.hpp"   // lineTrace, checkObstacle, hit
#	include "paths.hpp"       // pathMapGrounded / pathMapFlying
#	include "items.hpp"
#	include "stat.hpp"
#	include "net.hpp"
#	include "player.hpp"     // players[] / isLocalPlayer
#	include "sam_mp_entities.hpp"   // tileChanged: how an edit reaches every client, stock ones included
#	include "sam_travel.hpp"        // currentMapName
#	define SAM_WORLD_HAVE_BARONY 1
#endif

namespace
{
	const char* MOD = "WORLD";

#ifdef SAM_WORLD_HAVE_BARONY
	bool inBounds(int x, int y)
	{
		return ( x >= 0 && y >= 0 && x < (int)map.width && y < (int)map.height );
	}

	// The engine's own indexing, copied from maps.cpp:613/621 rather than re-derived:
	//   layer + y*MAPLAYERS + x*MAPLAYERS*height
	int tileAt(int layer, int x, int y)
	{
		if ( !map.tiles || !inBounds(x, y) ) { return 0; }
		return map.tiles[layer + y * MAPLAYERS + x * MAPLAYERS * map.height];
	}

	// A tile id indexes the shared tile tables, so guard against a map referencing a tile
	// beyond what is loaded -- those arrays are sized by numtiles.
	bool tileFlag(const bool* table, int id)
	{
		if ( !table || id < 0 || id >= (int)numtiles ) { return false; }
		return table[id];
	}

	Entity* resolve(uint32_t uid)
	{
		return uidToEntity((Sint32)uid);
	}

	bool hostOnly(const char* fn)
	{
		if ( multiplayer == CLIENT )
		{
			SAM_WARN(MOD, std::string(fn) + " refused: host only.");
			return false;
		}
		return true;
	}

	// Set when a script edits the OBSTACLELAYER. The path maps are what connected() reads,
	// and every place the ENGINE knocks a wall down (actwallbuster.cpp:65, the dig spell at
	// castSpell.cpp:5414, actmagic.cpp:16003) calls generatePathMaps() straight afterwards.
	// setTile did not, so sam_tiles_connected -- advertised as the softlock check -- was
	// answering from the map as it stood before the edit, which is precisely backwards.
	//
	// Deferred rather than immediate: a script digging a corridor writes many tiles in a
	// loop, and regenerating per tile would make that quadratic for no benefit. Nothing reads
	// the path maps until connected() asks, so rebuild there, once.
	//
	// On a CLIENT the same flag is raised by terrain the host changed (applyRemoteTile and the
	// vanilla wall packets). A client builds its path maps once, at level load, and nothing else
	// ever refreshed them, so connected() answered there from the map as it was loaded.
	bool s_pathMapsDirty = false;

	// Telling the clients about an edit lives in sam_mp_entities.cpp (tileChanged): S.A.M
	// clients get it on the ordered channel, keyed to the floor it was made on and replayed to
	// a late HELLO; a stock client gets the engine's own 'WALD' for a dug wall, the only edit
	// it can understand. The one-packet 'SAMT' this file used to send reached nobody without
	// S.A.M, and arrived in no particular order for anybody with it.
#endif
}

// ---- terrain -----------------------------------------------------------------------

SAMWorld::TileInfo SAMWorld::tile(int x, int y)
{
	TileInfo t;
#ifdef SAM_WORLD_HAVE_BARONY
	if ( !inBounds(x, y) ) { return t; }
	t.valid = true;
	t.wall    = tileAt(OBSTACLELAYER, x, y);
	t.floor   = tileAt(0, x, y);
	t.ceiling = tileAt(2, x, y);
	t.solid   = ( t.wall != 0 );
	// Liquid comes from the FLOOR tile, and the engine decides which tiles are liquid from
	// their image FILENAME (init.cpp) -- so a mod's own tile named "..lava.." lands here too.
	t.water = tileFlag(swimmingtiles, t.floor);
	t.lava  = tileFlag(lavatiles, t.floor);
	t.walkable = ( !t.solid && t.floor != 0 && !t.lava );
#else
	(void)x; (void)y;
#endif
	return t;
}

bool SAMWorld::setTile(int x, int y, int layer, int tileId)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)x; (void)y; (void)layer; (void)tileId;
	return false;
#else
	if ( !hostOnly("sam_set_tile") ) { return false; }
	if ( !map.tiles || !inBounds(x, y) ) { return false; }
	if ( layer < 0 || layer >= MAPLAYERS ) { return false; }
	if ( tileId < 0 || tileId >= (int)numtiles ) { return false; }
	map.tiles[layer + y * MAPLAYERS + x * MAPLAYERS * map.height] = tileId;
	// A wall appearing or disappearing changes what can be walked to. Mark it; connected()
	// rebuilds before it answers.
	if ( layer == OBSTACLELAYER ) { s_pathMapsDirty = true; }
	SAMMpEntities::tileChanged(x, y, layer, tileId);   // host only inside; a no-op in singleplayer
	return true;
#endif
}

void SAMWorld::applyRemoteTile(int x, int y, int layer, int tileId)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)x; (void)y; (void)layer; (void)tileId;
#else
	// Every value is re-checked: it came off the wire, and map.tiles is a flat heap array.
	if ( layer == SAMMpEntities::MAP_FLAG_LAYER ) { applyMapFlag(x, tileId != 0); return; }
	if ( !map.tiles || !inBounds(x, y) ) { return; }
	if ( layer < 0 || layer >= MAPLAYERS ) { return; }
	if ( tileId < 0 || tileId >= (int)numtiles ) { return; }
	map.tiles[layer + y * MAPLAYERS + x * MAPLAYERS * map.height] = tileId;
	if ( layer == OBSTACLELAYER ) { s_pathMapsDirty = true; }
#endif
}

namespace
{
	// The same names sam_get_map_flags answers with, and the byte of map.flags each one lives in
	// (main.hpp MFLAG_*). The index in this list crosses the wire: only ever add at the end.
	struct MapRule { const char* name; int flag; int shift; };
	const MapRule MAP_RULES[] = {
#ifdef SAM_WORLD_HAVE_BARONY
		{ "no_digging",    MAP_FLAG_GENBYTES3, 24 },
		{ "no_teleport",   MAP_FLAG_GENBYTES3, 16 },
		{ "no_levitation", MAP_FLAG_GENBYTES3, 8 },
		{ "no_opening",    MAP_FLAG_GENBYTES4, 24 },
		{ "no_messages",   MAP_FLAG_GENBYTES4, 16 },
		{ "no_hunger",     MAP_FLAG_GENBYTES4, 8 },
#else
		{ "", 0, 0 },
#endif
	};
	constexpr int NUM_MAP_RULES = (int)(sizeof(MAP_RULES) / sizeof(MAP_RULES[0]));
}

void SAMWorld::applyMapFlag(int index, bool on)
{
#ifdef SAM_WORLD_HAVE_BARONY
	if ( index < 0 || index >= NUM_MAP_RULES ) { return; }
	const unsigned byte = 0xFFu << MAP_RULES[index].shift;
	unsigned flags = (unsigned)map.flags[MAP_RULES[index].flag] & ~byte;
	if ( on ) { flags |= 1u << MAP_RULES[index].shift; }
	map.flags[MAP_RULES[index].flag] = (int)flags;
#else
	(void)index; (void)on;
#endif
}

bool SAMWorld::setMapFlag(const std::string& name, bool on)
{
#ifdef SAM_WORLD_HAVE_BARONY
	for ( int i = 0; i < NUM_MAP_RULES; ++i )
	{
		if ( name != MAP_RULES[i].name ) { continue; }
		applyMapFlag(i, on);
		SAMMpEntities::tileChanged(i, 0, SAMMpEntities::MAP_FLAG_LAYER, on ? 1 : 0);
		return true;
	}
#else
	(void)name; (void)on;
#endif
	return false;
}

void SAMWorld::markPathMapsDirty()
{
#ifdef SAM_WORLD_HAVE_BARONY
	s_pathMapsDirty = true;
#endif
}

bool SAMWorld::spawnable(int x, int y)
{
	const TileInfo t = tile(x, y);
	return t.valid && t.walkable;
}

// ---- spatial reasoning --------------------------------------------------------------

bool SAMWorld::lineOfSight(double x1, double y1, double x2, double y2,
	bool blockedByEntities, int& blockedX, int& blockedY)
{
	blockedX = -1; blockedY = -1;
#ifndef SAM_WORLD_HAVE_BARONY
	(void)x1; (void)y1; (void)x2; (void)y2; (void)blockedByEntities;
	return false;
#else
	// lineTrace works in world pixels and takes an angle + a maximum range, so convert.
	const real_t px1 = x1 * 16.0 + 8.0, py1 = y1 * 16.0 + 8.0;
	const real_t px2 = x2 * 16.0 + 8.0, py2 = y2 * 16.0 + 8.0;
	const real_t dx = px2 - px1, dy = py2 - py1;
	const real_t want = sqrt(dx * dx + dy * dy);
	if ( want < 0.001 ) { return true; }          // same tile: trivially visible
	const real_t angle = atan2(dy, dx);

	// A null `my` means "nothing is doing the looking", which is what we want for a pure
	// geometry question. lineTrace fills the GLOBAL `hit` with what stopped it -- and that
	// global is engine state: vanilla code does `lineTrace(...)` and then reads hit.entity /
	// hit.mapx on the following lines. A script can call this from inside a hook that fires
	// mid-engine-logic, so save and restore it. Three lines to make the hazard impossible
	// instead of auditing forty call sites and hoping.
	const hit_t savedHit = hit;
	// The last parameter of lineTrace is `ground` (stop at floorless tiles), not an entity
	// switch -- and its entity search bails out on a null `my` regardless. So entity blocking
	// is not something a pure-geometry trace can offer; say so once rather than quietly
	// change what the trace stops on, which is what passing the flag there did.
	if ( blockedByEntities )
	{
		static bool s_warned = false;
		if ( !s_warned )
		{
			s_warned = true;
			SAM_WARN("SAM", "sam_line_of_sight: blocked_by_entities is not supported; the trace considers walls only.");
		}
	}
	const real_t got = lineTrace(nullptr, px1, py1, angle, want, 0, false);
	const bool clear = ( got >= want - 0.5 );
	if ( !clear )
	{
		blockedX = (int)(hit.x / 16.0);
		blockedY = (int)(hit.y / 16.0);
	}
	hit = savedHit;
	return clear;
#endif
}

bool SAMWorld::connected(int x1, int y1, int x2, int y2, bool flying)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)x1; (void)y1; (void)x2; (void)y2; (void)flying;
	return false;
#else
	if ( !inBounds(x1, y1) || !inBounds(x2, y2) ) { return false; }
	// Answer against the map as it is NOW, not as it was before the script edited it.
	if ( s_pathMapsDirty ) { generatePathMaps(); s_pathMapsDirty = false; }
	const int* pmap = flying ? pathMapFlying : pathMapGrounded;
	if ( !pmap ) { return false; }
	// The path maps label every tile with a region id; two tiles are reachable from each
	// other exactly when they carry the same non-zero id. This is the engine's own answer,
	// and far cheaper than generating a path just to throw it away.
	const int a = pmap[y1 + x1 * map.height];
	const int b = pmap[y2 + x2 * map.height];
	return ( a != 0 && a == b );
#endif
}

int SAMWorld::lightAt(int x, int y, int player)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)x; (void)y; (void)player;
	return 0;
#else
	// WHICH LIGHTMAP. There are MAXPLAYERS + 1 of them and slot 0 is not a spare -- it is the
	// SHARED one. light.cpp:117 fans an unowned light (a wall torch, a lit room) into every
	// slot including 0, while a light that belongs to a player goes only into that player's.
	// So slot 0 is "light that is there for everyone", and slots 1..MAXPLAYERS are what each
	// camera actually renders, including that player's own glow.
	//
	// The one a script wants is slot 0, because that is the one the GAME asks: Entity::entityLight
	// reads lightmaps[0] (entity.cpp:574), entityLightAfterReductions builds on it, and
	// actmonster.cpp calls that to decide whether a monster can see you. Reading a camera's
	// lightmap instead would answer a different question -- how bright the tile LOOKS to that
	// player -- and a stealth mod built on it would disagree with the AI it is trying to beat.
	//
	// player < 0 (the default) = the shared/AI lightmap. 0..MAXPLAYERS-1 = that camera's, for
	// the rarer case where a mod really does want what the screen shows.
	const int slot = ( player >= 0 && player < MAXPLAYERS ) ? player + 1 : 0;
	const auto& lm = lightmaps[slot];
	if ( !inBounds(x, y) || lm.empty() ) { return 0; }
	const size_t idx = (size_t)(y + x * map.height);
	if ( idx >= lm.size() ) { return 0; }

	// Same arithmetic as Entity::entityLight (entity.cpp:568), deliberately duplicated rather
	// than approximated: the whole value of this function is that the number it returns is the
	// number the monster AI thresholds on. Averaging the channels or taking the brightest would
	// both be defensible and both would be wrong here.
	const auto& v = lm[idx];
	float level = (v.x + v.y + v.z) / 3.f;
	if ( strncmp(map.filename, "fortress", 8) == 0 )
	{
		// The engine dims the ambient in the fortress before it judges vision; match it.
		level = (std::max(0.f, v.x - 32.f)
		       + std::max(0.f, v.y - 32.f)
		       + std::max(0.f, v.z - 40.f)) / 3.f;
	}
	if ( v.w > 0.f )
	{
		// w is the shadow term: a lit tile under cover reads darker than its colour suggests.
		const float shade = std::min(std::max(0.f, v.w), 255.f) / 255.f;
		level -= (level * shade * 0.8f);
	}
	int out = (int)level;
	if ( out < 0 ) { out = 0; }
	if ( out > 255 ) { out = 255; }
	return out;
#endif
}

// ---- finding things -----------------------------------------------------------------

// The kinds findEntities accepts, in ONE place, so the test below and the error message cannot
// drift apart. "gib" and "other" are words sam_get_entity_type PRODUCES, so a script that reads a
// kind and searches for more of it can pass them straight back.
static const char* const SAM_FIND_KINDS[] = {
	"any", "door", "chest", "fountain", "sink", "switch", "gate", "ladder", "portal",
	"item", "gold", "boulder", "monster", "player", "gib", "other",
};

std::vector<uint32_t> SAMWorld::findEntities(int x, int y, double radiusTiles,
	const std::string& kind)
{
	std::vector<uint32_t> out;
#ifdef SAM_WORLD_HAVE_BARONY
	// CHECKED FIRST, above the map guard and above the loop, and reported ONCE PER DISTINCT WORD.
	//
	// This lived at the bottom of the loop behind a function-local `static bool`, which is
	// process-wide and never reset -- so the first bad kind anywhere in the session was reported
	// and every one after it, from any mod, went back to returning a silent empty list. That is
	// the exact condition the branch was added to remove. And sitting inside the loop meant a bad
	// kind was never reported at all on a level with no entities, because the function returns
	// before the loop when map.entities is null.
	{
		bool known = false;
		for ( const char* k : SAM_FIND_KINDS ) { if ( kind == k ) { known = true; break; } }
		if ( !known )
		{
			// Keyed on the offending word, and capped so a script passing a fresh string every
			// tick cannot grow this without bound.
			static std::vector<std::string> samToldKinds;
			if ( std::find(samToldKinds.begin(), samToldKinds.end(), kind) == samToldKinds.end() )
			{
				if ( samToldKinds.size() < 32 ) { samToldKinds.push_back(kind); }
				std::string valid;
				for ( const char* k : SAM_FIND_KINDS )
				{
					if ( !valid.empty() ) { valid += ", "; }
					valid += k;
				}
				SAM_ERROR("WORLD", "sam_find_entities: '" + kind + "' is not a kind. Valid: "
					+ valid + ". Returning nothing.");
			}
			return out;
		}
	}
	if ( !map.entities ) { return out; }
	const real_t cx = x * 16.0 + 8.0, cy = y * 16.0 + 8.0;
	const real_t maxDist = radiusTiles * 16.0;

	for ( node_t* node = map.entities->first; node != nullptr; node = node->next )
	{
		Entity* e = (Entity*)node->element;
		if ( !e ) { continue; }

		bool match = false;
		if      ( kind == "any" )      { match = true; }
		else if ( kind == "door" )     { match = ( e->behavior == &actDoor ); }
		else if ( kind == "chest" )    { match = ( e->behavior == &actChest ); }
		else if ( kind == "fountain" ) { match = ( e->behavior == &actFountain ); }
		else if ( kind == "sink" )     { match = ( e->behavior == &actSink ); }
		else if ( kind == "switch" )   { match = ( e->behavior == &actSwitch ); }
		else if ( kind == "gate" )     { match = ( e->behavior == &actGate ); }
		else if ( kind == "ladder" )   { match = ( e->behavior == &actLadder ); }
		else if ( kind == "portal" )   { match = ( e->behavior == &actPortal || e->behavior == &actCustomPortal || SAMTravel::isStoryPortal(e) ); }
		else if ( kind == "item" )     { match = ( e->behavior == &actItem ); }
		else if ( kind == "gold" )     { match = ( e->behavior == &actGoldBag ); }
		else if ( kind == "boulder" )  { match = ( e->behavior == &actBoulder ); }
		else if ( kind == "monster" )  { match = ( e->behavior == &actMonster ); }
		else if ( kind == "player" )   { match = ( e->behavior == &actPlayer ); }
		else if ( kind == "gib" )      { match = ( e->behavior == &actGib ); }
		else if ( kind == "other" )
		{
			match = !( e->behavior == &actPlayer || e->behavior == &actMonster
				|| e->behavior == &actItem || e->behavior == &actDoor || e->behavior == &actChest
				|| e->behavior == &actLadder || e->behavior == &actPortal || e->behavior == &actGate
				|| e->behavior == &actSwitch || e->behavior == &actFountain || e->behavior == &actSink
				|| e->behavior == &actBoulder || e->behavior == &actGib || e->behavior == &actGoldBag );
		}
		// No unknown-kind arm here any more: the word was checked against SAM_FIND_KINDS before
		// the loop started, so anything reaching this point is one of them.
		if ( !match ) { continue; }

		// Only an entity a uid can name. 0 and the negatives are shared engine markers: -2 is
		// every entity a CLIENT made for itself, -3 every torch flame, particle and gib. Written
		// unsigned they come out as 4294967294 and friends, which every resolver in this API
		// refuses -- and they counted toward the cap below, so on a client a room full of
		// sparks pushed the real entities off the end of the list. The same bound as
		// samResolveEntityQuiet, so a uid this returns always resolves.
		const Uint32 samUid = (Uint32)e->getUID();
		if ( samUid == 0 || samUid > 0x7FFFFFFFu ) { continue; }
		// The first-person hands are entities too, placed on the screen and not in the world.
		// (A script can give anything OVERDRAW, but not NOUPDATE.)
		if ( (e->flags[OVERDRAW] && e->flags[NOUPDATE]) || e->behavior == &actMagicRangefinder ) { continue; }

		const real_t ddx = e->x - cx, ddy = e->y - cy;
		if ( (ddx * ddx + ddy * ddy) > (maxDist * maxDist) ) { continue; }
		out.push_back((uint32_t)samUid);
		if ( out.size() >= 64 ) { break; }   // same spirit as the 32 cap on nearby_entities
	}
#else
	(void)x; (void)y; (void)radiusTiles; (void)kind;
#endif
	return out;
}

bool SAMWorld::containerItems(uint32_t uid, std::vector<ItemInfo>& out)
{
	out.clear();
#ifndef SAM_WORLD_HAVE_BARONY
	(void)uid;
	return false;
#else
	// A client has no authoritative inventory for anything but itself, so without this it
	// returned SUCCESS with an empty list -- indistinguishable from a genuinely empty chest,
	// which is the worst possible answer.
	if ( !hostOnly("sam_get_container_items") ) { return false; }
	Entity* e = resolve(uid);
	if ( !e ) { return false; }

	list_t* inv = nullptr;
	if ( e->behavior == &actChest )
	{
		inv = e->getChestInventoryList();
	}
	else if ( e->behavior == &actMonster )
	{
		if ( Stat* s = e->getStats() ) { inv = &s->inventory; }
	}
	if ( !inv ) { return false; }

	for ( node_t* n = inv->first; n != nullptr; n = n->next )
	{
		Item* it = (Item*)n->element;
		if ( !it ) { continue; }
		ItemInfo i;
		i.type = (int)it->type;
		i.count = (int)it->count;
		i.status = (int)it->status;
		i.beatitude = (int)it->beatitude;
		i.identified = it->identified;
		// The identified name, so a script can match on something readable. Unidentified
		// items deliberately still report their real type: this is a host-side query for
		// mod logic, not something shown to a player.
		if ( it->type >= 0 && it->type < NUM_ITEM_SLOTS ) { i.name = items[it->type].getIdentifiedName(); }
		out.push_back(i);
	}
	return true;
#endif
}

// ---- mechanisms ---------------------------------------------------------------------

bool SAMWorld::setDoor(uint32_t uid, bool open)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)uid; (void)open;
	return false;
#else
	if ( !hostOnly("sam_set_door") ) { return false; }
	Entity* e = resolve(uid);
	if ( !e || e->behavior != &actDoor ) { return false; }
	e->doorStatus = open ? 1 : 0;
	// Doors are replicated by their own act function reading doorStatus, so nothing extra
	// to send; but wake the timer so the swing animation plays instead of snapping.
	e->doorTimer = 0;
	return true;
#endif
}

bool SAMWorld::setDoorLocked(uint32_t uid, bool locked)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)uid; (void)locked;
	return false;
#else
	if ( !hostOnly("sam_set_door_locked") ) { return false; }
	Entity* e = resolve(uid);
	if ( !e || e->behavior != &actDoor ) { return false; }
	e->doorLocked = locked ? 1 : 0;
	return true;
#endif
}

bool SAMWorld::powerEntity(uint32_t uid, bool on)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)uid; (void)on;
	return false;
#else
	if ( !hostOnly("sam_power_entity") ) { return false; }
	Entity* e = resolve(uid);
	if ( !e ) { return false; }
	if ( on ) { e->mechanismPowerOn(); }
	else      { e->mechanismPowerOff(); }
	return true;
#endif
}

bool SAMWorld::toggleSwitch(uint32_t uid)
{
#ifndef SAM_WORLD_HAVE_BARONY
	(void)uid;
	return false;
#else
	if ( !hostOnly("sam_toggle_switch") ) { return false; }
	Entity* e = resolve(uid);
	if ( !e ) { return false; }
	// Entity::toggleSwitch defaults to flipping skill[0] and replicating it. skill[0] means
	// something completely different on a monster or an item, so accepting any uid would
	// corrupt that entity and broadcast the corruption to every client. Only real switches.
	if ( e->behavior != &actSwitch )
	{
		SAM_WARN(MOD, "sam_toggle_switch: uid " + std::to_string((unsigned long long)uid)
			+ " is not a switch. Find one with sam_find_entities(x, y, r, \"switch\").");
		return false;
	}
	e->toggleSwitch();
	return true;
#endif
}

// ---- level context ------------------------------------------------------------------

SAMWorld::LevelInfo SAMWorld::level()
{
	LevelInfo l;
#ifdef SAM_WORLD_HAVE_BARONY
	l.floor = currentlevel;
	l.name = map.name;
	l.author = map.author;
	l.width = (int)map.width;
	l.height = (int)map.height;
	l.secret = secretlevel;
	l.skybox = (int)map.skybox;
	l.noDigging    = ( MFLAG_DISABLEDIGGING != 0 );
	l.noTeleport   = ( MFLAG_DISABLETELEPORT != 0 );
	l.noLevitation = ( MFLAG_DISABLELEVITATION != 0 );
	l.map = SAMTravel::currentMapName();
#endif
	return l;
}
