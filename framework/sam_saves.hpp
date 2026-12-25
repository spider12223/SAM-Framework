// sam_saves.hpp -- a save keeps meaning what it meant when the set of mods changes.
//
// Barony saves items, races, classes, spells and effects as NUMBERS, and a mod's numbers depend on
// which other mods are on. Every save therefore also carries tables of what each number meant
// (SAMWorldState::collect). resolve() reads them back the moment a save file is parsed and points
// every number at what has that NAME now.
//
// Something whose mod is not on is KEPT, not dropped: it is written into the save as text (one line
// each, "sam_kept") and handed back when its mod is on again, however often the player saved without
// it. Until then a race plays as a human and a class as SAM_CLASS_MISSING. A save without the tables
// is left as it is, so nothing here touches a save made without mods.
#pragma once

#include <string>
#include <vector>

struct SaveGameInfo;

namespace SAMSaves
{
	constexpr const char* kKeptKey = "sam_kept";
	constexpr const char* kItemDataKey = "sam_itemdata";

	void resolve(SaveGameInfo& info);
	// Writes what mods put on this save's items (SAMItemData) into it.
	void addItemData(SaveGameInfo& info);
	// The namespaces of the mods this (resolved) save keeps something for.
	std::vector<std::string> missingMods(const SaveGameInfo& info);

	// The kept lines of the character being played, written into its next save.
	void setKept(const std::string& lines);
	const std::string& kept();
	// Hands kept items and spells whose mod is on to the players of this machine. Called once a
	// saved game has started, before game.on_game_start.
	void giveBack();
}
