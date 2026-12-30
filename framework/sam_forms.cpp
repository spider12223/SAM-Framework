/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_forms.cpp
	Desc: turning a player into a creature. See sam_forms.hpp.

-------------------------------------------------------------------------------*/

#include "sam_forms.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "monster.hpp"
#include "net.hpp"
#include "player.hpp"
#include "classdescriptions.hpp"   // NUMAPPEARANCES
#include "engine/audio/sound.hpp"
#include "magic/magic.hpp"         // the puff of particles

#include "sam_event.hpp"
#include "sam_net.hpp"

#include <algorithm>
#include <vector>

namespace
{
	const std::vector<Monster> SHAPES = { RAT, SPIDER, TROLL, CREATURE_IMP };
	const std::vector<Monster> RACES = { HUMAN, SKELETON, VAMPIRE, SUCCUBUS, INCUBUS, GOATMAN, GOBLIN,
		INSECTOID, AUTOMATON, GNOME, GREMLIN, DRYAD, MYCONID, SALAMANDER };

	constexpr int SKILL_POLYMORPH = 50, SKILL_SHAPESHIFT = 53;   // the entity skills that hold the form

	std::string s_seen[MAXPLAYERS];
	bool s_watched[MAXPLAYERS] = {};

	bool isShape(Monster m) { return std::find(SHAPES.begin(), SHAPES.end(), m) != SHAPES.end(); }

	Monster creatureNamed(const std::string& name)
	{
		for ( const auto* list : { &SHAPES, &RACES } )
		{
			for ( Monster m : *list ) { if ( name == monstertypename[m] ) { return m; } }
		}
		return NOTHING;
	}

	Entity* bodyOf(int player)
	{
		return ( player >= 0 && player < MAXPLAYERS && players[player] && stats[player] ) ? players[player]->entity : nullptr;
	}

	void puff(Entity* me)
	{
		playSoundEntity(me, 400, 92);
		createParticleDropRising(me, 593, 1.f);
		serverSpawnMiscParticles(me, PARTICLE_EFFECT_RISING_DROP, 593);
	}

	void dropForm(Entity* me, Stat* s)
	{
		// What SPELL_REVERT_FORM does: an imp gets a moment in the air, so it can land beside a pit.
		const bool wasImp = me->effectShapeshift == CREATURE_IMP;
		if ( s->getEffectActive(EFF_SHAPESHIFT) ) { me->setEffect(EFF_SHAPESHIFT, false, 0, true); }
		if ( s->getEffectActive(EFF_POLYMORPH) ) { me->setEffect(EFF_POLYMORPH, false, 0, true); }
		me->effectShapeshift = NOTHING;
		me->effectPolymorph = NOTHING;
		serverUpdateEntitySkill(me, SKILL_SHAPESHIFT);
		serverUpdateEntitySkill(me, SKILL_POLYMORPH);
		if ( wasImp && !isLevitating(s) )
		{
			s->setEffectActive(EFF_LEVITATING, 1);
			s->EFFECTS_TIMERS[EFF_LEVITATING] = 5;
		}
	}

	// Creatures decide who is an enemy by what the player is now.
	void meetAgain(Entity* me)
	{
		for ( node_t* node = map.creatures->first; node; node = node->next )
		{
			Entity* creature = (Entity*)node->element;
			if ( creature && creature->behavior == &actMonster && creature->monsterTarget == me->getUID() && !creature->checkEnemy(me) )
			{
				creature->monsterReleaseAttackTarget();
			}
		}
	}

	void forgetAll()
	{
		for ( int p = 0; p < MAXPLAYERS; ++p ) { s_seen[p].clear(); s_watched[p] = false; }
	}
	SAMNet::ClearHook s_clearHook(&forgetAll);
	SAMNet::ForgetHook s_forgetHook(&forgetAll);
}

std::string SAMForms::formOf(int player)
{
	const Entity* me = bodyOf(player);
	if ( !me ) { return std::string(); }
	if ( me->effectShapeshift > NOTHING && me->effectShapeshift < NUMMONSTERS ) { return monstertypename[me->effectShapeshift]; }
	if ( me->effectPolymorph > NUMMONSTERS ) { return monstertypename[HUMAN]; }   // 100 + which human
	if ( me->effectPolymorph > NOTHING && me->effectPolymorph < NUMMONSTERS ) { return monstertypename[me->effectPolymorph]; }
	return std::string();
}

bool SAMForms::transform(int player, const std::string& creature, int ticks, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	Entity* me = bodyOf(player);
	if ( !me || stats[player]->HP <= 0 ) { why = "player " + std::to_string(player) + " has no living character."; return false; }
	const Monster into = creatureNamed(creature);
	if ( into == NOTHING )
	{
		why = "a player cannot become '" + creature + "'. These work:";
		for ( const auto* list : { &SHAPES, &RACES } ) { for ( Monster m : *list ) { why += std::string(" ") + monstertypename[m]; } }
		why += ". For the look of anything else, use sam_set_player_body.";
		return false;
	}
	Stat* s = stats[player];
	const bool shape = isShape(into);
	const int effect = shape ? EFF_SHAPESHIFT : EFF_POLYMORPH;
	if ( me->effectShapeshift != NOTHING || me->effectPolymorph != NOTHING ) { dropForm(me, s); }
	if ( !me->setEffect(effect, true, ticks > 0 ? ticks : -1, true, true, true, true) )
	{
		why = "player " + std::to_string(player) + " is immune to " + (shape ? "SHAPESHIFT" : "POLYMORPH") + ", or a mod refused it.";
		return false;
	}
	if ( shape ) { me->effectShapeshift = into; }
	else { me->effectPolymorph = into == HUMAN ? 100 + (int)(s->stat_appearance % NUMAPPEARANCES) : (int)into; }
	serverUpdateEntitySkill(me, shape ? SKILL_SHAPESHIFT : SKILL_POLYMORPH);
	s->type = into;   // actPlayer does this next tick; the creatures below ask now
	spawnExplosion(me->x, me->y, me->z);
	puff(me);
	meetAgain(me);
	return true;
}

bool SAMForms::end(int player)
{
	Entity* me = bodyOf(player);
	if ( multiplayer == CLIENT || !me ) { return false; }
	if ( me->effectShapeshift == NOTHING && me->effectPolymorph == NOTHING ) { return false; }
	dropForm(me, stats[player]);
	puff(me);
	return true;
}

void SAMForms::watch(int player)
{
	if ( !bodyOf(player) ) { return; }
	const Entity* me = players[player]->entity;
	if ( s_watched[player] && s_seen[player].empty() && me->effectShapeshift == NOTHING && me->effectPolymorph == NOTHING ) { return; }
	const std::string now = formOf(player);
	const std::string before = s_seen[player];
	const bool first = !s_watched[player];
	s_watched[player] = true;
	s_seen[player] = now;
	if ( first || now == before ) { return; }   // a loaded game: the player was in it already
	SamEvent("player.on_form_changed").i("player", player).s("form", now).s("previous", before).fire();
}
