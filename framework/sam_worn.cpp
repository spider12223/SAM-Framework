/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_worn.cpp
	Desc: see sam_worn.hpp.

-------------------------------------------------------------------------------*/

#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_worn.hpp"
#include "sam_carry.hpp"
#include "sam_items.hpp"
#include "sam_rules.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "items.hpp"
#include "monster.hpp"
#include "net.hpp"
#include "player.hpp"

#include <algorithm>
#include <cmath>
#include <set>

namespace
{
	const char* const OWNER = "*worn";     // no mod's namespace can hold a star
	constexpr int LAST = 750, TOP_UP = 500; // ticks; an icon starts to blink below 250

	bool s_any = false;

	struct Wearer
	{
		std::map<int, int> worn;           // item type -> how many
		std::set<int> effects;             // the ones given here
		bool known = false;                // looked at before, since the run or the floor began
	};
	Wearer s_player[MAXPLAYERS];
	std::map<Uint32, Wearer> s_creature;

	const SAMWhileWorn* powers(int type)
	{
		const SAMItemDef* def = SAMItems::getItem(type);
		return def && !def->whileWorn.empty() ? &def->whileWorn : nullptr;
	}

	std::map<int, int> wornBy(const Stat& s)
	{
		std::map<int, int> out;
		auto count = [&out](const Item* it) { if ( it && powers(it->type) ) { ++out[it->type]; } };
		for ( const Item* it : { s.helmet, s.breastplate, s.gloves, s.shoes, s.shield, s.weapon, s.cloak, s.amulet, s.mask } ) { count(it); }
		for ( const Item* ring : SAMCarry::rings(&s) ) { count(ring); }
		return out;
	}

	// A turned player's gear does nothing, as in the game itself.
	bool gearCounts(const Entity& e) { return !(e.behavior == &actPlayer && e.effectShapeshift != NOTHING); }

	void rules(int player, Uint32 uid, const std::map<int, int>& worn, bool on)
	{
		for ( const auto& w : worn )
		{
			const SAMWhileWorn* p = powers(w.first);
			if ( !p ) { continue; }
			const std::string id = std::to_string(w.first);
			if ( !on )
			{
				if ( player >= 0 ) { SAMRules::removePlayerModifier(player, OWNER, id.c_str()); }
				else { SAMRules::removeMonsterModifier(uid, OWNER, id.c_str()); }
			}
			for ( const auto& st : p->stats )
			{
				if ( !on || st.first >= SAMRules::SAM_ST_COUNT ) { continue; }
				const bool times = st.first == SAMRules::SAM_ST_SPEED;
				const double add = times ? 0.0 : st.second * w.second, mult = times ? std::pow(st.second, w.second) : 1.0;
				if ( player >= 0 ) { SAMRules::addPlayerModifier(player, st.first, OWNER, id.c_str(), add, mult); }
				else { SAMRules::addMonsterModifier(uid, st.first, OWNER, id.c_str(), add, mult); }
			}
			for ( const int effect : p->immuneSlots )
			{
				if ( player >= 0 ) { SAMRules::setPlayerImmunity(player, effect, on, OWNER); }
				else { SAMRules::setMonsterImmunity(uid, effect, on, OWNER); }
			}
		}
	}

	void update(Wearer& w, Entity& e, Stat& s, int player)
	{
		std::map<int, int> now;
		if ( gearCounts(e) ) { now = wornBy(s); }
		const bool changed = now != w.worn;
		if ( changed )
		{
			rules(player, e.getUID(), w.worn, false);
			rules(player, e.getUID(), now, true);
			w.worn = now;
		}
		std::set<int> want;
		for ( const auto& it : now )
		{
			const SAMWhileWorn* p = powers(it.first);
			want.insert(p->effectSlots.begin(), p->effectSlots.end());
		}
		for ( const int effect : want )
		{
			int& left = s.EFFECTS_TIMERS[effect];
			if ( s.getEffectActive(effect) )
			{
				// Someone else's lasts longer: theirs, until it is nearly over. Straight after a load or
				// the stairs, one as short as ours is ours.
				if ( left > 0 && (left < TOP_UP || (!w.known && left <= LAST)) ) { left = LAST; w.effects.insert(effect); }
			}
			else if ( (changed || ticks % 50 < 5) && e.setEffect(effect, true, LAST, true) ) { w.effects.insert(effect); }   // refused: once a second is enough
		}
		for ( auto it = w.effects.begin(); it != w.effects.end(); )
		{
			if ( want.count(*it) ) { ++it; continue; }
			const int left = s.EFFECTS_TIMERS[*it];
			if ( s.getEffectActive(*it) && left > 0 && left <= LAST ) { e.setEffect(*it, false, 0, true); }
			it = w.effects.erase(it);
		}
		w.known = true;
	}
}

const char* const SAMWorn::known = "STR, DEX, CON, INT, PER, CHR, AC, ATTACK, SPEED, VISION, SNEAK_VISION, MAXHP and MAXMP";

int SAMWorn::statKind(const std::string& name)
{
	return name == "MAXHP" ? (int)MAXHP : name == "MAXMP" ? (int)MAXMP : SAMRules::statKindFromName(name.c_str());
}

void SAMWorn::setAny(bool any) { s_any = any; }
void SAMWorn::newFloor() { s_creature.clear(); }
void SAMWorn::newRun() { for ( Wearer& w : s_player ) { w = Wearer(); } s_creature.clear(); }

void SAMWorn::tick()
{
	if ( !s_any || multiplayer == CLIENT || intro || loading || ticks % 5 != 0 ) { return; }
	for ( int i = 0; i < MAXPLAYERS; ++i )
	{
		if ( players[i] && players[i]->entity && stats[i] && stats[i]->HP > 0 ) { update(s_player[i], *players[i]->entity, *stats[i], i); }
	}
	for ( node_t* node = map.creatures ? map.creatures->first : nullptr; node; node = node->next )
	{
		Entity* e = (Entity*)node->element;
		Stat* s = e && e->behavior == &actMonster ? e->getStats() : nullptr;
		if ( !s || s->HP <= 0 ) { continue; }
		auto known = s_creature.find(e->getUID());
		if ( known == s_creature.end() && wornBy(*s).empty() ) { continue; }
		update(s_creature[e->getUID()], *e, *s, -1);
	}
}

void SAMWorn::addMax(const Stat* who, int& hp, int& mp)
{
	if ( !s_any || !who ) { return; }
	for ( const auto& it : wornBy(*who) )
	{
		for ( const auto& st : powers(it.first)->stats )
		{
			if ( st.first == MAXHP ) { hp += (int)st.second * it.second; }
			if ( st.first == MAXMP ) { mp += (int)st.second * it.second; }
		}
	}
}

std::vector<std::string> SAMWorn::lines(const SAMWhileWorn& w, std::string (*nameOf)(int, const std::string&))
{
	std::vector<std::string> out;
	for ( const auto& st : w.stats )
	{
		static const std::map<int, std::string> words = {
			{ SAMRules::SAM_ST_ATTACK, "attack" }, { SAMRules::SAM_ST_VISION, "sight in the dark" },
			{ SAMRules::SAM_ST_SNEAK_VISION, "sight in the dark while sneaking" }, { MAXHP, "max HP" }, { MAXMP, "max MP" } };
		const bool times = st.first == SAMRules::SAM_ST_SPEED;
		const long n = std::lround(times ? (st.second - 1.0) * 100.0 : st.second);
		const auto word = words.find(st.first);
		out.push_back((n < 0 ? "" : "+") + std::to_string(n) + (times ? "% walking speed" : " " + (word != words.end() ? word->second : SAMRules::statKindName(st.first))));
	}
	auto named = [&](const char* start, const std::vector<int>& slots, const std::vector<std::string>& written)
	{
		if ( slots.empty() ) { return; }
		std::string line = start;
		for ( std::size_t i = 0; i < slots.size(); ++i ) { line += (i ? ", [" : "[") + nameOf(slots[i], i < written.size() ? written[i] : std::string()) + "]"; }
		out.push_back(line);
	};
	named("* ", w.effectSlots, w.effects);
	named("* Immune to ", w.immuneSlots, w.immune);
	return out;
}
