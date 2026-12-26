/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_travel.cpp
	Desc: going places. See sam_travel.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_travel.hpp"
#include "sam_event.hpp"
#include "sam_logger.hpp"
#include "sam_mp_entities.hpp"
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "entity.hpp"
#include "files.hpp"
#include "net.hpp"
#include "player.hpp"
#include "mod_tools.hpp"

#include <algorithm>
#include <map>

namespace
{
	constexpr const char* MOD = "TRAVEL";
	constexpr std::uint8_t OP_EXIT = SAMNet::Op::EntityFirst + 6;
	// The name crosses in a 128-byte buffer with a "gen:" in front (net.cpp changeLevel).
	constexpr std::size_t MAX_MAP_NAME = 100;
	constexpr int MAX_FLOOR = 250;   // a floor crosses the network as one byte

	struct Look { const char* name; int sprite; int frames; double z; };
	const Look LOOKS[] = {
		{ "trapdoor",    161, 0, 5.5 },   // the ordinary way down
		{ "portal",      254, 4, 0.0 },
		{ "dark_portal", 614, 4, 0.0 },
		{ "gold_portal", 278, 4, 0.0 },
	};
	constexpr int NUM_LOOKS = (int)(sizeof(LOOKS) / sizeof(LOOKS[0]));

	struct Exit { SAMTravel::Dest dest; std::string label; };
	std::map<std::uint32_t, Exit> s_exits;              // host: exits on this floor
	std::map<std::uint32_t, std::string> s_labels;      // client: their labels
	std::map<std::uint32_t, Uint32> s_refused;          // host: exit -> the tick a mod last said no
	std::string s_currentMap;
	std::uint32_t s_floorUids = 0;   // client: the entity counter of the floor it loaded last, 0 = none announced yet

	std::string labelBody(std::uint32_t uid, const std::string& label)
	{
		SAMNet::Writer w;
		w.u32(uid);
		w.str8(label);
		return w.buf;
	}

	void onExitOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const std::string label = r.str8();
		if ( r.ok && multiplayer == CLIENT ) { s_labels[uid] = label; }
	}

	void hello(int player)
	{
		for ( const auto& kv : s_exits )
		{
			if ( !kv.second.label.empty() ) { SAMNet::sendToClient(player, OP_EXIT, labelBody(kv.first, kv.second.label)); }
		}
	}

	// A game ended, or a new one has just loaded its first map (doNewGame): s_currentMap already
	// names that map, so it stays. A trip nobody took must not reach the next game.
	void clearAll()
	{
		s_exits.clear();
		s_labels.clear();
		s_refused.clear();
		loadCustomNextMap.clear();
		forceMapSeed = 0;
	}

	struct Hooks { Hooks() { SAMNet::onClientOp(OP_EXIT, &onExitOp); } };
	Hooks s_hooks;
	SAMNet::ClearHook s_clearHook(&clearAll);
	SAMNet::HelloHook s_helloHook(&hello);
	SAMNet::ForgetHook s_forgetHook([]() { s_labels.clear(); });

	bool mapFileExists(const std::string& name)
	{
		return PHYSFS_getRealDir(("maps/" + name + ".lmp").c_str()) != nullptr;
	}

	// "maps/Town.lmp" and "Town" are the same map. "" with `why` for a name that cannot be one.
	std::string cleanMapName(std::string name, std::string& why)
	{
		if ( name.compare(0, 5, "maps/") == 0 ) { name.erase(0, 5); }
		if ( name.size() > 4 && name.compare(name.size() - 4, 4, ".lmp") == 0 ) { name.erase(name.size() - 4); }
		if ( name.empty() || name.size() > MAX_MAP_NAME || name.find("..") != std::string::npos
			|| name.find_first_of(":\\\r\n") != std::string::npos )
		{
			why = "\"" + name + "\" is not a map name (a file in maps/, without .lmp, at most "
				+ std::to_string(MAX_MAP_NAME) + " characters).";
			return "";
		}
		return name;
	}

	const char* exitKind(const Entity* e)
	{
		if ( s_exits.count(e->getUID()) ) { return "mod"; }
		if ( e->behavior == &actLadder ) { return "ladder"; }
		if ( e->behavior == &actPortal ) { return "portal"; }
		if ( e->behavior == &actCustomPortal ) { return "custom"; }
		if ( SAMTravel::isStoryPortal(e) && e->behavior != &::actMidGamePortal ) { return "victory"; }
		return "other";
	}
}

bool SAMTravel::isStoryPortal(const Entity* e)
{
	return e->behavior == &actWinningPortal || e->behavior == &::actMidGamePortal || e->behavior == &::actExpansionEndGamePortal;
}

bool SAMTravel::readDest(const SamValue& opts, Dest& out, std::string& why)
{
	if ( opts.isNil() ) { return true; }
	if ( !opts.isMap() ) { why = "the options must be a table."; return false; }
	if ( opts.wrongType("map", SamValue::Type::Str) ) { why = "map must be a string."; return false; }
	if ( opts.wrongType("floor", SamValue::Type::Int) ) { why = "floor must be a number."; return false; }
	if ( opts.wrongType("seed", SamValue::Type::Int) ) { why = "seed must be a number."; return false; }
	const long long floor = opts.whole("floor", 0);
	if ( floor < 0 || floor > MAX_FLOOR ) { why = "floor " + std::to_string(floor) + " is out of range (0-" + std::to_string(MAX_FLOOR) + ")."; return false; }
	out.map = opts.str("map", out.map);
	if ( opts.get("floor") ) { out.floor = (int)floor; }
	out.secret = opts.flag("secret", out.secret);
	out.seed = (std::uint32_t)opts.whole("seed", out.seed);
	return true;
}

bool SAMTravel::toLevel(int floor, const SamValue& opts, std::string& why)
{
	if ( floor < 0 || floor > MAX_FLOOR ) { why = "floor " + std::to_string(floor) + " is out of range (0-" + std::to_string(MAX_FLOOR) + ")."; return false; }
	Dest d;
	if ( !readDest(opts, d, why) ) { return false; }
	d.floor = floor;
	return go(d, why);
}

bool SAMTravel::toMap(const std::string& map, const SamValue& opts, std::string& why)
{
	Dest d;
	if ( !readDest(opts, d, why) ) { return false; }
	d.map = map;
	if ( map.empty() ) { why = "needs the name of a map."; return false; }
	return go(d, why);
}

bool SAMTravel::go(const Dest& d, std::string& why)
{
	// Only the host moves the party: the block that takes these globals is host-only, so a client
	// would arm a trip that never happens here and leaks into its next game.
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( loadnextlevel ) { why = "a level change is already under way."; return false; }
	if ( intro || loading ) { why = "not in a game yet."; return false; }

	std::string next;
	if ( !d.map.empty() )
	{
		const std::string name = cleanMapName(d.map, why);
		if ( name.empty() ) { return false; }
		// A generated set is <set>.lmp plus rooms from <set>00.lmp; a fixed map never has a room 00.
		if ( mapFileExists(name + "00") ) { next = "gen:" + name; }
		else if ( mapFileExists(name) ) { next = name; }
		else { why = "there is no maps/" + name + ".lmp in the game or in a loaded mod."; return false; }
	}
	const int target = d.floor >= 0 ? d.floor : d.map.empty() ? currentlevel + 1 : currentlevel;
	if ( target > MAX_FLOOR ) { why = "floor " + std::to_string(target) + " is out of range (0-" + std::to_string(MAX_FLOOR) + ")."; return false; }

	// See ONLINE in the header: these two trips need the packet a client cannot ignore.
	loadingSameLevelAsCurrent = target == 0 || (target == currentlevel && d.secret == secretlevel);
	// The engine adds the skip, and one more unless the skip was above zero.
	skipLevelsOnLoad = target > currentlevel ? target - currentlevel : target - currentlevel - 1;
	Compendium_t::Events_t::previousCurrentLevel = currentlevel;
	Compendium_t::Events_t::previousSecretlevel = secretlevel;
	secretlevel = d.secret;
	loadCustomNextMap = next;
	forceMapSeed = d.seed;
	loadnextlevel = true;
	SAM_INFO(MOD, "Travelling to " + (next.empty() ? std::string() : "map " + next + ", ") + "floor " + std::to_string(target)
		+ (d.secret ? " (secret list)" : "") + (d.seed ? ", layout " + std::to_string(d.seed) : "") + ".");
	return true;
}

const std::string& SAMTravel::currentMap() { return s_currentMap; }

std::string SAMTravel::currentMapName()
{
	return s_currentMap.compare(0, 4, "gen:") == 0 ? s_currentMap.substr(4) : s_currentMap;
}

void SAMTravel::noteMapLoaded(const std::string& customMap)
{
	// Without a script the game's own custom portals are left exactly as they were, saves included.
	s_currentMap = SamEvent::anyScripts() ? customMap : std::string();
}

int SAMTravel::floorNews(std::uint32_t entityUids, bool sameFloor)
{
	if ( !SamEvent::anyScripts() ) { return 2; }
	if ( s_floorUids == 0 )   // the floor a run or a save begins on is not announced: the first reminder of it says
	{
		if ( sameFloor ) { s_floorUids = entityUids; }
		return 2;
	}
	return entityUids > s_floorUids ? 1 : entityUids < s_floorUids ? -1 : 0;
}

void SAMTravel::noteFloor(std::uint32_t entityUids) { s_floorUids = entityUids; }
bool SAMTravel::reached(std::uint32_t entityUids) { return s_floorUids >= entityUids; }

void SAMTravel::onNewGame(bool fromSave)
{
	s_floorUids = 0;
	s_currentMap.clear();
	if ( !fromSave ) { loadCustomNextMap.clear(); }
}

void SAMTravel::restoreFromSave(const std::string& customMap)
{
	loadCustomNextMap.clear();
	if ( customMap.empty() ) { return; }
	// The value comes from a file: held to the same rules as a name from a script.
	const bool generated = customMap.compare(0, 4, "gen:") == 0;
	std::string why;
	const std::string name = cleanMapName(generated ? customMap.substr(4) : customMap, why);
	if ( name.empty() || !mapFileExists(name) )
	{
		SAM_WARN(MOD, "This save was made on the map \"" + customMap + "\", which no loaded mod has."
			" The party starts on the ordinary floor of the same number instead.");
		return;
	}
	loadCustomNextMap = (generated ? "gen:" : "") + name;
}

void SAMTravel::applyLook(Entity* e, int look)
{
	if ( !e || look < 0 || look >= NUM_LOOKS ) { return; }
	e->behavior = &actCustomPortal;
	e->sprite = LOOKS[look].sprite;
	e->portalCustomSprite = LOOKS[look].sprite;
	e->portalCustomSpriteAnimationFrames = LOOKS[look].frames;
}

std::uint32_t SAMTravel::spawnExit(int tileX, int tileY, const SamValue& opts, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return 0; }
	if ( !map.tiles || tileX < 0 || tileY < 0 || tileX >= (int)map.width || tileY >= (int)map.height )
	{
		why = "tile (" + std::to_string(tileX) + "," + std::to_string(tileY) + ") is outside the map.";
		return 0;
	}
	if ( map.tiles[OBSTACLELAYER + tileY * MAPLAYERS + tileX * MAPLAYERS * map.height] )
	{
		why = "tile (" + std::to_string(tileX) + "," + std::to_string(tileY) + ") is inside a wall.";
		return 0;
	}
	Exit x;
	if ( !readDest(opts, x.dest, why) ) { return 0; }
	if ( !x.dest.map.empty() )
	{
		// Say it now, not when somebody has walked over to it.
		x.dest.map = cleanMapName(x.dest.map, why);
		if ( x.dest.map.empty() ) { return 0; }
		if ( !mapFileExists(x.dest.map) ) { why = "there is no maps/" + x.dest.map + ".lmp in the game or in a loaded mod."; return 0; }
	}
	if ( opts.wrongType("label", SamValue::Type::Str) ) { why = "label must be a string."; return 0; }
	x.label = opts.str("label", "").substr(0, 60);
	const std::string lookName = opts.str("look", "trapdoor");
	int look = 0;
	while ( look < NUM_LOOKS && lookName != LOOKS[look].name ) { ++look; }
	if ( look == NUM_LOOKS )
	{
		why = "look must be \"trapdoor\", \"portal\", \"dark_portal\" or \"gold_portal\", not \"" + lookName + "\".";
		return 0;
	}

	Entity* e = newEntity(LOOKS[look].sprite, 1, map.entities, nullptr);
	if ( !e ) { why = "the game could not make it."; return 0; }
	e->x = tileX * 16 + 8;
	e->y = tileY * 16 + 8;
	e->z = LOOKS[look].z;
	e->sizex = 4;
	e->sizey = 4;
	e->yaw = PI / 2;
	e->flags[PASSABLE] = true;
	applyLook(e, look);
	SAMMpEntities::adopt(e, SAMMpEntities::Kind::Exit, look);
	const std::uint32_t uid = (std::uint32_t)e->getUID();
	s_exits[uid] = x;
	if ( multiplayer == SERVER && !x.label.empty() )
	{
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( !client_disconnected[c] && players[c] && !players[c]->isLocalPlayer() && SAMNet::peerHasSam(c) )
			{
				SAMNet::sendToClient(c, OP_EXIT, labelBody(uid, x.label));
			}
		}
	}
	return uid;
}

bool SAMTravel::useExit(Entity* exitEntity, int player)
{
	if ( s_exits.empty() || !exitEntity ) { return false; }
	auto it = s_exits.find(exitEntity->getUID());
	if ( it == s_exits.end() ) { return false; }
	std::string why;
	if ( !go(it->second.dest, why) )
	{
		SAM_WARN(MOD, "An exit from sam_spawn_exit did not open: " + why);
		if ( player >= 0 && player < MAXPLAYERS ) { messagePlayer(player, MESSAGE_INTERACTION, "The way is blocked."); }
	}
	return true;
}

const char* SAMTravel::exitLabel(const Entity* exitEntity)
{
	if ( !exitEntity || (s_exits.empty() && s_labels.empty()) ) { return nullptr; }
	if ( multiplayer == CLIENT )
	{
		auto it = s_labels.find(exitEntity->getUID());
		return it == s_labels.end() || it->second.empty() ? nullptr : it->second.c_str();
	}
	auto it = s_exits.find(exitEntity->getUID());
	return it == s_exits.end() || it->second.label.empty() ? nullptr : it->second.label.c_str();
}

void SAMTravel::onFloorChange()
{
	if ( multiplayer == SERVER )
	{
		SAMNet::Writer w;
		w.u32(lastEntityUIDs);   // the same counter LVLC carries
		for ( int c = 1; c < MAXPLAYERS; ++c ) { SAMNet::sendToClient(c, SAMNet::Op::Floor, w.buf); }
	}
	s_exits.clear();
	s_refused.clear();
}

bool SAMTravel::exitAllowed(Entity* exitEntity, int player)
{
	if ( multiplayer == CLIENT || !exitEntity || !SamEvent::anyScripts() ) { return true; }
	const std::uint32_t uid = (std::uint32_t)exitEntity->getUID();
	// While every player is down a party member "uses" the exit every tick: ask twice a second.
	auto last = s_refused.find(uid);
	if ( last != s_refused.end() && ticks - last->second < TICKS_PER_SECOND / 2 ) { return false; }

	auto mine = s_exits.find(uid);
	const std::string message = "The way is blocked.";
	SamEvent e("player.on_before_exit");
	e.i("player", player).i("exit_uid", (long long)uid).s("kind", exitKind(exitEntity))
		.i("x", (long long)(exitEntity->x / 16)).i("y", (long long)(exitEntity->y / 16))
		.i("floor", currentlevel).s("map", currentMapName())
		.i("to_floor", mine != s_exits.end() ? mine->second.dest.floor : -1)
		.s("to_map", mine != s_exits.end() ? mine->second.dest.map : std::string())
		.s("message", message);
	if ( e.fire() ) { return true; }
	s_refused[uid] = ticks;
	const std::string said = e.getStr("message", message);
	if ( player >= 0 && player < MAXPLAYERS && !said.empty() ) { messagePlayer(player, MESSAGE_INTERACTION, "%s", said.c_str()); }
	return false;
}
