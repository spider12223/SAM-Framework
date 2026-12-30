/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_forms.hpp
	Desc: turning a player into a creature.

	The game has two ways to do it, and a script gets both through one name:
	  * a shapeshift (rat, spider, troll, imp), which plays as that creature: its speed, its
	    stats, its hands and no equipment;
	  * a polymorph (every playable race), which changes the body and keeps the equipment.
	How the player LOOKS while in a form is a separate choice: SAMBodies::setPlayerBody.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>

namespace SAMForms
{
	// Host. ticks <= 0 lasts until it is ended. False with `why`.
	bool transform(int player, const std::string& creature, int ticks, std::string& why);
	// Host. False when the player was in no form.
	bool end(int player);
	// Any machine: the creature the player is turned into, "" in their own shape.
	std::string formOf(int player);
	// Host, once a tick from actPlayer: fires player.on_form_changed, whatever changed it.
	void watch(int player);
}
