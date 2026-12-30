// sam_saves.cpp -- see sam_saves.hpp.
#include "sam_saves.hpp"
#include "sam_carry.hpp"
#include "sam_item_data.hpp"
#include "sam_classes.hpp"
#include "sam_effects.hpp"
#include "sam_items.hpp"
#include "sam_logger.hpp"
#include "sam_mp_inventory.hpp"   // listFor
#include "sam_races.hpp"
#include "sam_spells.hpp"

#include "main.hpp"
#include "net.hpp"   // messagePlayer
#include "game.hpp"
#include "stat.hpp"
#include "items.hpp"
#include "player.hpp"
#include "scores.hpp"

#include <algorithm>
#include <cstdlib>
#include <map>
#include <set>
#include <sstream>

namespace SAMSaves
{
namespace
{
	using Player = SaveGameInfo::Player;
	using ItemList = std::vector<Player::stat_t::item_t>;

	std::string s_kept;

	int itemNow(const std::string& name)   { return SAMItems::itemIdForIdString(name); }
	int raceNow(const std::string& name)   { return SAMRaces::raceIdForIdString(name); }
	int classNow(const std::string& name)  { return SAMClasses::classIdForIdString(name); }
	int effectNow(const std::string& name) { return SAMEffects::idForName(name); }
	int spellNow(const std::string& name)
	{
		const SAMSpellDef* def = SAMSpells::getSpellByName(name);
		return def ? def->numericId : -1;
	}

	std::vector<std::string> split(const std::string& text, char by)
	{
		std::vector<std::string> out;
		std::stringstream in(text);
		for ( std::string part; std::getline(in, part, by); ) { out.push_back(part); }
		return out;
	}

	// One table: what each number in the save meant, and what it is now.
	struct Meaning
	{
		std::map<int, int> now;            // number in the save -> number today
		std::map<int, std::string> gone;   // number in the save -> name, its mod is not on

		Meaning(const SaveGameInfo& info, const char* key, int (*find)(const std::string&))
		{
			for ( const auto& kv : info.additional_data )
			{
				if ( kv.first != key ) { continue; }
				for ( const std::string& entry : split(kv.second, ';') )
				{
					const size_t eq = entry.find('=');
					if ( eq == std::string::npos || eq + 1 >= entry.size() ) { continue; }
					const int id = std::atoi(entry.c_str());
					const std::string name = entry.substr(eq + 1);
					const int today = find(name);
					if ( today >= 0 ) { now[id] = today; }
					else { gone[id] = name; }
				}
			}
		}
		// False when the mod is not on. A number the table does not name stays as it is.
		bool point(int& id) const
		{
			const auto it = now.find(id);
			if ( it != now.end() ) { id = it->second; }
			return gone.find(id) == gone.end() || it != now.end();
		}
		bool point(Uint32& id) const
		{
			int n = (int)id;
			const bool ok = point(n);
			id = (Uint32)n;
			return ok;
		}
	};

	// An index into a list that lost `removed` (ascending). UINT32_MAX = it was one of them.
	Uint32 shifted(Uint32 index, const std::vector<size_t>& removed)
	{
		if ( index == UINT32_MAX || std::find(removed.begin(), removed.end(), index) != removed.end() ) { return UINT32_MAX; }
		return index - (Uint32)std::count_if(removed.begin(), removed.end(), [index](size_t r) { return r < index; });
	}

	struct Resolver
	{
		SaveGameInfo& info;
		const Meaning items, races, classes, spells, effects;
		std::string kept;

		explicit Resolver(SaveGameInfo& save) : info(save),
			items(save, "sam_itemids", itemNow), races(save, "sam_raceids", raceNow), classes(save, "sam_classids", classNow),
			spells(save, "sam_spellids", spellNow), effects(save, "sam_effectids", effectNow) {}

		void keep(const char* kind, int player, const std::string& name, const std::string& rest = std::string())
		{
			kept += std::string(kind) + "|" + std::to_string(player) + "|" + name + rest + "\n";
		}

		// `owner` gets the item back; -1 = nobody (a remote player's gear is kept in that player's own save).
		std::vector<size_t> pointItems(ItemList& list, int owner)
		{
			std::vector<size_t> removed;
			ItemList stay;
			for ( size_t i = 0; i < list.size(); ++i )
			{
				Player::stat_t::item_t it = list[i];
				if ( it.type == (Uint32)SPELL_ITEM && it.appearance >= (Uint32)SAM_SPELL_ID_BASE )
				{
					if ( !spells.point(it.appearance) ) { removed.push_back(i); continue; }   // kept with the spell itself
				}
				else if ( it.type >= (Uint32)SAM_ITEM_ID_BASE && !items.point(it.type) )
				{
					removed.push_back(i);
					if ( owner >= 0 )
					{
						keep("item", owner, items.gone.at((int)it.type), "|" + std::to_string(it.status) + "|" + std::to_string(it.appearance)
							+ "|" + std::to_string(it.beatitude) + "|" + std::to_string(it.count) + "|" + std::to_string((int)it.identified));
					}
					continue;
				}
				stay.push_back(it);
			}
			list.swap(stay);
			return removed;
		}

		// `effectOwner`: the player who gets a missing effect back, -1 = nobody (an ally's).
		std::vector<size_t> pointStat(Player::stat_t& st, int itemOwner, int effectOwner)
		{
			const std::vector<size_t> removed = pointItems(st.inventory, itemOwner);
			for ( auto& slot : st.player_equipment ) { slot.second = shifted(slot.second, removed); }
			pointItems(st.void_chest_inventory, itemOwner);
			for ( auto& bag : st.player_lootbags ) { pointItems(bag.second.items, itemOwner); }
			// Rebuilt, not edited: item_t has no copy assignment.
			std::vector<std::pair<std::string, Player::stat_t::item_t>> gear;
			for ( const auto& slot : st.npc_equipment )
			{
				ItemList one(1, slot.second);
				pointItems(one, itemOwner);
				if ( !one.empty() ) { gear.push_back(std::make_pair(slot.first, one[0])); }
			}
			st.npc_equipment.swap(gear);

			for ( const auto& e : effects.gone )
			{
				if ( effectOwner < 0 || e.first >= (int)st.EFFECTS.size() || !st.EFFECTS[e.first] ) { continue; }
				const int timer = e.first < (int)st.EFFECTS_TIMERS.size() ? st.EFFECTS_TIMERS[e.first] : 0;
				keep("effect", effectOwner, e.second, "|" + std::to_string(st.EFFECTS[e.first]) + "|" + std::to_string(timer));
			}
			for ( std::vector<int>* v : { &st.EFFECTS, &st.EFFECTS_TIMERS, &st.EFFECTS_ACCRETION_TIME } )
			{
				const std::vector<int> was = *v;
				const int size = (int)was.size();
				for ( const auto& e : effects.gone ) { if ( e.first < size ) { (*v)[e.first] = 0; } }
				for ( const auto& e : effects.now ) { if ( e.first < size ) { (*v)[e.first] = 0; } }
				for ( const auto& e : effects.now ) { if ( e.first < size && e.second < size ) { (*v)[e.second] = was[e.first]; } }
			}
			return removed;
		}
	};

	void pointSpells(Resolver& r, Player& p, int c)
	{
		std::vector<Uint32> stay;
		std::vector<size_t> removed;
		for ( size_t i = 0; i < p.spells.size(); ++i )
		{
			Uint32 id = p.spells[i];
			if ( r.spells.point(id) ) { stay.push_back(id); continue; }
			r.keep("spell", c, r.spells.gone.at((int)id));
			removed.push_back(i);
		}
		p.spells.swap(stay);
		p.selected_spell = shifted(p.selected_spell, removed);
		for ( Uint32& index : p.selected_spell_alternate ) { index = shifted(index, removed); }

		std::vector<int> learned;
		for ( int id : p.learnedSpells ) { if ( r.spells.point(id) ) { learned.push_back(id); } }
		p.learnedSpells.swap(learned);
		for ( auto* counters : { &p.sustainedSpellIDCounter, &p.escalatingSpellRngRolls } )
		{
			std::vector<std::pair<int, int>> kept;
			for ( auto pair : *counters ) { if ( r.spells.point(pair.first) ) { kept.push_back(pair); } }
			counters->swap(kept);
		}
	}

	// A kept race, class or effect whose mod is on again goes back into the save's own numbers. True when done with.
	bool restore(SaveGameInfo& info, const std::vector<std::string>& f)
	{
		const size_t c = (size_t)std::atoi(f[1].c_str());
		if ( c >= info.players.size() ) { return true; }
		Player& p = info.players[c];
		if ( f[0] == "race" )
		{
			const int id = raceNow(f[2]);
			if ( id >= 0 && p.race == (Uint32)RACE_HUMAN ) { p.race = (Uint32)id; }
			return id >= 0;
		}
		if ( f[0] == "class" )
		{
			const int id = classNow(f[2]);
			if ( id >= 0 && p.char_class == (Uint32)SAM_CLASS_MISSING ) { p.char_class = (Uint32)id; }
			return id >= 0;
		}
		if ( f[0] == "effect" && f.size() >= 5 )
		{
			const int slot = effectNow(f[2]);
			if ( slot < 0 ) { return false; }
			if ( slot < (int)p.stats.EFFECTS.size() && slot < (int)p.stats.EFFECTS_TIMERS.size() && !p.stats.EFFECTS[slot] )
			{
				p.stats.EFFECTS[slot] = std::atoi(f[3].c_str());
				p.stats.EFFECTS_TIMERS[slot] = std::atoi(f[4].c_str());
			}
			return true;
		}
		return false;   // items and spells: giveBack()
	}

	bool isOn(const std::string& kind, const std::string& name)
	{
		return (kind == "item" ? itemNow(name) : kind == "spell" ? spellNow(name) : kind == "race" ? raceNow(name)
			: kind == "class" ? classNow(name) : effectNow(name)) >= 0;
	}

	std::vector<std::string> namespacesOff(const std::string& kept)
	{
		std::set<std::string> out;
		for ( const std::string& line : split(kept, '\n') )
		{
			const auto f = split(line, '|');
			if ( f.size() >= 3 && !isOn(f[0], f[2]) ) { out.insert(f[2].substr(0, f[2].find(':'))); }
		}
		return std::vector<std::string>(out.begin(), out.end());
	}
}

void resolve(SaveGameInfo& info)
{
	Resolver r(info);
	const bool joiner = info.multiplayer_type == CLIENT || info.multiplayer_type == DIRECTCLIENT;
	for ( int c = 0; c < (int)info.players.size(); ++c )
	{
		Player& p = info.players[c];
		if ( !r.races.point(p.race) ) { r.keep("race", c, r.races.gone.at((int)p.race)); p.race = (Uint32)RACE_HUMAN; }
		if ( !r.classes.point(p.char_class) ) { r.keep("class", c, r.classes.gone.at((int)p.char_class)); p.char_class = (Uint32)SAM_CLASS_MISSING; }
		pointSpells(r, p, c);

		const bool here = !p.stats.player_equipment.empty();   // only written for a player of the machine that saved
		const std::vector<size_t> removed = r.pointStat(p.stats, here ? c : -1, c);
		for ( int i = 0; i < NUM_HOTBAR_SLOTS; ++i )
		{
			p.hotbar[i] = shifted(p.hotbar[i], removed);
			for ( auto& bar : p.hotbar_alternate ) { bar[i] = shifted(bar[i], removed); }
		}
		std::vector<std::pair<int, int>> progress;
		for ( const auto& a : p.appraisal_item_progress )
		{
			const Uint32 index = shifted((Uint32)a.first, removed);
			if ( index != UINT32_MAX ) { progress.push_back(std::make_pair((int)index, a.second)); }
		}
		p.appraisal_item_progress.swap(progress);
		// An ally's gear goes to its leader, or to the host when the leader plays on another machine.
		for ( auto& ally : p.followers ) { r.pointStat(ally, joiner ? -1 : here ? c : info.player_num, -1); }
	}

	auto& data = info.additional_data;
	for ( size_t i = 0; i < data.size(); )
	{
		if ( data[i].first != kKeptKey ) { ++i; continue; }
		for ( const std::string& line : split(data[i].second, '\n') )
		{
			const auto f = split(line, '|');
			if ( f.size() >= 3 && !restore(info, f) ) { r.kept += line + "\n"; }
		}
		data.erase(data.begin() + i);
	}
	// The engine keeps the race a second time, as MISC_FLAGS[4] (stat.hpp), and loads that copy last.
	for ( Player& p : info.players )
	{
		if ( p.stats.MISC_FLAGS.size() > 4 && (p.race >= (Uint32)SAM_RACE_ID_BASE || p.stats.MISC_FLAGS[4] >= SAM_RACE_ID_BASE) )
		{
			p.stats.MISC_FLAGS[4] = (int)p.race;
		}
	}
	if ( !r.kept.empty() ) { data.push_back(std::make_pair(std::string(kKeptKey), r.kept)); }
}

std::vector<std::string> missingMods(const SaveGameInfo& info)
{
	for ( const auto& kv : info.additional_data ) { if ( kv.first == kKeptKey ) { return namespacesOff(kv.second); } }
	return {};
}

void addItemData(SaveGameInfo& info)
{
	if ( !SAMItemData::any() ) { return; }
	std::set<Uint32> used;
	const auto note = [&used](const Player::stat_t& st)
	{
		for ( const auto& it : st.inventory ) { used.insert(it.appearance); }
		for ( const auto& it : st.void_chest_inventory ) { used.insert(it.appearance); }
		for ( const auto& bag : st.player_lootbags ) { for ( const auto& it : bag.second.items ) { used.insert(it.appearance); } }
		for ( const auto& slot : st.npc_equipment ) { used.insert(slot.second.appearance); }
	};
	for ( const Player& p : info.players )
	{
		note(p.stats);
		for ( const auto& f : p.followers ) { note(f); }
	}
	for ( int c = 0; c < MAXPLAYERS; ++c )   // a joiner's backpack is in their own save; the table is the host's
	{
		const list_t* pack = SAMMpInventory::listFor(c);
		for ( const node_t* node = pack ? pack->first : nullptr; node; node = node->next ) { used.insert(((const Item*)node->element)->appearance); }
	}
	for ( const std::string& line : split(s_kept, '\n') )
	{
		const auto f = split(line, '|');
		if ( f.size() >= 5 && f[0] == "item" ) { used.insert((Uint32)std::strtoul(f[4].c_str(), nullptr, 10)); }
	}
	SAMCarry::itemNumbers(used);
	const std::string json = SAMItemData::save(used);
	if ( !json.empty() ) { info.additional_data.push_back(std::make_pair(std::string(kItemDataKey), json)); }
}

void setKept(const std::string& lines) { s_kept = lines; }
const std::string& kept() { return s_kept; }

void giveBack()
{
	if ( s_kept.empty() ) { return; }
	std::string still;
	int given = 0;
	for ( const std::string& line : split(s_kept, '\n') )
	{
		const auto f = split(line, '|');
		const int c = f.size() >= 3 ? std::atoi(f[1].c_str()) : -1;
		const bool here = c >= 0 && c < MAXPLAYERS && players[c] && players[c]->isLocalPlayer();
		if ( here && f[0] == "spell" && spellNow(f[2]) >= 0 )
		{
			SAMSpells::grantCustomSpell(c, f[2]);
		}
		else if ( here && f[0] == "item" && f.size() >= 8 && itemNow(f[2]) >= 0 && players[c]->inventoryUI.bItemInventoryHasFreeSlot() )
		{
			Item* item = newItem((ItemType)itemNow(f[2]), (Status)std::atoi(f[3].c_str()), (Sint16)std::atoi(f[5].c_str()),
				(Sint16)std::atoi(f[6].c_str()), (Uint32)std::strtoul(f[4].c_str(), nullptr, 10), f[7] == "1", nullptr);
			itemPickup(c, item, nullptr, false, false);
			free(item);
		}
		else { still += line + "\n"; continue; }
		++given;
		SAM_INFO("WORLD", "Given back to player " + std::to_string(c) + ": " + f[0] + " [" + f[2] + "], its mod is on again.");
	}
	s_kept = still;
	if ( given > 0 )
	{
		messagePlayer(clientnum, MESSAGE_MISC, "[S.A.M] %d thing(s) this save was keeping are back, their mod is on again.", given);
	}
	const std::vector<std::string> off = namespacesOff(s_kept);
	if ( off.empty() ) { return; }
	std::string names;
	for ( const std::string& ns : off ) { names += (names.empty() ? "" : ", ") + ns; }
	SAM_WARN("WORLD", "This save keeps things from mods that are not on (" + names + "). They come back when the mods are on:\n" + s_kept);
	messagePlayer(clientnum, MESSAGE_MISC, "[S.A.M] This save keeps things from mods that are not on: %s", names.c_str());
}
}
