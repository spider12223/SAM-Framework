/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_mp_input.hpp
	Desc: keys, bound actions and client-raised engine events in multiplayer.

	THE PROBLEM. A mod's runtime code runs on the host, but a key press, an appraisal, a
	spell learned from a book or a "Use" all HAPPEN on the machine of the player who did
	them. Before this module each of those either fired only for the host's own player or
	fired on the wrong machine:

	  * a joiner's keyboard never produced on_key_pressed anywhere, splitscreen seats 1-3
	    never produced on_action_pressed, and sam_is_action_held(2, ...) on the host
	    answered with the HOST's mouse;
	  * appraisals, identify scrolls, spells learned and "not enough mana" by a joiner fired
	    on no machine at all;
	  * a joiner drank the potion before the host's on_item_use veto could say no, and an
	    equip restriction (on_before_equip) blocked only the host;
	  * on_before_revive ran on EVERY machine, on the level loader's worker thread, and each
	    machine applied its own answer to its own copy of the backpack.

	THE SHAPE. Everything below keeps the one-machine model: the event fires on the HOST,
	about the player it is about, and a handler names players by index. The owner's machine
	only reports what happened (SAMNet ordered channel, S.A.M-only ops), and waits for the
	host's answer where the answer decides what the owner does (a vetoable Use).

	Nothing here reaches a stock machine. A client sends only after the host has told it,
	on this session's channel, that it runs S.A.M (the READY op); a host only sends to a
	client that said HELLO. With no script loaded, none of this runs at all.

	WIRE (op numbers in SAMNet's blocks; the two directions are separate spaces):
	  client -> host  InputFirst+0  EDGES   [u8 n] n x ([u8 kind 0 key/1 action][u8 down][str8 name][str8 binding])
	  client -> host  InputFirst+1  STATE   [u8 nKeys][str8 key]... [u8 nActions]([str8 action][u8 held][str8 binding])...
	  host -> client  InputFirst+0  READY   [u16 version]
	  client -> host  EventFirst+0  USE     [u32 uid][u32 type][u32 status][u32 beatitude][u32 count][u32 appearance][u8 identified]
	  host -> client  EventFirst+0  VERDICT [u32 uid][u8 allow]
	  host -> client  EventFirst+1  UNPING  [u32 callout key]
	  host -> client  EventFirst+2  USABLE  [u32 uid][u32 mapseed][str8 prompt, "" = taken back]
	  client -> host  EventFirst+1  CLAIMED [u32 uid][u8 modifiers: 1 shift, 2 ctrl, 4 alt]   (3.16.0)
	  (on_item_identified, on_spell_learned and on_spell_failed ride SAMNet's own Event op.)

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>
#include <vector>

class Item;
class Entity;
class SamValue;

namespace SAMMpInput
{
	// ------------------------------------------------------------------ keys and actions

	// Is this player's input on another machine, as seen from here? Unlike SAMNet::isRemotePlayer
	// this is also true on the host for a slot that just disconnected: Input::inputs[] answers
	// every index but 0 with THIS machine's buttons in a netgame, so such a slot must never
	// fall through to it.
	bool onOtherMachine(int player);

	// sam_is_key_held(key [, player]). `player` < 0 means "not given": the player the current
	// event is about, else this machine's own (the default the contract check used). The host
	// answers for a player on another machine from what that machine reported: A-Z, 0-9 and
	// F1-F12, the keys on_key_pressed fires for. A local player reads this machine's keyboard.
	bool keyHeld(const std::string& name, int player);

	// Is `action` held by `player`, who is on another machine? On the host, from that machine's
	// reports (false, with one warning, for a player whose game does not run S.A.M). On a
	// client, always false: a client only knows its own buttons.
	bool remoteActionHeld(int player, const std::string& action);

	// The binding `player` (on another machine) has for `action`, as that machine reported it to
	// the host; "" when unknown, and always "" on a client. Valid until the next report.
	const char* remoteActionBinding(int player, const std::string& action);

	// The local player the keyboard belongs to: in splitscreen the player the game gave the
	// keyboard to, otherwise this machine's own player. pollInput stamps its events with this.
	int keyboardPlayer();

	// Host and singleplayer, every game tick (SAMLua::pollActions calls it): fire
	// on_action_pressed / on_action_released for EVERY player whose buttons are on this
	// machine -- splitscreen players 1-3 included, each with their own edges and their own
	// binding. A client does nothing here: its tick hook reports its player's buttons to the
	// host instead, so nothing is sent as a 'SAMA' any more.
	//
	// The list it walks is the twelve vanilla actions followed by every action a loaded mod
	// registered with sam_register_action (SAMSettings), by NAME: "<ns>:<id>". A mod action
	// is polled, reported by a joiner and understood by the host exactly like a vanilla one,
	// because every path here already carried the name and not an index. Only the legacy
	// 'SAMA' packet is index-based, and it stays vanilla-only.
	void pollLocalActions();

	// Host: a 'SAMA' edge from a client on an older S.A.M build (this build reports buttons on
	// the ordered channel and never sends SAMA). Dispatched as before, and ignored from a
	// client that said HELLO, so an action can never fire twice.
	void onLegacyAction(int player, int actionIndex, bool pressed);

	// ------------------------------------------------------------------ messages

	// sam_message's body, both runtimes. A joiner's game reads a few message TEXTS as orders
	// (Barony's own "you survive through your party's persistence" halves their HP and MP,
	// sets hunger and clears their effects), so a mod line that happened to equal one did that
	// to the joiner alone. A line for a player on another machine goes out with one leading
	// space: still a vanilla message, which a stock client shows, but never equal to those.
	void scriptMessage(int player, const std::string& text);

	// ------------------------------------------------------------------ client-raised events

	// player.on_item_identified. Call where an item becomes identified, with the player whose
	// item it is. Fires on the host; a client reports its own player's to the host. On the host,
	// a player on another machine whose game runs S.A.M reports it themselves, so the host's
	// equipped COPY of their gear does not count the same identification a second time.
	void reportItemIdentified(int player, const Item* item);

	// player.on_spell_learned, from addSpell (which only ever runs for a local player).
	void reportSpellLearned(int player, int spellId, const char* spellName);

	// player.on_spell_failed from the caster's own machine (castSpellInit's mana check).
	void reportSpellFailed(int player, int spellId, const char* spellName, const char* reason);

	// ------------------------------------------------------------------ Use and equip

	// Client: a deliberate Use by this machine's player, while the host runs S.A.M. Asks the
	// host first and returns true: the caller must return without doing anything. The host
	// fires player.on_item_use, answers, and on "allow" this module runs useItem again for the
	// same item (found by uid), which then goes ahead and tells the host with USEI as usual.
	// False everywhere else, and for that re-run: the caller carries on exactly as before.
	bool askHostBeforeUse(Item* item, int player);

	// Host: this deliberate USEI is the one the host already approved (and fired
	// player.on_item_use for) when the client asked. Consumes the approval. `item` is the copy the
	// USEI handler just built: the approval is matched on type, status, blessing, appearance and
	// identified -- everything the vanilla packet carries except the count, which can change
	// between the question and the use. The packet has no uid to match on.
	bool takeApprovedUse(int player, const Item* item);

	// Host: a vetoed deliberate Use by a player on another machine. `item` is the copy the USEI
	// handler built in the host's list for that player; nothing else holds it, so free it
	// rather than leave a phantom item in the host's list (and the host's save).
	void dropVetoedUseCopy(int player, Item* item);

	// ------------------------------------------------------------------ claimed use (3.16.0)
	//
	// Use on your own companion opens Barony's companion menu on your own machine and never reaches
	// the host, so a mod that wants "Shift + use" on a companion claims it at load (top-level code runs
	// on every machine) and every machine decides for itself, at once, with no round trip.

	// sam_claim_use. target "own_follower"; modifier "shift", "ctrl" or "alt". False, with a
	// warning, for any other name. Claiming the same pair twice is fine.
	bool claimUse(const std::string& target, const std::string& modifier);
	// Every claim is dropped (the mods are being loaded again or unloaded).
	void clearClaims();
	// actplayer.cpp, where a used follower would open the companion menu. `used` is what Barony
	// selected: a limb or the monster. True when the use is claimed: player.on_use_entity was fired
	// (host, singleplayer) or sent to the host (client), and the caller drops the use. With no claim
	// it returns false before reading anything. Modifiers come from the keyboard player's keyboard
	// only (SAMTest::heldModifiers), so a gamepad press is never claimed.
	bool takeClaimedUse(int player, Entity* used);

	// ------------------------------------------------------------------ usable things (3.17.0)
	//
	// sam_set_usable: Use on that entity fires player.on_use_entity with target "usable" instead of
	// doing what it did. Every S.A.M machine keeps the prompts, because each player's own machine
	// decides what their Use hits. Not saved, and gone with the floor.
	//
	// Host. "" takes the prompt back. False with `why` for a uid that names nothing.
	bool setUsable(std::uint32_t uid, const std::string& prompt, std::string& why);
	// The words over it ("Use" key glyph first, drawn by the game), or nullptr for everything else.
	const char* usePrompt(const Entity* e);
	// WorldUI_t::handleTooltips: a thing the game gives no prompt of its own gets one.
	void giveUsePrompts();
	void forgetUsable();   // host, before a floor loads

	// ------------------------------------------------------------------ the item menu (3.17.0)
	//
	// sam_set_item_action: an entry of the mod's own when `player` right-clicks that kind of item.
	// Picking it fires player.on_item_action on the host and does nothing else. On the player's own
	// machine; gone when the run ends. `item`: a name, a category or "*". `words`: a string or a list;
	// nil takes this mod's entries away. False with `why` when refused.
	bool setItemAction(const std::string& ns, int player, const std::string& item, const SamValue& words, std::string& why);
	constexpr int MAX_ITEM_ACTIONS = 4;   // PROMPT_SAM_ACTION to PROMPT_SAM_ACTION_4
	// What one item's menu has from mods: its own (sam_customize_item's actions), then its kind's.
	std::vector<std::string> itemActions(int player, const Item* item);
	void activateItemAction(int player, const Item* item, int which);

	// player.on_before_equip, decided on the machine of the player who is equipping, before
	// anything is equipped or sent. False = a handler refused. Nothing is said to the player: the
	// handler is what knows why, and on a joiner's machine it must say it with sam_hud_text
	// (sam_message and sam_play_sound are host-kind and refused there).
	bool playerMayEquip(int player, const Item* item);

	// (3.15.0) player.on_before_spell_cast, decided on the caster's own machine when a cast is
	// about to start: after the game's own refusals (not enough mana or gold and the like), before any mana,
	// gold, casting animation or packet. False = a handler refused, and the cast never begins, so it
	// costs nothing in singleplayer or online. Silent, as playerMayEquip is.
	bool playerMayCast(int player, int spellId);

	// (3.20.0) More questions of the same kind, each asked on the player's own machine before
	// anything happens or is sent, and silent when a handler refuses.
	bool playerMayDrop(int player, const Item* item);                     // player.on_before_item_drop
	bool playerMayTrade(int player, const Item* item, bool buying);       // player.on_before_item_buy / _sell
	bool playerMayLearn(int player, int spellId);                         // player.on_before_spell_learned

	// (3.20.0) Host and singleplayer: player.on_before_use, for a thing in the world a player is
	// within reach of and pressed Use on. Always true on a joiner's machine: its host asks.
	bool playerMayUse(int player, const Entity* thing);

	// ------------------------------------------------------------------ revive

	// Host and singleplayer, MAIN thread, before the level-change packets go out: fire
	// player.on_before_revive once for each connected player who is dead, and remember
	// the answers for this floor load.
	void decideFloorRevives();
	// Host: append the answers to an LVLC/LVLR packet whose map name (possibly empty) ends
	// at data[len-1], and return the new length. Appends nothing when nobody was refused, so
	// the packet stays byte-identical to vanilla; a stock client stops at the name's NUL.
	// The answers stay attached to the floor, so the 3-second LVLC reminder can carry them
	// too, to a client that missed the level change and loads the floor from the reminder.
	int appendReviveVerdict(unsigned char* data, int len);
	// Client: read those answers from an LVLC/LVLR, before its level load starts.
	void readReviveVerdict(const unsigned char* data, int len);
	// Every machine: forget this floor's revive answers and go back to the vanilla "everyone is
	// allowed". The first level load of a run is never asked -- there is no level-change packet at
	// that point to carry an answer to the clients on, and asking only on the host would revive on
	// the clients and not on the host -- so the answers must not still be here when doNewGame's own
	// loads call assignActions, or the first floor of a run applies the last answer of the previous
	// one. Three things now guarantee that: the host forgets at fireFloorRevives, a client forgets
	// on its first tick after each load (the answers are consumed inside the level-change packet
	// handler, before any tick), and reviveAllowed answers the vanilla `true` whenever nothing was
	// decided for the current load. Call this too wherever a run boundary is being reset.
	void resetReviveVerdicts();
	// assignActions, any machine, any thread: was this dead player's revive allowed? True whenever
	// nobody was asked for this load, which is the vanilla answer and the one every machine gives.
	bool reviveAllowed(int player);
	// assignActions, any machine, any thread: the loader stood a body up for `player` although
	// their revive was refused, at this position and facing. On a CLIENT this is what makes the
	// next main-thread tick give a local player of its own a camera to watch the floor from; the
	// host does the same thing from actPlayer, so it ignores this. Nothing is announced and no
	// event fires: the death itself happened on the floor they died on.
	void noteKeptDead(int player, double x, double y, double yaw);
	// Host and singleplayer, from actPlayer: is this the FIRST time this player's death procedure
	// has run since they were last alive? A death that a mod refused to revive
	// (player.on_before_revive) arrives on the next floor still at 0 HP, so assignActions stands
	// the body up and the whole procedure runs again -- a second player.on_death carrying the old
	// floor's obituary, a second set of gibs, the backpack bagged a second time -- once per floor
	// for the rest of the run. True once per death; the answer is armed again by notePlayerAlive.
	// Always true when no script is loaded: a vanilla game cannot refuse a revive.
	bool claimPlayerDeath(int player);
	// actPlayer, every tick a player is alive and connected: arms claimPlayerDeath again.
	void notePlayerAlive(int player);
	// assignActions, host: this player was revived by the floor load. Recorded only; the
	// event fires from fireFloorRevives on the main thread, never on the loader thread.
	void noteFloorRevived(int player);
	// Host and singleplayer, MAIN thread, after the level load: fire player.on_player_revived
	// (revive_type "floor_load") for everyone noted, then forget this floor's answers.
	void fireFloorRevives();
	// Host: fire player.on_player_revived now (ghost respawn, a script revive, ...).
	void firePlayerRevived(int player, const char* reviveType);

	// ------------------------------------------------------------------ players leaving

	// Host: a player joined `player`'s slot (lobby join). Re-arms that slot's leave event.
	void notePlayerJoined(int player);
	// Host: `player`'s slot was just marked disconnected (left, dropped, kicked; lobby or game).
	// Fires player.on_player_left once per stay, however many paths notice the same leave.
	// Call it BEFORE anything clears stats[player]->name.
	void firePlayerLeft(int player);
	// Host: tell every other connected client that `player` is gone (vanilla DISC), for the
	// paths that used to tell only the player being dropped. Skipped when no script is
	// loaded, so a modless host's wire stays exactly as it was.
	void relayPlayerGone(int player);

	// ------------------------------------------------------------------ once per run

	// game.on_game_end from a party wipe: true the first time in a run, false after that.
	bool claimPartyWipe();
	// A new run starts (doNewGame, every machine).
	void resetRun();

	// ------------------------------------------------------------------ callouts

	// Host: a handler vetoed `player`'s ping. The pinging machine drew its marker before it
	// asked, so ask it to take the marker down again (S.A.M clients; a stock client keeps it).
	// `key` is the uid the host keyed the callout by.
	void retractCallout(int player, unsigned int key);
}

// (3.8.0) A script moving a player through the game's own controls: sam_hold_input,
// sam_press_input, sam_release_input and sam_set_facing.
//
// THE PROBLEM. A script could move a player only by teleporting it (sam_move_entity), which slides
// the body across the floor with no walking animation, no footsteps, no turning and no way to open a
// door or pick something up. Barony moves, turns and interacts a player from its BOUND ACTIONS
// ("Move Forward", "Turn Left", "Use", ...), read from Input::inputs each frame.
//
// THE SHAPE. A script holds a game action down as if its key were held, and Input::update ORs that
// into the action's binding, so everything downstream (walking, the walk animation, turning, Use on
// whatever the player looks at, an attack swing) runs exactly as for a real key. The player's own
// keys still work alongside. Holds live on the machine the player plays on (the Owner contract
// carries a host call there), are keyed by that machine's Input index, and end when the script
// releases them, when a timed press runs out, or when a run starts.
namespace SAMScriptInput
{
	// The game actions a script may hold, by the names the game's Controls screen binds.
	const std::vector<std::string>& actionNames();

	// Hold `action` down for `player` (who must play on this machine). strength 0..1 is how far an
	// analog action is pushed (turning speed); a key press is 1. ticks > 0 releases it by itself after
	// that many game ticks (50 to a second) counted from the frame it first takes effect; 0 holds it
	// until released. false, with the reason in *why, for an unknown action or a player not here.
	bool hold(int player, const std::string& action, float strength, int ticks, std::string* why);

	// Let go of one action, or every action ("" ) the scripts hold for `player`. Returns how many
	// holds ended; -1 for a player not on this machine.
	int release(int player, const std::string& action);

	// Keep one action, or "all" of them, from the game while scripts go on seeing it (sam_is_action_held,
	// player.on_action_pressed). What a script holds itself still reaches the game, so a mod can take
	// Attack over and swing only when it wants to.
	bool block(int player, const std::string& action, bool on, std::string* why);
	bool anyBlocked();
	bool blocked(int inputIndex, const char* binding);

	// Turn `player` (on this machine) to face `yaw` radians, sam_get_facing's convention. false, with
	// the reason in *why, for a player not here or one with no body.
	bool setFacing(int player, double yaw, std::string* why);

	// (from 3.13.0) sam_stop_momentum. Stop `player` (on this machine) dead: the walking velocity, a heavy
	// crossbow's recoil and any knockback are cleared now, and kept clear for the next `ticks` game ticks the
	// body moves in (0..3000, 50 to a second; 0 = only now; a pause does not count), so held movement keys,
	// a shove (sam_apply_force) and the game's dash move nobody in that window. Moves that place the body
	// directly (sam_move_entity, sam_set_position) still apply. A new call replaces the window, so 0 ends one
	// early, and a new body (a death, a new floor) ends it too. false, with the reason in *why, for a player
	// not here or one with no body.
	bool stopMomentum(int player, int ticks, std::string* why);
	// Engine side, the end of Player::PlayerMovement_t::handlePlayerMovement on the player's own machine:
	// clear the momentum again while a stop holds. One bool test when nobody is stopped.
	void holdMomentum(Entity* my, int player);

	// Engine side, Input::update, for every binding every frame. anyHeld() is false whenever no
	// script holds anything, which is always the case without a mod.
	bool anyHeld();
	bool heldFor(int inputIndex, const char* binding, float* strength);

	// Every hold ends, and every stop (a new run, the end of a game, the scripts reloading).
	void clear();
}
