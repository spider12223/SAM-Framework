/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_shots.hpp
	Desc: what a script's shot does besides fly straight, and the glow of anything a script made.

	SHOTS. sam_spawn_projectile's last argument (and sam_set_projectile, for one already in the
	air) is a table: { bounces, pierce, homing, homing_range, friends, returns, orbit, height,
	fall, owner, skip, through_walls }. A shot with such a table is flown by fly() below; one without keeps the
	flight it always had (samProjectileBehavior, sam_lua_runtime.cpp). The host flies every
	shot. Clients move it by its velocity between the 8 Hz updates, so a turn that is not
	gradual (a bounce, a script's new heading) is sent at once.

	GLOW. sam_set_glow(uid, { light, sparks, spark, bright }): one of the game's own lights that
	follows the entity, sparks in its own shape (or another model's) behind it, and a model that is not darkened by
	a dark room. Each machine makes its own light and sparks from the table.

	OP -- EntityFirst+9, host -> client (sam_mp_entities.cpp lists the block):
	  [u32 uid][u8 flags: bit0 set (0 = none), bit1 bright][u8 sparks][str8 light][str8 spark model].

	Both tables are filled only by a script call and dropped at a floor change. Game build only.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

#include "sam_value.hpp"

class Entity;

namespace SAMShots
{
	// Host. Read the table into the shot's rules. `fresh` for a shot being spawned; otherwise only
	// the named fields change, and { angle, speed, damage, lifetime } are read as well.
	bool configure(Entity* shot, const SamValue& opts, bool fresh, std::string& why);

	// Host, once a tick for every sam_spawn_projectile shot. False: it has no rules, fly it straight.
	bool fly(Entity* shot);

	// Host. What a shot does to a creature it touches: health, the obituary, the XP and the anger.
	void strike(Entity* shot, Entity* struck, int damage);

	// Host. nil options take the glow away.
	bool setGlow(std::uint32_t uid, const SamValue& opts, const std::string& ns, std::string& why);

	// Every machine, once a game tick (game.cpp): the lights and the sparks.
	void tick();

	void onFloorChange();

	int glows();   // on this machine, for a test
}
