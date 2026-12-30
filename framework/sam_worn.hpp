/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_worn.hpp
	Desc: what a mod's item gives whoever wears or holds it: "while_worn" in the item's JSON.

		"while_worn": { "stats": { "STR": 2, "MAXHP": 10, "SPEED": 1.1 },
		                "effects": ["LEVITATING"], "immune": ["POISONED"] }

	The host looks at what players and creatures wear and tells the parts that already exist:
	SAMRules for stats and immunities, Entity::setEffect for effects. MAXHP and MAXMP go where the
	Ring of Resolve's do. So a joiner, a save and an ally need nothing of their own.

	EFFECTS are given for LAST ticks and topped up while the item is on, never for good: if the mod
	is gone the next time a save is opened, they run out by themselves.

	No-op without such an item: tick() and addMax() ask that first.

-------------------------------------------------------------------------------*/

#pragma once

#include <map>
#include <string>
#include <vector>

class Stat;

// An item's "while_worn".
struct SAMWhileWorn
{
	std::map<int, double> stats;           // SAMRules' stat kinds, MAXHP and MAXMP; SPEED multiplies, the rest is added
	std::vector<std::string> effects;      // as written
	std::vector<std::string> immune;
	std::vector<int> effectSlots;          // once every mod is loaded; an unknown name is not in it
	std::vector<int> immuneSlots;
	bool empty() const { return stats.empty() && effects.empty() && immune.empty(); }
};

namespace SAMWorn
{
	enum { MAXHP = 100, MAXMP };           // behind SAMRules' own kinds

	// "STR" -> its kind, -1 for a word that is none. `known` lists them for a message.
	int statKind(const std::string& name);
	extern const char* const known;

	void setAny(bool any);                 // the loader: is there any such item?
	void tick();                           // host, every tick
	void addMax(const Stat* who, int& hp, int& mp);
	void newFloor();                       // creatures' uids start over
	void newRun();

	// The tooltip's lines, worded as the game's own: "+2 STR" and so on. nameOf turns an effect slot and what the modder wrote into a name.
	std::vector<std::string> lines(const SAMWhileWorn& w, std::string (*nameOf)(int slot, const std::string& written));
}
