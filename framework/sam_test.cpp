/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_test.cpp
	Desc: see sam_test.hpp.

-------------------------------------------------------------------------------*/

// Barony headers pull in <windows.h>; stop it defining min()/max() macros.
// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_test.hpp"
#include "sam_logger.hpp"
#include "sam_loader.hpp"   // samScriptLoadFailures

#include "main.hpp"        // mainloop, PHYSFS, datadir, TICKS_PER_SECOND, ticks
#include "mod_tools.hpp"   // Mods::mountedFilepaths, Mods::loadMods
#include "game.hpp"        // loadnextlevel, currentlevel, intro
#include "player.hpp"      // players[]
#include "stat.hpp"        // stats[0]: -samtestrace puts the race on
#include "sam_classes.hpp"
#include "sam_races.hpp"   // -samtestrace: the race registry
#include "sam_saves.hpp"
#include "sam_models.hpp"  // idForModelIndex: names a mod's model in the compendium log
#include "sam_bodies.hpp"  // the kit probe counts the creature parts a mod drew
#include "files.hpp"       // openDataFile: models.txt names the game's models in that log
#include "sam_sounds.hpp"  // idForEngineIndex: names a race's emote sound in the log
#include "sam_ally_items.hpp" // -samtestprobe=allygive: a player's half of a give to an ally
#include "sam_net.hpp"     // SAMNet::Writer: that half's request, as the host would send it
#include "sam_items.hpp"   // SAMItems::destroyNow: the probe takes its leftovers away again
#include "items.hpp"       // newItem, uidToItem
#include "sam_spells.hpp"  // -samtestprobe=select:<spell>: the spell to put in player 1's hands
#include "magic/magic.hpp" // getSpellFromID
#include "sam_party.hpp"   // -samtestorders: the party members an order goes to
#include "monster.hpp"     // ALLY_CMD_*
#include "collision.hpp"   // entityDist
#include "sam_colors.hpp"  // -samtestprobe=colors: what a colour reaches
#include "sam_travel.hpp"  // -samtestprobe=screen: the label over an exit
#include "sam_tuning.hpp"  // -samtestprobe=kit: a worn weight, a draw time, a drawn size
#include "sam_mp_input.hpp" // -samtestprobe=kit: a mod's entry in an item's menu
#include "sam_nametags.hpp" // -samtestprobe=screen: the nametags a joiner draws
#include "sam_lua_runtime.hpp" // sendModPacket: what the joiner saw, to the host's test
#include "interface/interface.hpp" // FollowerMenu
#include "ui/Frame.hpp"
#include "ui/Button.hpp"
#include "ui/Field.hpp"
#include "ui/Image.hpp"
#include "menu.hpp"        // doNewGame: -samtestreload
#include "scores.hpp"      // loadingsavegame
#include <algorithm>       // std::max

#include <cstdio>
#include <cstdlib>
#include <cstring>

static const char* MOD = "TEST";


namespace SAMTest
{
namespace
{
	bool s_active = false;
	std::vector<std::string> s_mods;
	std::string s_class = "barbarian";
	Lobby s_lobbyRole = Lobby::None;
	std::string s_joinAddress;
	int s_hostPort = 0;
	// (v3.2.0) -samtestrace: a custom race's "namespace:race", or empty for the class's own.
	std::string s_race;
	// A fixed default, not a random one: the whole point is that the same command twice
	// walks the same dungeon, so a failure can be looked at again.
	unsigned int s_seed = 0x5A4D0001u;
	bool s_seedGiven = true;
	int s_timeout = 180;
	int s_floor = 0;
	// -samtestmodifiers: one HELD_* mask per claimed-use decision, taken in order.
	bool s_modifiersGiven = false;
	std::vector<unsigned> s_modifiers;
	std::size_t s_modifierNext = 0;
	Uint32 s_lastDescend = 0;
	// (from 3.14.0) -samtestprobe=<name>: one engine-level check run once the game has begun.
	std::string s_probe;
	bool s_probed = false;
	// -samtestescape: the game ticks on which Escape is pressed (see onGameTick).
	std::vector<long long> s_escapeTicks;
	// -samtestorders: the order given to every party member on a game tick (see onGameTick).
	std::vector<std::pair<long long, std::string>> s_orders;
	long long s_gameTicks = 0;
	// -samtestreload: the game tick after which the run is continued from its save.
	long long s_reloadTick = 0;
	// -samtestcontinue: start from the save the last run left instead of a new character.
	bool s_continue = false;

	// 0 every check passed, 1 something failed, 2 nothing ever finished, 3 the mods would
	// not load. Starts at 2: a run that dies without reaching done() has not passed, and
	// "the test never finished" is the honest name for that.
	int s_exitCode = 2;
	bool s_finished = false;
	Uint32 s_startMs = 0;
	bool s_started = false;

	// Everything after the '=' of a flag, or null when the flag does not match.
	const char* valueOf(const char* arg, const char* flag)
	{
		const std::size_t n = std::strlen(flag);
		if ( std::strncmp(arg, flag, n) != 0 ) { return nullptr; }
		return arg + n;
	}

	void splitMods(const char* csv)
	{
		std::string cur;
		for ( const char* p = csv; ; ++p )
		{
			if ( *p == ',' || *p == '\0' )
			{
				// Trim: a command line written by hand tends to have spaces after the commas.
				while ( !cur.empty() && (cur.front() == ' ' || cur.front() == '"') ) { cur.erase(cur.begin()); }
				while ( !cur.empty() && (cur.back() == ' ' || cur.back() == '"') ) { cur.pop_back(); }
				if ( !cur.empty() ) { s_mods.push_back(cur); }
				cur.clear();
				if ( *p == '\0' ) { break; }
				continue;
			}
			cur += *p;
		}
	}

	// Take the stairs, for a mod whose checks run on arriving at a floor. game.on_level_entered
	// is fired from the level-change path (game.cpp, inside `if (loadnextlevel)`), and the floor
	// a new game opens on does not go through it -- so a test written around that event has
	// nothing to react to until something descends. This is the same flag /nextlevel sets.
	void driveToFloor()
	{
		if ( s_floor <= 0 ) { return; }
		if ( currentlevel >= s_floor ) { s_floor = 0; return; }   // there: a mod that goes back up is left alone
		if ( loadnextlevel || loading || intro ) { return; }
		if ( multiplayer == CLIENT ) { return; }
		if ( !players[0] || !players[0]->entity ) { return; }   // the game has not really begun
		// A second between floors: the load itself runs no ticks, and asking again while one is
		// in flight would skip a floor the mod was meant to see.
		if ( s_lastDescend != 0 && (Uint32)(ticks - s_lastDescend) < TICKS_PER_SECOND ) { return; }
		s_lastDescend = ticks;
		loadnextlevel = true;
		SAM_INFO(MOD, "Test run: taking the stairs down to floor " + std::to_string(currentlevel + 1)
			+ " of " + std::to_string(s_floor) + ".");
	}

	// ---- -samtestprobe=screen ---------------------------------------------------------
	std::map<std::string, std::string> s_seen, s_seenNow;   // reported so far; this frame's

	// Numbered: two messages can arrive the wrong way round, and the host keeps the later one. Logged here too.
	void report(const std::string& what, const std::string& value)
	{
		static int count = 0;
		SAM_INFO(MOD, "screen " + what + "=" + value);
		SAMLua::sendModPacket(0, "screen", std::to_string(++count) + ":" + what + "=" + value);
	}

	// "w~ns~panel~id|o" -> "panel/id" and 'o' (sam_ui.cpp names an item button's parts so).
	bool itemPart(const char* name, std::string& id, char& part)
	{
		const std::string n = name ? name : "";
		const std::size_t a = n.find('~', 2), bar = n.rfind('|');
		if ( n.compare(0, 2, "w~") != 0 || a == std::string::npos || bar == std::string::npos || bar + 2 != n.size() ) { return false; }
		id = n.substr(a + 1, bar - a - 1);
		std::replace(id.begin(), id.end(), '~', '/');
		part = n[bar + 1];
		return true;
	}

	void pushMouse(Uint32 type, SDL_Rect at, Uint8 button)
	{
		SDL_Event e;
		SDL_zero(e);
		e.type = type;
		const int x = (at.x + at.w / 2) * xres / Frame::virtualScreenX, y = (at.y + at.h / 2) * yres / Frame::virtualScreenY;
		if ( type == SDL_MOUSEMOTION ) { e.motion.timestamp = SDL_GetTicks(); e.motion.x = x; e.motion.y = y; }
		else { e.button.button = button; e.button.x = x; e.button.y = y; }
		SDL_PushEvent(&e);
	}

	void pushEscape(Uint32 type)
	{
		SDL_Event e;
		SDL_zero(e);
		e.type = type;
		e.key.keysym.sym = SDLK_ESCAPE;
		e.key.keysym.scancode = SDL_SCANCODE_ESCAPE;
		SDL_PushEvent(&e);
	}

	// The hands: once per run, on the first item button that shows.
	void clickThrough(Button* b)
	{
		// Ticks after the step before: a slow frame can pass several ticks at once, and must not skip a step.
		static const Uint32 wait[] = { 25, 3, 7, 5, 15, 5, 20, 5 };
		static Uint32 last = 0;
		static std::size_t step = 0;
		if ( !last ) { last = ticks; }
		if ( step >= sizeof wait / sizeof wait[0] || ticks - last < wait[step] ) { return; }
		last = ticks;
		const SDL_Rect at = b->getAbsoluteSize();
		switch ( step++ )
		{
			case 0: case 1: pushMouse(SDL_MOUSEMOTION, at, 0); break;   // the engine swallows a session's first
			case 2: pushMouse(SDL_MOUSEBUTTONDOWN, at, SDL_BUTTON_RIGHT); break;
			case 3: pushMouse(SDL_MOUSEBUTTONUP, at, SDL_BUTTON_RIGHT); break;
			case 4: pushMouse(SDL_MOUSEBUTTONDOWN, at, SDL_BUTTON_LEFT); break;
			case 5: pushMouse(SDL_MOUSEBUTTONUP, at, SDL_BUTTON_LEFT); break;
			case 6: pushEscape(SDL_KEYDOWN); break;
			case 7: pushEscape(SDL_KEYUP); break;
			default: break;
		}
	}

	// The average colour of a picture as the interface gets it, "RRGGBB".
	std::string pictureColor(const char* name)
	{
		const Image* image = Image::get(name);
		const SDL_Surface* s = image ? image->getSurf() : nullptr;
		if ( !s ) { return "missing"; }
		unsigned long long sum[3] = { 0, 0, 0 }, n = 0;
		for ( int y = 0; y < s->h; ++y )
		{
			const Uint8* p = (const Uint8*)s->pixels + y * s->pitch;
			for ( int x = 0; x < s->w; ++x, p += 4 )
			{
				if ( p[3] ) { ++n; for ( int c = 0; c < 3; ++c ) { sum[c] += p[c]; } }
			}
		}
		char out[16];
		snprintf(out, sizeof(out), "%02X%02X%02X", (unsigned)(sum[0] / std::max(1ull, n)), (unsigned)(sum[1] / std::max(1ull, n)), (unsigned)(sum[2] / std::max(1ull, n)));
		return out;
	}
	const char* const HOTBAR_BOX = "*#images/ui/HUD/hotbar/HUD_Quickbar_Slot_Box_02.png";

	void watchScreen()
	{
		if ( intro || loading || clientnum < 0 || clientnum >= MAXPLAYERS || !players[clientnum] || !gui || !map.entities ) { return; }
		for ( node_t* node = map.entities->first; node; node = node->next )
		{
			Entity* tag = (Entity*)node->element;
			const SAMNametags::Style* st = tag->behavior == &actSpriteNametag ? SAMNametags::styleForTag(tag) : nullptr;
			if ( !st ) { continue; }
			char buf[96];
			Uint8 r, g, b, a;
			getColor((Uint32)tag->skill[1], &r, &g, &b, &a);
			Entity* of = uidToEntity(tag->parent);
			snprintf(buf, sizeof buf, "|%02X%02X%02X%02X|%d|%.1f", r, g, b, a, st->glow ? 1 : 0, of ? of->z - 6 - tag->z : -99.0);
			s_seenNow["tag:" + std::to_string(tag->parent)] = st->name + buf;
		}
		for ( auto& kv : players[clientnum]->worldUI.worldTooltipDialogue.sharedDialogues )
		{
			if ( kv.second.active ) { s_seenNow["bubble:" + std::to_string(kv.first)] = kv.second.dialogueStrFull; }
		}
		for ( node_t* node = map.worldUI ? map.worldUI->first : nullptr; node; node = node->next )
		{
			Entity* tip = (Entity*)node->element;   // what a press of Use would act on
			if ( tip && tip->behavior == &actSpriteWorldTooltip && players[clientnum]->worldUI.bTooltipActiveForPlayer(*tip) )
			{
				s_seenNow["aim"] = std::to_string(tip->parent);
				s_seenNow["prompt"] = players[clientnum]->worldUI.interactText;
				if ( const char* label = SAMTravel::exitLabel(uidToEntity(tip->parent)) ) { s_seenNow["label"] = label; }
			}
		}
		if ( FollowerMenu[clientnum].followerMenuIsOpen() ) { s_seenNow["menu"] = "open"; }
		s_seenNow["slot"] = pictureColor(HOTBAR_BOX);
		s_seenNow["map"] = map.name;
		if ( Frame* hud = gui->findFrame("sam_hud") )
		{
			for ( Frame* cell : hud->getFrames() )
			{
				Frame::image_t* img = cell->findImage("i");
				if ( img && !cell->isInvisible() && !cell->isToBeDeleted() ) { s_seenNow["hud:" + img->path] = "shown"; }
			}
		}
		if ( Frame* ui = gui->findFrame("sam_ui") )
		{
			for ( Frame* panel : ui->getFrames() )
			{
				if ( panel->isToBeDeleted() ) { continue; }
				std::map<std::string, std::string> parts[4];
				std::string id;
				char part;
				for ( Frame::image_t* img : panel->getImages() )
				{
					if ( !itemPart(img->name.c_str(), id, part) || img->disabled ) { continue; }
					char col[16];
					Uint8 r, g, b, a;
					getColor(img->color, &r, &g, &b, &a);
					snprintf(col, sizeof col, "%02X%02X%02X%02X", r, g, b, a);
					if ( part == 'i' ) { parts[0][id] = img->path; }
					if ( part == 'o' ) { parts[2][id] = col; }
					if ( part == 'c' ) { parts[3][id] = img->path; }
				}
				for ( Field* f : panel->getFields() )
				{
					if ( itemPart(f->getName(), id, part) && part == 'n' ) { parts[1][id] = f->getText(); }
				}
				for ( const auto& n : parts[1] )   // every item button has a count field
				{
					s_seenNow["item:" + n.first] = parts[0][n.first] + "|" + n.second + "|" + parts[2][n.first] + "|" + parts[3][n.first];
				}
				if ( !parts[1].empty() && !panel->getButtons().empty() ) { clickThrough(panel->getButtons()[0]); }
			}
		}
		for ( const auto& kv : s_seenNow ) { if ( s_seen[kv.first] != kv.second ) { s_seen[kv.first] = kv.second; report(kv.first, kv.second); } }
		for ( auto it = s_seen.begin(); it != s_seen.end(); )
		{
			if ( s_seenNow.count(it->first) || it->first.compare(0, 4, "card") == 0 ) { ++it; continue; }
			report(it->first, "gone");
			it = s_seen.erase(it);
		}
		s_seenNow.clear();
	}

	void stop(int code, const std::string& why)
	{
		s_exitCode = code;
		s_finished = true;
		SAM_INFO(MOD, why);
		SAM_INFO(MOD, "Test run finished with exit code " + std::to_string(code) + ".");
		// The same graceful stop the /exit console command uses, so the game still saves its
		// settings and frees its own memory on the way out. A test that leaks or crashes on
		// shutdown should look different from one that does not.
		mainloop = 0;
	}

	// What the custom races' compendium pages hold, for a mod's log check: where each sits in the two
	// lists, its unlock state, body, text, and every part of its model, named by file (models.txt) so a
	// check can say WHICH part sits in which slot without knowing a single model number.
	void logCompendiumPages()
	{
		using Pages = Compendium_t::CompendiumMonsters_t;
		std::vector<std::string> files;
		if ( const char* dir = PHYSFS_getRealDir("models/models.txt") )
		{
			const std::string path = std::string(dir) + PHYSFS_getDirSeparator() + "models/models.txt";
			if ( File* fp = openDataFile(path.c_str(), "rb") )
			{
				char name[PATH_MAX];
				while ( !fp->eof() )
				{
					fp->gets2(name, PATH_MAX);
					std::string s = name;
					while ( !s.empty() && (s.back() == '\r' || s.back() == '\n') ) { s.pop_back(); }
					const std::size_t slash = s.find_last_of('/');
					files.push_back(slash == std::string::npos ? s : s.substr(slash + 1));
				}
				FileIO::close(fp);
			}
		}
		auto modelName = [&](int sprite) {
			if ( sprite >= 0 && sprite < (int)files.size() ) { return files[sprite]; }
			const std::string id = SAMModels::idForModelIndex(sprite);
			return id.empty() ? std::to_string(sprite) : id;
		};
		auto num = [](real_t v) { char b[16]; snprintf(b, sizeof(b), "%.2f", (double)v); return std::string(b); };

		for ( const char* order : { "default", "alphabetical" } )
		{
			const auto& v = Pages::contents_unfiltered[order];
			int headings = 0, pages = 0;
			std::string where;
			for ( std::size_t i = 0; i < v.size(); ++i )
			{
				if ( v[i].first == "-" && v[i].second.find("CUSTOM RACES") != std::string::npos ) { ++headings; }
				if ( !SAMRaces::isCompendiumPage(v[i].first) ) { continue; }
				++pages;
				where += " '" + v[i].second + "' after '" + (i > 0 ? v[i - 1].second : std::string()) + "';";
			}
			SAM_INFO(MOD, std::string("Compendium ") + order + " list: " + std::to_string(headings) + " custom race heading(s), "
				+ std::to_string(pages) + " race page(s):" + where + " " + std::to_string((int)v.size()) + " entries in all.");
		}
		for ( const auto& entry : Pages::contents_unfiltered["default"] )
		{
			if ( !SAMRaces::isCompendiumPage(entry.first) ) { continue; }
			const auto page = CompendiumEntries.monsters.find(entry.first);
			if ( page == CompendiumEntries.monsters.end() ) { SAM_INFO(MOD, "Compendium page " + entry.first + ": MISSING"); continue; }
			const auto& p = page->second;
			std::string blurb, lines, resist;
			for ( const auto& s : p.blurb ) { blurb += (blurb.empty() ? "" : " / ") + s; }
			for ( const auto& s : p.abilities ) { lines += (lines.empty() ? "" : " | ") + s; }
			for ( int r : p.resistances ) { resist += std::to_string(r) + " "; }
			const auto unlock = Pages::unlocks.find(entry.first);
			SAM_INFO(MOD, "Compendium page " + entry.first + ": unlock "
				+ ( unlock == Pages::unlocks.end() ? std::string("none") : std::to_string((int)unlock->second) )
				+ ", body " + monstertypename[p.monsterType] + ", resist " + resist + "|| blurb: " + blurb
				+ " || lines: " + lines);
			const auto model = CompendiumEntries.compendiumObjectLimbs.find(entry.first);
			if ( model == CompendiumEntries.compendiumObjectLimbs.end() || model->second.entities.empty() )
			{
				SAM_INFO(MOD, "Compendium model " + entry.first + ": none");
				continue;
			}
			const Entity& body = model->second.entities[0];
			std::string parts;
			int i = 0;
			for ( const Entity& e : model->second.entities )
			{
				parts += " " + std::to_string(i++) + ":" + modelName(e.sprite) + "@(" + num(e.x - body.x) + "," + num(e.y - body.y)
					+ "," + num(e.z) + ")f(" + num(e.focalx) + "," + num(e.focaly) + "," + num(e.focalz) + ")s" + num(e.scalex)
					+ "r(" + num(e.yaw - body.yaw) + "," + num(e.pitch) + "," + num(e.roll) + ")";
			}
			SAM_INFO(MOD, "Compendium model " + entry.first + ":" + parts);
		}
	}

	// What the game's taunts call player 1: getMonsterLocalizedName given the player's stats, the call the
	// taunt sites make. In the race's own body as it is now, then with its abilities off, polymorphed,
	// shapeshifted, as another body and as a vanilla race, each put back before the next.
	void logTauntNames()
	{
		Stat& s = *stats[0];
		const Monster host = (Monster)SAMRaces::hostMonsterForRace(s.playerRace);
		const Monster other = host == GOBLIN ? HUMAN : GOBLIN;
		auto said = [&](Monster m) { return "'" + getMonsterLocalizedName(m, &s) + "'"; };
		std::string line = "own body " + said(host);
		const Uint32 appearance = s.stat_appearance;
		s.stat_appearance = 1;
		line += ", abilities off " + said(host);
		s.stat_appearance = appearance;
		for ( const int eff : { EFF_POLYMORPH, EFF_SHAPESHIFT } )
		{
			const Uint8 was = s.getEffectActive(eff);
			s.setEffectValueUnsafe(eff, 1);
			line += (eff == EFF_POLYMORPH ? ", polymorphed " : ", shapeshifted ") + said(host);
			s.setEffectValueUnsafe(eff, was);
		}
		line += std::string(", as a ") + monstertypename[other] + " " + said(other);
		const Sint32 race = s.playerRace;
		s.playerRace = RACE_HUMAN;
		line += ", as the vanilla human race " + said(host);
		s.playerRace = race;
		SAM_INFO(MOD, "Taunt name for player 1: " + line + ".");
	}

	// (from 3.14.0) The player's half of a give to an ally from another machine
	// (SAMAllyItems::onGiveRequest), run on player 0 as if the host had asked, in singleplayer,
	// where the answer goes nowhere. The item must be off the player AT ONCE, before the answer
	// is read: it used to go a tick later, through the destroy queue, and in that tick it could
	// still be dropped or put on and end up in two places. A whole stack, then part of one.
	void probeAllyGive()
	{
		Item* gem = newItem(GEM_RUBY, EXCELLENT, 0, 1, 0, true, &stats[0]->inventory);
		Item* apples = newItem(FOOD_APPLE, EXCELLENT, 0, 5, 0, true, &stats[0]->inventory);
		if ( !gem || !apples ) { SAM_WARN(MOD, "Ally give probe: could not make the items."); return; }
		const Uint32 gemUid = gem->uid, appleUid = apples->uid;
		auto ask = [](Uint32 ticket, Uint32 uid, int count) {
			SAMNet::Writer w;
			w.u32(ticket);
			w.u32(uid);
			w.u16((std::uint16_t)count);
			SAMAllyItems::onGiveRequest(w.buf);
		};
		ask(9001, gemUid, 1);
		const bool gemGone = uidToItem(gemUid) == nullptr;
		ask(9002, appleUid, 2);
		Item* left = uidToItem(appleUid);
		const int applesLeft = left ? (int)left->count : -1;
		if ( left ) { SAMItems::destroyNow(left, 0); }
		SAM_INFO(MOD, std::string("Ally give probe: whole stack ") + (gemGone ? "gone at once" : "still there")
			+ ", part of a stack " + std::to_string(applesLeft) + " of 5 left at once.");
	}

	// -samtestprobe=uitheme: what the interface draws after sam_set_ui_color and sam_set_ui_image.
	void probeUiTheme()
	{
		SAM_INFO(MOD, "Interface probe: slot box " + pictureColor(HOTBAR_BOX)
			+ ", selected slot " + pictureColor("*#images/ui/HUD/hotbar/HUD_Quickbar_Slot_HighlightBox_02.png")
			+ ", another picture " + pictureColor("*images/ui/HUD/HUD_Hunger_00.png") + ".");
	}

	// (3.16.0) -samtestprobe=colors: what a creature's colour reaches (sam_set_entity_color). Player 1
	// is coloured: the limbs must take it; a bolt, a dropped item, blood and a summoned creature, which
	// also name the player as parent, must not. A prop's part (a chest's lid) must. Then the embers of a
	// burning player, which may name what burns only while it has a colour.
	void probeColors()
	{
		Entity* me = players[0]->entity;
		const Uint32 uid = me->getUID();
		std::string why;
		auto model = [](const Entity* e) {
			float was[16] = { 1, 0, 0, 0,  0, 1, 0, 0,  0, 0, 1, 0,  0, 0, 0, 1 }, m[16];
			std::memcpy(m, was, sizeof(m));
			if ( e ) { SAMColors::remapModel(e, m); }
			return std::string(!e ? "missing" : std::memcmp(m, was, sizeof(m)) ? "yes" : "no");
		};
		auto sprite = [](const Entity* e) {
			float f[4], a[4];
			return std::string(!e ? "missing" : SAMColors::spriteLook(e, f, a) ? "yes" : "no");
		};
		auto newest = [](void (*behavior)(Entity*)) -> Entity* {
			Entity* e = map.entities->last ? (Entity*)map.entities->last->element : nullptr;
			return e && e->behavior == behavior ? e : nullptr;
		};
		// One tick of the burning effect, by hand: it leaves one ember.
		auto ember = [&]() -> Entity* {
			Entity* fire = spawnFlameSprites(me, 233);
			if ( !fire ) { return nullptr; }
			fire->ticks = 2;
			actParticleAestheticOrbit(fire);
			return newest(&actMagicParticle);
		};

		Entity* plain = ember();
		const std::string plainParent = plain ? (plain->parent == 0 ? "nothing" : "what burns") : "missing";

		SAMColors::set(uid, 0x3366FFFFu, SamValue(), why);
		Item* gem = newItem(GEM_RUBY, EXCELLENT, 0, 1, 0, true, &stats[0]->inventory);
		dropItem(gem, 0, false);
		Entity* dropped = newest(&actItem);
		Entity* bolt = castSpell(uid, getSpellFromID(SPELL_FORCEBOLT), true, false);
		Entity* blood = spawnGib(me);
		Entity* pet = summonMonster(GOBLIN, (long)me->x, (long)me->y, true);
		if ( pet ) { pet->parent = uid; }
		// The last body part: a player's first ones are the first-person hands.
		std::string line = "limb " + model(me->bodyparts.back()) + ", bolt " + model(bolt) + ", dropped item " + model(dropped)
			+ ", blood " + model(blood) + ", summoned creature " + model(pet);
		line += "; sprites: flame " + sprite(spawnFlame(me, SPRITE_FLAME)) + ", ember " + sprite(ember()) + ", bolt " + sprite(bolt);
		SAMColors::clear(uid, why);

		Entity* box = newEntity(188, 1, map.entities, nullptr);
		Entity* lid = newEntity(216, 1, map.entities, nullptr);
		lid->parent = box->getUID();
		SAMColors::set(box->getUID(), 0x3366FFFFu, SamValue(), why);
		line += "; a prop's part " + model(lid);
		SAMColors::clear(box->getUID(), why);

		for ( Entity* e : { dropped, bolt, blood, pet, lid, box } ) { if ( e ) { list_RemoveNode(e->mynode); } }
		SAM_INFO(MOD, "Colour probe: " + line + "; an ember with no colour set names " + plainParent + ".");
	}

	// (3.17.0) -samtestprobe=kit: what KitTest's script cannot see, on this machine's own player, once
	// the script has had three seconds to set things up. Every item is found by what a mod made it do.
	void probeKit()
	{
		const int me = clientnum;
		Stat* const s = stats[me];
		auto yes = [](bool b) { return std::string(b ? "yes" : "no"); };
		auto find = [&](std::uint32_t trait, bool worn) -> Item* {
			for ( node_t* n = s->inventory.first; n; n = n->next )
			{
				Item* it = (Item*)n->element;
				// by pointer: itemIsEquipped goes by looks, and two fangs look alike
				if ( it && samItemHasTrait(it->type, trait) && worn == (it == s->weapon || it == s->shield || it == s->helmet || it == s->breastplate) ) { return it; }
			}
			return nullptr;
		};
		std::string line = "off hand ";
		if ( Item* second = find(SAMItemTrait::DUAL_WIELD, false) )
		{
			playerTryEquipItemAndUpdateServer(me, second, false, true);
			line += yes(s->shield == second && s->weapon && s->weapon != second && s->weapon->type == second->type);
			playerTryEquipItemAndUpdateServer(me, second, false, true);
			line += " then " + yes(s->shield == second);
		}
		else { line += "missing"; }
		if ( Item* coat = find(SAMItemTrait::CANNOT_UNEQUIP, true) )
		{
			const Uint32 uid = coat->uid;
			useItem(coat, me);
			dropItem(coat, me);
			Item* still = uidToItem(uid);
			line += ", coat stays " + yes(still && itemIsEquipped(still, me));
		}
		if ( Item* hood = find(SAMItemTrait::HIDES_IDENTITY, false) )
		{
			auto unknown = [&]() {
				const auto* h = ShopkeeperPlayerHostility.getPlayerHostility(me);
				return yes(h && h->wantedLevel == ShopkeeperPlayerHostility_t::FAILURE_TO_IDENTIFY);
			};
			line += ", stranger " + unknown();
			useItem(hood, me);
			line += " then " + unknown();
			useItem(hood, me);
			line += " then " + unknown();
		}
		for ( node_t* n = s->inventory.first; n; n = n->next )
		{
			Item* it = (Item*)n->element;
			if ( !it || !SAMMpInput::itemActionLabel(me, it->type) ) { continue; }
			const auto menu = getContextMenuOptionsForItem(me, it);
			const bool in = std::find(menu.begin(), menu.end(), PROMPT_SAM_ACTION) != menu.end();
			line += ", menu " + ( in ? std::string(getContextMenuLangEntry(me, PROMPT_SAM_ACTION, *it)) : std::string("no") )
				+ " of " + std::to_string(menu.size());
			SAMMpInput::activateItemAction(me, it);
			break;
		}
		int limbs = 0, scaled = 0;
		double x = 0, y = 0, z = 0, by = 1;
		if ( Entity* body = players[me]->entity )
		{
			for ( Entity* limb : body->bodyparts )
			{
				if ( limb->flags[OVERDRAW] || !limb->parent ) { continue; }   // the first-person hands
				++limbs;
				x = limb->x; y = limb->y; z = limb->z; by = 1;
				if ( SAMTuning::scaleModel(limb, x, y, z, by) && by == SAMTuning::bodyScale(body->getUID()) ) { ++scaled; }
			}
			x = body->x; y = body->y; z = 7.5; by = 1;
			SAMTuning::scaleModel(body, x, y, z, by);
			char size[96];
			snprintf(size, sizeof(size), ", drawn x%.2f with %s limbs, feet at %.2f", by, limbs > 0 && scaled == limbs ? "all" : scaled ? "some" : "no", z);
			line += size;
		}
		const int felt = players[me]->movement.getCharacterEquippedWeight();
		int real = 0;
		for ( node_t* n = s->inventory.first; n; n = n->next )
		{
			Item* it = (Item*)n->element;
			if ( it && itemIsEquipped(it, me) ) { real += it->getWeight(); }
		}
		line += ", worn weight " + std::to_string(felt) + " of " + std::to_string(real);
		char draw[32];
		snprintf(draw, sizeof(draw), ", draw time x%.2f", rangedAttackGetSpeedModifier(s));
		line += draw;
		line += ", pushes boulders " + yes(SAMRaces::canPushBoulders(s->playerRace, s->stat_appearance));
		int parts = 0;   // of creatures with a body or "limb_models" of their own, as this machine draws them
		for ( node_t* n = map.creatures->first; n; n = n->next )
		{
			Entity* c = (Entity*)n->element;
			if ( c->behavior != &actMonster ) { continue; }
			if ( SAMBodies::modelForEntity(c) > 0 ) { ++parts; }
			for ( Entity* limb : c->bodyparts ) { if ( SAMBodies::modelForEntity(limb) > 0 ) { ++parts; } }
		}
		line += ", " + std::to_string(parts) + " creature parts of a mod's own";
		SAM_INFO(MOD, "Kit probe: " + line + ".");
	}

	// (from 3.14.1) -samtestprobe=select:<spell>: teach player 1 a spell and put it in their hands, as
	// picking it would, so a test can press Cast Spell and cast it the real way (no script call selects
	// a spell, and in singleplayer the mana is taken by the casting animation, not by castSpell).
	void probeSelectSpell(const std::string& name)
	{
		const int id = SAMSpells::resolveSpellRef(name);
		spell_t* sp = id >= 0 ? getSpellFromID(id) : nullptr;
		if ( !sp ) { SAM_WARN(MOD, "Select probe: no spell called '" + name + "'."); return; }
		SAMSpells::grantSpell(0, id);
		players[0]->magic.equipSpell(sp);
		SAM_INFO(MOD, "Select probe: player 1 holds " + name + ".");
	}

	// (from 3.13.0) The noise player 1 makes on a Use that hits nothing: SAMRaces::emoteSound, what
	// collision.cpp asks. In the race's own body as it is, then with its abilities off, polymorphed,
	// shapeshifted and in another body, each put back before the next. "none" = the body's own noise,
	// "silent" = no noise at all (the race lists sounds, but the one picked cannot play).
	void logEmoteSounds()
	{
		Stat& s = *stats[0];
		const Monster type = s.type;
		const Monster host = (Monster)SAMRaces::hostMonsterForRace(s.playerRace);
		auto said = [&]() {
			const int slot = SAMRaces::emoteSound(s);
			if ( slot < 0 ) { return std::string("none"); }
			if ( slot == 0 ) { return std::string("silent"); }
			return "'" + SAMSounds::idForEngineIndex(slot) + "'";
		};
		s.type = host;
		std::string line = "own form " + said();
		const Uint32 appearance = s.stat_appearance;
		s.stat_appearance = 1;
		line += ", abilities off " + said();
		s.stat_appearance = appearance;
		for ( const int eff : { EFF_POLYMORPH, EFF_SHAPESHIFT } )
		{
			const Uint8 was = s.getEffectActive(eff);
			s.setEffectValueUnsafe(eff, 1);
			line += (eff == EFF_POLYMORPH ? ", polymorphed " : ", shapeshifted ") + said();
			s.setEffectValueUnsafe(eff, was);
		}
		s.type = host == GOBLIN ? HUMAN : GOBLIN;
		line += ", in another body " + said();
		s.type = type;
		SAM_INFO(MOD, "Emote sound for player 1: " + line + ".");
	}
}

bool parseArg(const char* arg)
{
	if ( !arg ) { return false; }
	if ( const char* v = valueOf(arg, "-samtest=") )
	{
		splitMods(v);
		s_active = true;
		// Everything else has a default, so one flag is enough to run a test.
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtesthost=") )
	{
		s_lobbyRole = Lobby::Host;
		s_hostPort = std::atoi(v);
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestjoin=") )
	{
		s_lobbyRole = Lobby::Join;
		s_joinAddress = v;
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestclass=") )
	{
		if ( *v ) { s_class = v; }
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestrace=") )
	{
		s_race = v;
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestseed=") )
	{
		s_seed = (unsigned int)std::strtoul(v, nullptr, 10);
		s_seedGiven = true;
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtesttimeout=") )
	{
		s_timeout = std::atoi(v);
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestfloor=") )
	{
		s_floor = std::atoi(v);
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestprobe=") )
	{
		s_probe = v;
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestescape=") )
	{
		const std::string list = v;
		std::size_t start = 0;
		while ( start <= list.size() )
		{
			std::size_t end = list.find(',', start);
			if ( end == std::string::npos ) { end = list.size(); }
			const long long n = std::atoll(list.substr(start, end - start).c_str());
			if ( n > 0 ) { s_escapeTicks.push_back(n); }
			else { SAM_WARN(MOD, "-samtestescape: '" + list.substr(start, end - start) + "' is not a tick number; ignored."); }
			start = end + 1;
		}
		return true;
	}
	if ( !strcmp(arg, "-samtestcontinue") ) { return s_continue = true; }
	if ( const char* v = valueOf(arg, "-samtestreload=") )
	{
		s_reloadTick = std::atoll(v);
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestorders=") )
	{
		const std::string list = v;
		std::size_t start = 0;
		while ( start <= list.size() )
		{
			std::size_t end = list.find(',', start);
			if ( end == std::string::npos ) { end = list.size(); }
			const std::string one = list.substr(start, end - start);
			const std::size_t colon = one.find(':');
			const long long n = std::atoll(one.c_str());
			const std::string order = colon == std::string::npos ? "" : one.substr(colon + 1);
			if ( n > 0 && (order == "wait" || order == "move" || order == "attack" || order == "follow") ) { s_orders.push_back({ n, order }); }
			else { SAM_WARN(MOD, "-samtestorders: '" + one + "' is not <tick>:wait, move, attack or follow; ignored."); }
			start = end + 1;
		}
		return true;
	}
	if ( const char* v = valueOf(arg, "-samtestmodifiers=") )
	{
		s_modifiersGiven = true;
		std::string list = v;
		std::size_t start = 0;
		while ( start <= list.size() )
		{
			std::size_t end = list.find(',', start);
			if ( end == std::string::npos ) { end = list.size(); }
			const std::string name = list.substr(start, end - start);
			unsigned m = 0;
			if ( name == "shift" ) { m = HELD_SHIFT; }
			else if ( name == "ctrl" ) { m = HELD_CTRL; }
			else if ( name == "alt" ) { m = HELD_ALT; }
			else if ( name != "none" ) { SAM_WARN(MOD, "-samtestmodifiers: '" + name + "' is not shift, ctrl, alt or none; read as none."); }
			s_modifiers.push_back(m);
			start = end + 1;
		}
		return true;
	}
	return false;
}

void applyToStartup()
{
	if ( !s_active || s_lobbyRole != Lobby::None ) { return; }   // a two-machine test goes through the menu
	// -quickstart is the engine's own "start a game, skip every menu" path, and it is gated
	// on this one string being non-empty. Setting it here is what makes -samtest enough on
	// its own: the run needs no other flag and no menu.
	// A mod's class does not exist yet: loadMods puts it on.
	const bool custom = s_class.find(':') != std::string::npos;
	strncpy(classtoquickstart, custom ? "barbarian" : s_class.c_str(), sizeof(classtoquickstart) - 1);
	classtoquickstart[sizeof(classtoquickstart) - 1] = 0;
}

bool active() { return s_active; }
Lobby lobbyRole() { return s_active ? s_lobbyRole : Lobby::None; }
const std::string& joinAddress() { return s_joinAddress; }
bool seesScreen() { return s_active && s_probe == "screen"; }
void see(const std::string& what, const std::string& state) { s_seenNow[what] = state; }
unsigned int seed() { return s_seedGiven ? s_seed : 0u; }
const std::string& className() { return s_class; }

bool loadMods()
{
	if ( !s_active ) { return false; }

	SAM_INFO(MOD, "Unattended test run: " + std::to_string((int)s_mods.size()) + " mod(s), class "
		+ s_class + ", seed " + std::to_string(s_seed) + ", timeout "
		+ ( s_timeout > 0 ? std::to_string(s_timeout) + "s" : std::string("none") ) + ".");

	for ( const std::string& folder : s_mods )
	{
		// The same two steps the Mods menu takes for a local mod: mount the folder into the
		// virtual filesystem, then record it so Mods::loadMods finds it. Mounting is the
		// menu's job, not loadMods's, which is why doing only the second half loads nothing.
		std::string full = std::string(datadir) + "/mods/" + folder;
		if ( !PHYSFS_mount(full.c_str(), nullptr, 0) )
		{
			// Try the output directory too: a mod a player installed sits beside their saves
			// rather than beside the game, depending on how the game was installed.
			const std::string alt = std::string(outputdir) + "/mods/" + folder;
			if ( !PHYSFS_mount(alt.c_str(), nullptr, 0) )
			{
				stop(3, "Could not mount mods/" + folder + ". Checked " + full + " and " + alt + ".");
				return false;
			}
			full = alt;
		}
		Mods::mountedFilepaths.push_back(std::make_pair(full, folder));
		SAM_INFO(MOD, "Mounted mods/" + folder + " for this test run.");
	}

	if ( Mods::mountedFilepaths.empty() )
	{
		stop(3, "-samtest named no mods, so there is nothing to test.");
		return false;
	}

	Mods::numCurrentModsLoaded = (int)Mods::mountedFilepaths.size();
	Mods::loadMods();
	// Mods::loadMods() is void and a script that will not parse is only logged, so without this
	// a mod with a syntax error mounts, registers nothing, and is called HUNG by the watchdog
	// three minutes later with advice about --floor 1, which is the wrong fix. "Could not be
	// loaded" is the honest name for it, and 3 is that name's exit code.
	const int failed = samScriptLoadFailures();
	if ( failed > 0 )
	{
		stop(3, std::to_string(failed) + " script(s) failed to load (a parse error, or an error while"
			" running the top level); the LUA/JS lines above say which.");
		return false;
	}

	if ( s_class.find(':') != std::string::npos )
	{
		const int id = SAMClasses::classIdForIdString(s_class);
		if ( id < 0 )
		{
			stop(3, "-samtestclass=" + s_class + ": no mod in this run registered that class. It is the"
				" class's \"id\" from its JSON, \"namespace:class\".");
			return false;
		}
		client_classes[0] = id;
		SAMClasses::applyLoadout(0);
		SAM_INFO(MOD, "Playing as class " + s_class + " (id " + std::to_string(id) + "), with a barbarian's stats and gear beside its own gear.");
	}

	// -samtestrace. The quickstart built the character (clearStats + initClass) before any mod was
	// loaded, so no custom race existed yet. It is put on now, the two ways a character made at
	// the menu gets one: its stat deltas (the tail of initClassStats) and its innate spells (the
	// isLocalPlayer branch of initClass). Building the character again instead would hand out the
	// class's starting gear twice, because clearStats leaves the inventory alone.
	const int classRace = s_race.empty() ? SAMClasses::defaultRaceFor(client_classes[0]) : -1;   // as at character select
	if ( classRace >= SAM_RACE_ID_BASE ) { s_race = SAMRaces::get(classRace)->id; }
	else if ( classRace >= 0 && stats[0] )
	{
		stats[0]->playerRace = classRace;
		stats[0]->stat_appearance = 0;
		SAM_INFO(MOD, "Playing as race " + std::to_string(classRace) + ", the class's default_race.");
	}
	if ( !s_race.empty() )
	{
		const int id = SAMRaces::raceIdForIdString(s_race);
		if ( id < 0 || !stats[0] )
		{
			stop(3, "-samtestrace=" + s_race + ": no mod in this run registered that race. It is the"
				" race's \"id\" from its JSON, \"namespace:race\".");
			return false;
		}
		stats[0]->playerRace = id;
		stats[0]->stat_appearance = 0;   // 0 keeps the race's abilities on, as the menu's default does
		SAMRaces::applyStats(id, stats[0]);
		stats[0]->HP = std::max(1, stats[0]->HP);
		stats[0]->MAXHP = std::max(1, stats[0]->MAXHP);
		stats[0]->MP = std::max(1, stats[0]->MP);
		stats[0]->MAXMP = std::max(1, stats[0]->MAXMP);
		stats[0]->OLDHP = stats[0]->HP;
		SAMRaces::applySpells(0);
		SAM_INFO(MOD, "Playing as race " + s_race + " (id " + std::to_string(id) + ").");
		logTauntNames();
		logEmoteSounds();
	}

	// A custom race's compendium page is built when the compendium opens, which a run with nobody at
	// the keyboard never does. Build the pages here instead: once as a player with the arachnophobia
	// filter on (its own log lines name the pose each page used), then twice without it (the second
	// call must replace the first, not add to it), and write down what they hold for a mod's log
	// check. The Denizens completion figure is taken on both sides: the pages must not move it.
	if ( SAMRaces::any() )
	{
		Compendium_t::updateLorePointCounts();
		const int before = Compendium_t::CompendiumMonsters_t::completionPercent;
		SAM_INFO(MOD, "Compendium pages, built as with the arachnophobia filter on:");
		SAMRaces::addCompendiumPages(true);
		SAM_INFO(MOD, "Compendium pages, built twice with the filter off:");
		SAMRaces::addCompendiumPages(false);
		SAMRaces::addCompendiumPages(false);
		Compendium_t::updateLorePointCounts();
		SAM_INFO(MOD, "Compendium pages built for this run: Denizens " + std::to_string(before) + "% complete before them, "
			+ std::to_string(Compendium_t::CompendiumMonsters_t::completionPercent) + "% after.");
		logCompendiumPages();
	}

	if ( s_continue )
	{
		const SaveGameInfo save = getSaveGameInfo(true);
		if ( save.game_version < 0 ) { stop(3, "-samtestcontinue: there is no save to continue."); return false; }
		std::string off;
		for ( const std::string& ns : SAMSaves::missingMods(save) ) { off += " " + ns; }
		SAM_INFO(MOD, "Test run: continuing from the last save. Mods it misses:" + (off.empty() ? std::string(" none") : off) + ".");
		loadingsavegame = save.gamekey;   // doNewGame reads the file, as Continue does
	}
	return true;
}

void tick()
{
	if ( !s_active || s_finished ) { return; }
	if ( !s_started )
	{
		s_started = true;
		s_startMs = SDL_GetTicks();
		if ( s_lobbyRole != Lobby::None ) { skipintro = true; }   // no story screen between the test and the menu
		if ( s_hostPort ) { ::portnumber = (Uint16)s_hostPort; }   // here: the saved settings are read after the command line
		return;
	}
	driveToFloor();
	if ( s_reloadTick > 0 && s_gameTicks >= s_reloadTick && !intro && !loading && !loadnextlevel )
	{
		s_reloadTick = 0;
		SAM_INFO(MOD, "Test run: continuing from the save.");
		loadingsavegame = uniqueGameKey;
		doNewGame(false);   // with loadingsavegame set this reads the file, as Continue does
	}
	if ( seesScreen() ) { watchScreen(); s_probed = true; }
	if ( s_probe == "kit" && !s_probed && !intro && !loading && players[clientnum] && players[clientnum]->entity )
	{
		static Uint32 begun = 0;   // here and not in onGameTick, which a joiner's game never calls
		if ( !begun ) { begun = ticks; }
		if ( ticks - begun >= 150 ) { s_probed = true; probeKit(); }
	}
	if ( !s_probed && !s_probe.empty() && s_probe != "kit" && !intro && !loading && players[0] && players[0]->entity && stats[0]
		&& (s_probe != "colors" || !players[0]->entity->bodyparts.empty()) )   // the limbs come on its first tick
	{
		s_probed = true;
		if ( s_probe == "allygive" ) { probeAllyGive(); }
		else if ( s_probe == "colors" ) { probeColors(); }
		else if ( s_probe == "uitheme" ) { probeUiTheme(); }
		else if ( s_probe.rfind("select:", 0) == 0 ) { probeSelectSpell(s_probe.substr(7)); }
		else { SAM_WARN(MOD, "No test probe is called '" + s_probe + "'."); }
	}
	if ( s_timeout <= 0 ) { return; }
	// The watchdog is a wall-clock promise ("nobody at the keyboard: stop it in N real
	// seconds"), so it is measured in real milliseconds, not in `ticks`. A test that runs
	// the game at 0.1x with sam_set_game_speed would otherwise turn 180 seconds into thirty
	// real minutes, and at 8x a hung test would be called after 22. The floor cadence above
	// stays in ticks: it is about the game, not the clock.
	if ( (Uint32)(SDL_GetTicks() - s_startMs) < (Uint32)s_timeout * 1000u ) { return; }
	// A mod that never calls sam_test_done gets stopped here. This is not a fallback for
	// convenience: a test that hangs has failed, and saying so is the difference between a
	// suite that means something and one that quietly reports nothing at all.
	stop(2, "No mod called sam_test_done within " + std::to_string(s_timeout)
		+ " seconds, so the run was stopped. Whatever the mod wrote to the log up to this"
		" point is still there.");
}

bool done(int passed, int failed)
{
	// Outside a test run this does nothing at all, which is what lets a published mod keep
	// the call in without quitting somebody's game.
	if ( !s_active ) { return false; }
	if ( s_finished ) { return true; }
	if ( passed < 0 ) { passed = 0; }
	if ( failed < 0 ) { failed = 0; }
	stop(failed > 0 ? 1 : 0, "The mod reported " + std::to_string(passed) + " passed and "
		+ std::to_string(failed) + " failed.");
	return true;
}

int overrideExitCode(int engineCode)
{
	if ( !s_active ) { return engineCode; }
	// The engine's own non-zero return means it failed to start or crashed on the way out,
	// and that is a worse answer than anything the test found: report it instead.
	if ( engineCode != 0 ) { return engineCode; }
	return s_exitCode;
}

// An order to every party member, through the call the follower menu ends in. "move" is to a tile
// beside it, "attack" the nearest creature that is not in the party.
static void giveOrder(const std::string& order)
{
	SAM_INFO(MOD, "Test run: order '" + order + "' on tick " + std::to_string(s_gameTicks) + ".");
	for ( node_t* node = map.creatures ? map.creatures->first : nullptr; node; node = node->next )
	{
		Entity* ally = (Entity*)node->element;
		if ( !SAMParty::isMember(ally) ) { continue; }
		if ( order == "wait" ) { ally->monsterAllySendCommand(ALLY_CMD_DEFEND, 0, 0); }
		if ( order == "follow" ) { ally->monsterAllySendCommand(ALLY_CMD_FOLLOW, 0, 0); }
		if ( order == "move" )
		{
			const int tx = (int)(ally->x / 16), ty = (int)(ally->y / 16);
			for ( const auto& d : { std::pair<int, int>{ 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } )
			{
				ally->monsterAllySendCommand(ALLY_CMD_MOVETO_CONFIRM, tx + d.first, ty + d.second);
				if ( ally->monsterAllyState == ALLY_STATE_MOVETO ) { break; }
			}
		}
		if ( order == "attack" )
		{
			Entity* nearest = nullptr;
			for ( node_t* n2 = map.creatures->first; n2; n2 = n2->next )
			{
				Entity* e = (Entity*)n2->element;
				if ( !e || e->behavior != &actMonster || SAMParty::isMember(e) ) { continue; }
				if ( !nearest || entityDist(ally, e) < entityDist(ally, nearest) ) { nearest = e; }
			}
			if ( nearest ) { ally->monsterAllySendCommand(ALLY_CMD_ATTACK_CONFIRM, 0, 0, nearest->getUID()); }
		}
	}
}

void onGameTick()
{
	if ( !s_active ) { return; }
	++s_gameTicks;
	for ( const auto& o : s_orders )
	{
		if ( o.first == s_gameTicks ) { giveOrder(o.second); }
	}
	if ( std::find(s_escapeTicks.begin(), s_escapeTicks.end(), s_gameTicks) == s_escapeTicks.end() ) { return; }
	SAM_INFO(MOD, "Test run: Escape pressed on tick " + std::to_string(s_gameTicks) + ".");
	keystatus[SDLK_ESCAPE] = true;   // read, and cleared, by the engine's own Escape check
}

unsigned heldModifiers()
{
	if ( s_active && s_modifiersGiven )
	{
		const unsigned m = ( s_modifierNext < s_modifiers.size() ) ? s_modifiers[s_modifierNext] : 0u;
		SAM_INFO(MOD, "Test run: modifier entry " + std::to_string(s_modifierNext + 1) + " -> " + std::to_string(m) + ".");
		++s_modifierNext;
		return m;
	}
	auto down = [](SDL_Keycode k) { const auto it = keystatus.find(k); return it != keystatus.end() && it->second; };
	unsigned m = 0;
	if ( down(SDLK_LSHIFT) || down(SDLK_RSHIFT) ) { m |= HELD_SHIFT; }
	if ( down(SDLK_LCTRL) || down(SDLK_RCTRL) ) { m |= HELD_CTRL; }
	if ( down(SDLK_LALT) || down(SDLK_RALT) ) { m |= HELD_ALT; }
	return m;
}
}
