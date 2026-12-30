/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_grab.hpp
	Desc: a creature held in somebody's hands, and thrown: sam_carry_creature, sam_put_down_creature,
	      sam_throw_creature, sam_get_carried_creature and world.on_creature_landed.

	HELD. At the start of its own turn the creature is put in front of whoever carries it. It counts as
	unable to move (Entity::isMobile), so the game's own code neither walks it nor lets it attack, and as
	PASSABLE, so its carrier can walk and swing, and nothing hits it.

	HEIGHT. The game writes a creature's z from scratch every turn, so z is left alone. Only the place it
	is drawn at is raised, limbs and gear with it, in the one spot the game smooths those places
	(TimerExperiments::updateEntityInterpolationPosition).

	THROWN. It flies in a straight line and falls. The first wall, creature or solid thing on the way
	stops it, and it drops there. world.on_creature_landed comes once a throw. Then it stands on the
	nearest free floor and is itself again.

	LIFETIME. Dropped at a floor change and when the creature is gone or dead. A carrier who is gone or
	dead lets go.

	OP -- host -> client: EntityFirst+12 GRAB [u32 uid][u8 kind: 0 free, 1 held, 2 flying][u32 carrier]
	[u8 was passable][f64 forward][f64 lift][f64 x][f64 y][f64 vx][f64 vy][f64 vup]. Each machine moves
	the creature itself in between, so it does not lag behind the hands that hold it.

	The game's own ENTU can switch PASSABLE on for a client and never off, and one may still be on its way
	when the creature is let go. So the host says what it had before, and a client insists on that for a
	second.

	No-op without a mod: the table is empty, and every hook asks that first. Game build only.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

class Entity;
class Stat;

namespace SAMGrab
{
	// Host. Distances in tiles, speeds in tiles a second. False with `why` when it cannot be done.
	bool carry(std::uint32_t carrier, std::uint32_t uid, double forward, double up, std::string& why);
	bool putDown(std::uint32_t uid, std::string& why);
	bool throwAt(std::uint32_t uid, double yaw, double speed, double up, std::string& why);

	// Any machine.
	std::uint32_t carriedBy(std::uint32_t carrier);   // 0 for empty hands
	bool holds(std::uint32_t uid);                    // held or flying
	double lift(const Entity* e);                     // how much higher to draw it (z grows downwards)

	void act(Entity* my, Stat* myStats);              // host, actMonster: this creature's turn begins
	void onFloorChange();
}
