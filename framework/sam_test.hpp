/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_test.hpp
	Desc: run a mod's own tests with nobody at the keyboard.

	WHY THIS EXISTS

	A test mod writes what it found to sam_log.txt, which is the right place for it, but
	getting there meant a person launching Barony, opening the Mods menu, loading the mod,
	starting a game, waiting, and quitting. That is fine once. It is not fine as the thing
	standing between a change and knowing whether the change broke anything, so in practice
	the tests were run rarely and late.

	With -samtest the game does all of it by itself:

	    barony.exe -samtest=RulesTest -windowed -size=640x480

	mounts mods/RulesTest, loads it, starts a singleplayer game on a fixed seed, lets the
	mod run, and exits. The exit CODE is the answer: 0 every check passed, 1 something
	failed, 2 the mod never finished and the watchdog stopped it, 3 the mods could not be
	loaded at all. A script can run that and read the number.

	HOW A MOD ENDS THE RUN

	    sam_test_done(passed, failed)

	The mod calls it when its last check is in. Anything else -- a script error, an infinite
	loop, a mod that simply never gets there -- is caught by the watchdog, which is the
	honest default: a test that hangs has failed, it has not passed.

	THE IRON RULE. Without -samtest on the command line every function here returns false or
	zero and nothing in the engine behaves differently. active() is one bool.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>
#include <vector>

namespace SAMTest
{
	// ---- the command line -------------------------------------------------------------
	//
	// Parsed in game.cpp's argument loop, before anything else has started.
	//   -samtest=<mod>[,<mod>...]   the mod FOLDER names under mods/, in load order
	//   -samtestclass=<class>       the class to start as (default "barbarian")
	//   -samtestseed=<n>            the dungeon seed (default fixed, so runs repeat)
	//   -samtesttimeout=<seconds>   the watchdog (default 180, 0 disables it)
	//   -samtestfloor=<n>           descend to this floor before leaving the mod to it
	//                               (default 0, stay where the game starts)
	//   -samtestmodifiers=<list>    stand-in for held modifier keys (3.16.0): shift, ctrl, alt or
	//                               none per entry, e.g. shift,none,shift; see heldModifiers
	//   -samtestescape=<list>       the game ticks on which Escape is pressed (3.16.0), e.g.
	//                               300,400,500,600; see onGameTick
	//   -samtestreload=<tick>       on this game tick, leave the game and continue it from its save, as
	//                               the menu's Continue does (the save is the one made on arriving)
	//   -samtestfast=<n>            play up to n times faster than real time: every frame
	//                               is exactly 1/60 s of game time, however long it really took, so a
	//                               busy PC slows the run down but never changes it. No holiday theme,
	//                               no bards' music, and the window is never shown. 0: all that, at the
	//                               game's own speed, for a test that measures real time.
	//   -samtestrecord=<name>       film the run, for a mod's trailer: every finished frame goes, as raw
	//                               BGRA, bottom row first, 60 to a second, to the pipe \\.\pipe\<name> (a program such
	//                               as tools/record_mod.mjs has to be listening), and the sound to <name>.wav instead of the
	//                               speakers, one 50th of a second per tick. Use it with -samtestfast, or time will jump
	//   -samtestorders=<list>       orders to every party member (3.16.0), <tick>:wait, move,
	//                               attack or follow, e.g. 100:wait,300:follow; see onGameTick
	//   -samtesthost=<port>         play the test as a real two-machine game (3.16.0): host a LAN
	//                               lobby on this port, wait for one joiner, start when both are ready
	//   -samtestjoin=<addr:port>    the other copy: join that lobby and stand ready. Each copy needs
	//                               its own game folder (they write the same logs and saves). The
	//                               joiner's mod ends its own run, from on_packet
	bool parseArg(const char* arg);

	// -samtesthost / -samtestjoin: which half of a two-machine test this copy is, and where. The menu
	// walk itself is MainMenu::samTestLobby.
	enum class Lobby { None, Host, Join };
	Lobby lobbyRole();
	const std::string& joinAddress();
	// -samtestprobe=screen on the joiner: what its own screen shows of the mods' work (nametags, speech
	// bubbles, follower pictures, item buttons, lobby cards, the companion menu). Each change goes to the
	// host's scripts as on_packet { tag = "screen", payload = "<number>:<what>=<state>" }, "gone" when it is no
	// longer there. The first item button of a modal panel is right-clicked, clicked, then Escape is
	// pressed, all as SDL events through the engine's own input. see() is for what only the menu knows.
	bool seesScreen();
	void see(const std::string& what, const std::string& state);

	// -samtestprobe=hands: the mod says with sam_log what a player's mouse should do, one line a step, and
	// it is done with SDL events through the engine's own input:
	//   HANDS over button <panel>/<id> | over item <uid> | over menu <words> | over nothing
	//   HANDS left | right | hold | release | right hold | right release | escape
	//   HANDS key G | key hold G | key let go G      any key by its SDL name
	//   HANDS aim 12.5 8     the pointer of sam_set_controls goes to that place in the world, at once
	//   HANDS now hold | now release | now key hold W | now key let go W    at once, not in the line
	//   HANDS mark <words>   notes in the log which frame of a film (-samtestrecord) this is
	//   HANDS look [uid]     answers with on_packet { tag = "look", payload = "key=value" lines }: the item
	//                        box, the item menu, the notes on the screen and that item's own slot
	// Does nothing without the probe.
	void hands(const std::string& line);

	// Hand the test's class to the engine's own quickstart, which is the path that starts a
	// game with no menus. Called once after the whole argument loop rather than from
	// parseArg, because -samtestclass may be written after -samtest on the command line.
	void applyToStartup();

	// Whether -samtest was given. Every other entry point here is a no-op when this is false.
	bool active();
	// -samtestfast: whether it was given; the game time one frame stands for, and the frame limit. Both hand back what they
	// are given outside a fast test run.
	bool fast();
	double frameMs(double realMs);
	unsigned int fpsCap(unsigned int limit);
	double fps(double measured);
	// Around the only picture a test needs drawn, the one that finds the thing under the cursor (GO_GetPixelU32). The test
	// tools read it by its name, sam_test_looking, and skip the drawing of all the others.
	struct Looking { Looking(); ~Looking(); };
	// -samtestrecord: the film's name, empty without it; and one finished frame, from GO_SwapBuffers.
	const std::string& film();
	void filmFrame();
	bool filming();   // from the first frame on, filmFrame moves the sound along

	// ---- starting the game ------------------------------------------------------------
	//
	// Mount every named mod and load it, the way the Mods menu would. Called from game.cpp
	// immediately before the quickstart path calls doNewGame, because the menu that normally
	// does this work is exactly what is being skipped. False means a mod folder was missing
	// or would not mount: the run is over and the exit code is already set.
	bool loadMods();

	// The seed a test run uses, so the same command twice gives the same dungeon. Zero when
	// no seed was given and the caller should keep the engine's own time-based one.
	unsigned int seed();

	// The class name -samtestclass asked for, for the quickstart matcher.
	const std::string& className();

	// ---- during the run ---------------------------------------------------------------
	//
	// Called once per frame from the main loop. Runs the watchdog and nothing else.
	void tick();

	// A mod says its run is over. Writes the verdict to the log, sets the exit code from
	// `failed`, and stops the main loop. Returns false (and does nothing) outside test mode,
	// which is what makes sam_test_done safe to leave in a published mod.
	bool done(int passed, int failed);

	// ---- the answer -------------------------------------------------------------------
	//
	// Wraps the value main() was going to return. Outside test mode it hands `engineCode`
	// straight back, so a normal run still reports whatever the engine reported.
	int overrideExitCode(int engineCode);

	// Called once per game tick from the Lua on_tick dispatch, so the count matches a mod's own
	// on_tick calls from game start. On a tick listed by -samtestescape it holds Escape down, and
	// the engine's own Escape check takes it from there (the real path, no shortcut). On a tick
	// listed by -samtestorders it gives every party member that order, as the follower menu would.
	// No-op outside test mode.
	void onGameTick();

	// ---- held modifier keys (3.16.0) ----------------------------------------------
	//
	// The modifiers a claimed use reads (SAMMpInput::takeClaimedUse), as HELD_* bits. During a test
	// run with -samtestmodifiers each call takes the next entry of the list (none = nothing held;
	// past the end, nothing held), so a test can press Use with and without Shift. Otherwise it
	// reads this machine's keyboard: either Shift, Ctrl or Alt key.
	enum : unsigned { HELD_SHIFT = 1, HELD_CTRL = 2, HELD_ALT = 4 };
	unsigned heldModifiers();
}
