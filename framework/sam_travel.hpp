/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_travel.hpp
	Desc: going places -- sam_travel_to_level / sam_travel_to_map, exits a script puts in the
	      world (sam_spawn_exit), and player.on_before_exit.

	THE TRIP. Barony changes floor by arming three globals that the main loop consumes at a safe
	point: loadnextlevel, skipLevelsOnLoad (how far) and loadCustomNextMap (a map by name instead
	of the floor's own line in levels.txt; "gen:<set>" for a generated set). go() fills them in
	from one Dest, whoever asks: a script or an exit.

	ONLINE. The host announces a move with 'LVLC', and a client throws that packet away when it
	names the floor the client is on, or floor 0. 'LVLR' is the engine's own form of the same
	packet that a client always obeys (a stock one too), so those two trips use it
	(loadingSameLevelAsCurrent). Either can be lost for good; Barony's reminder every three seconds
	then brings the client along, so it carries the map's name too (floorNews below).

	SAVES. A save keeps the floor's number, not its map, so quitting in a town and coming back
	would put the party on the ordinary floor of that number. currentMap() is written into the
	save (SAMWorldState::collect) and put back before the first map loads (SAMWorldState::absorb).

	EXITS. actCustomPortal, the engine's own editor-placed exit, with the destination kept here by
	uid instead of in 32 characters of skill slots. A S.A.M client is told what it looks like on the
	ENTU tail (SAMMpEntities::Kind::Exit) and what its label says by OP_EXIT; a game without S.A.M
	sees the model and cannot click it, and still travels when the host does.

	OP -- EntityFirst+6, host -> client (sam_mp_entities.cpp lists the block): [u32 uid][str8 label].

	No-op without a mod: no Dest is made, the exit table is empty, and player.on_before_exit has
	nobody to ask.

	Game build only (GAME_SOURCES).

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

#include "sam_value.hpp"

class Entity;

namespace SAMTravel
{
	struct Dest
	{
		std::string map;          // "" = the floor's own map
		int floor = -1;           // -1 = the floor the party is on (with a map), or the next one
		bool secret = false;
		std::uint32_t seed = 0;   // 0 = a new layout
	};

	// Reads { map, floor, secret, seed }. False with `why` for a value of the wrong kind or range.
	bool readDest(const SamValue& opts, Dest& out, std::string& why);

	// sam_travel_to_level and sam_travel_to_map.
	bool toLevel(int floor, const SamValue& opts, std::string& why);
	bool toMap(const std::string& map, const SamValue& opts, std::string& why);

	// Host and singleplayer. Arms the trip; the engine takes it later in the frame. False with
	// `why` on a client, outside a game, while another trip is under way, or for a map or floor
	// that does not exist.
	bool go(const Dest& d, std::string& why);

	// The map this floor was loaded from when it was asked for by name, as the engine writes it
	// ("town", "gen:crypt"); "" on the game's own floors.
	const std::string& currentMap();
	// The same, as a mod wrote it (no "gen:").
	std::string currentMapName();
	// files.cpp physfsLoadMapFile, every floor on every machine, with loadCustomNextMap.
	void noteMapLoaded(const std::string& customMap);
	// A save being read (SAMWorldState::beginLoad says "", absorb the map it names).
	void restoreFromSave(const std::string& customMap);
	void onNewGame(bool fromSave);   // doNewGame, before anything loads

	// Client. LVLC / LVLR carry the entity counter their floor started with, and it only grows. That tells a trip
	// this machine never heard of (1) from the floor it is on (0) and from an old packet that comes late (-1), which
	// the floor number alone cannot: a trip can keep the number. 2 = cannot tell, or no scripts: do as vanilla does.
	int floorNews(std::uint32_t entityUids, bool sameFloor);
	void noteFloor(std::uint32_t entityUids);   // changeLevel(), as it obeys one
	bool reached(std::uint32_t entityUids);     // has this machine loaded that floor, or a later one?

	// sam_spawn_exit(x, y, opts). 0 with `why` when refused.
	std::uint32_t spawnExit(int tileX, int tileY, const SamValue& opts, std::string& why);
	// actCustomPortal, once everyone is at the exit. True when it was one of ours (the trip is
	// armed, or was refused and logged).
	bool useExit(Entity* exitEntity, int player);
	// The three portals the story ends its chapters with: after Herx, after Baphomet, and in the Sanctum.
	bool isStoryPortal(const Entity* e);
	// The text over an exit a mod labelled; nullptr for every other entity.
	const char* exitLabel(const Entity* exitEntity);
	// Model, frames of animation and height for a look sent on the wire.
	void applyLook(Entity* e, int look);
	void onFloorChange();

	// Fires player.on_before_exit for any exit, vanilla or not. False when a mod said no.
	bool exitAllowed(Entity* exitEntity, int player);
}
