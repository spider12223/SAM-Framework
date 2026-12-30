// TypeScript definitions for the S.A.M Framework scripting API.
// Generated from the API definition; do not edit by hand.
//
// Drop this beside your mod's .ts files, or reference it:
//   /// <reference path="sam.d.ts" />
//
// 442 functions, 119 events. Each function's "Multiplayer:" line starts with
// its kind (host, owner, screen, read, all, local, any); see docs/multiplayer.md.

declare global {
  /**
   * Grant a class a permanent status effect at character creation (bakes at creation; run at mod-load).
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_add_class_passive(class_: any, effect: any): boolean;

  /**
   * Contribute to the damage multiplier for the hit currently being resolved. 0.25 is +25%, -0.5 is half.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_add_damage_multiplier(fraction: number): boolean;

  /**
   * Put an item into a chest (open or closed), a mimic, a creature's pockets, or a shopkeeper's stock. Defaults: one, EXCELLENT, uncursed, identified, a random appearance. A shopkeeper's stock is laid out again by price so the new item has a slot the window can show; a potion added to a shop takes its standard appearance, as generated stock does.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only. A chest's contents are served to whoever opens it and a shop's when it is entered, so nothing else needs sending. A player on another machine who is browsing the shop has their window closed with the engine's own SHPC; their next talk serves the new stock. A chest they have open gets the item as a new stack, so their window shows it.
   */
  function sam_add_item_to_container(uid: number, item: any, count?: number, status?: number, beatitude?: number, identified?: boolean, appearance?: number): number | undefined;

  /**
   * The same for one creature.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_add_monster_stat_modifier(uid: number, stat: string, id: string, add?: number, multiply?: number): boolean;

  /**
   * Add to a player's move-speed multiplier (the result is clamped to [0.1, 3.0]). Additive counterpart to sam_set_move_speed: use it to stack a bonus onto whatever the multiplier already is (e.g. +0.1 on top of a 2.0 from another ability).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Reaches every S.A.M player's machine in order, like sam_set_move_speed. A player whose game does not run S.A.M still walks at vanilla speed.
   */
  function sam_add_move_speed(player: number, delta: number): number | undefined;

  /**
   * Contribute to one of a player's computed stats. Adds are summed and multipliers multiplied ACROSS EVERY MOD, then applied as (base + adds) * multipliers, so two mods each giving +2 STR give +4, and two each halving give a quarter. Neither mod has to know the other exists. SPEED takes a multiplier only (add must be 0): a player's speed and a monster's are scaled from different bases, so an add would mean different things on each. VISION and SNEAK_VISION are EXTRA tiles on the radius of the player's own light, for seeing in the dark: VISION wherever Perception's light bonus goes (every light they carry, sneaking or not), SNEAK_VISION only while sneaking without a light source, which is the Gremlin's Improved Sneak Vision (+2 in the engine). For these two the formula runs over S.A.M's part only: (the custom race's vision / sneak_vision + adds) * multipliers, capped at -4..6 and -6..6, then the engine's own bonus (Perception, an eyepatch, the Gremlin's +2) is added untouched. So grant sight with add; a multiplier scales only what the race and other mods gave, and x0 cancels that without blinding anyone. Add is limited to +-10000 and multiply to 100.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_add_stat_modifier(player: number, stat: string, id: string, add?: number, multiply?: number): boolean;

  /**
   * Wake every ally near this monster onto an attacker, the way the engine does when something is hit in a room full of its friends. The attacker may be left out for "alerted by nothing in particular".
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_alert_allies(uid: number, attacker_uid?: number): boolean;

  /**
   * Apply a status effect to a player for N ticks (50 ticks = 1s). Optional strength sets the tier/magnitude for effects that carry one (e.g. GROWTH stacks). Omit it for the plain default. Targets the player, never a monster.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_apply_effect(player: number, effect: string, ticks: number, strength?: number): boolean;

  /**
   * Shove an entity, using the engine's own knockback. The angle is a Barony yaw in radians, the same number sam_get_facing gives you, so away-from-you is atan2(theirY - myY, theirX - myX). This is deliberately not a raw velocity write: both act functions throw velocity away unless the knockback effect is active, and a player takes the impulse in a completely different field from a monster, so a hand-written version does nothing at all to the two targets you would actually aim it at. It pulls as well as it pushes (new in 3.18.0): before, a creature on its way to you could not be moved your way any faster than it walks. The optional ticks is how long the stagger lasts and defaults to 30, which is what the engine uses. Force is capped at 7 because a single step bigger than that can jump clean over a wall instead of hitting it. Returns false, with a logged reason, for a creature that refuses knockback outright: liches, minotaurs, the devil and shopkeepers are immune, and the engine's own knockback does nothing to them either. It also returns false for anything whose behaviour never reads velocity at all, which includes the decorative portals sam_spawn_portal creates: use sam_move_entity on those. The angle is wrapped into 0 to 2 pi for you, because the network carries it as a fixed-point number that overflows past about 128 radians.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A resting gold bag moves too (it used to do nothing on any machine), and a shoved item or bag slides on every player's screen and ends where the host's copy comes to rest.
   */
  function sam_apply_force(uid: number, force: number, angle: number, ticks?: number): boolean;

  /**
   * Apply a status effect to a monster by UID for N ticks. Optional strength (new in 3.18.0) sets the tier for effects that carry one, as in sam_apply_effect. COMMAND is the useful one: with a player's index + 1 the monster fights on that player's side until it runs out or the player hits it, without taking one of their follower places. POLYMORPH turns the monster into another one for good (new in 3.18.0): that is a new creature with a new uid, on the next frame, and bosses and shopkeepers stay as they are.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_apply_monster_effect(uid: number, effect: string, ticks: number, strength?: number): boolean;

  /**
   * Attach one of your registered behaviours to a live monster. It runs AFTER vanilla AI each frame rather than replacing it, so the creature still fights and paths normally and your code layers on top.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_attach_behavior(uid: number, behavior: string): boolean;

  /**
   * Keep one of the game's own actions from the game while your mod goes on hearing it. The player presses Attack, the game does nothing, and on_action_pressed and sam_is_action_held still tell your script: that is how you replace the game's swing, block or movement with your own on the key players already use. What a script holds with sam_hold_input or sam_press_input still reaches the game. (new in 3.20.0)
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input.
   */
  function sam_block_input(player: number, action: string, on?: boolean): boolean;

  /**
   * Degrade a worn piece of armour, possibly breaking it. With no slot named, the engine's own picker chooses, so the odds and the exclusions match a real hit. player.on_item_broken has existed as an event with no verb able to cause it.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_break_armor(entity_uid: number, slot?: string): boolean;

  /**
   * Shake a player's camera. 1 is a nudge, ~10 a solid hit, 20+ violent. Feeds Barony's own shake channels so it decays naturally; for a remote client the host forwards it. In JavaScript player and magnitude are required.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A shake for a player on another machine reaches their screen; nothing is sent to an empty player slot.
   */
  function sam_camera_shake(player: number, magnitude: number): boolean;

  /**
   * Whether two items would actually combine, using the game's own comparison rather than a guess at it, so things that never stack (readable books, for instance) correctly answer false. Passing the same item twice is false.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil, not false, when either uid names no item this machine can see, because false here means the two would not merge.
   */
  function sam_can_items_stack(player: number, uid_a: number, uid_b: number): boolean | undefined;

  /**
   * Ask whether THIS entity could stand on that tile. Different from sam_is_spawnable, which only reads the map and cannot see other entities or the asker's own collision profile: levitation, body size and the pass-through set all change the answer. Check with this before sam_set_position instead of dropping a monster inside a wall. True is necessary but not sufficient for a player teleport, which applies extra rules of its own (no teleporting on the minotaur levels, and MFLAG_DISABLETELEPORT maps).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). The entity grid this test reads exists only on the host, so a client's call is refused with a warning and returns nil ("cannot answer here") rather than a confident false.
   */
  function sam_can_stand(uid: number, tile_x: number, tile_y: number): boolean | undefined;

  /**
   * Check before promising the player a swap, so a cursed item does not silently refuse halfway through what your mod said it would do.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil, not false, when the uid names no item this machine can see, because false here means cursed and cannot come off.
   */
  function sam_can_unequip(player: number, uid: number): boolean | undefined;

  /**
   * Cancel a pending timer by id (for the calling mod).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_cancel_timer(id: string): void;

  /**
   * Pick a creature up. From now on it is wherever the carrier's hands are, facing the same way, until sam_put_down_creature or sam_throw_creature. It cannot move or attack, and nothing can hit it. Call it again to change how it is held. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees it in the carrier's hands without delay; in a stock game it follows a little behind and stays on the floor.
   */
  function sam_carry_creature(carrier_uid: number, uid: number, forward?: number, up?: number): boolean;

  /**
   * Immediately FIRE a spell/bolt from a player in the direction they face (free, no mana). Great for 'shoot on block'. Accepts the number sam_get_tome_spell returns, like sam_cast_spell_at and sam_cast_spell_pos. Don't call from an on_spell_cast handler.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_cast_spell(player: number, spell: string): boolean;

  /**
   * Fire a spell AIMED at an entity (aims the bolt toward it) instead of straight ahead. Free cast, host-only.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_cast_spell_at(player: number, target_uid: number, spell: string): number | undefined;

  /**
   * Fire a spell aimed at a map tile. Free cast, host-only.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_cast_spell_pos(player: number, tile_x: number, tile_y: number, spell: string): number | undefined;

  /**
   * Take over Use with a modifier key held on a creature: with this claim, Use with Shift (or Ctrl, or Alt) on a monster that follows the player who pressed it no longer opens Barony's companion menu, and player.on_use_entity fires instead. "own_follower" is the only target so far. Claiming the same pair twice is fine. Every loaded mod gets every claimed use, not only the mod that claimed that key, so a handler checks e.shift / e.ctrl / e.alt for the key it claimed. Call it at top level: a claim lasts until the mods are loaded again. (new in 3.16.0)
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Top-level code runs on every machine, and each one records its own claim and decides on its own player's Use at once, with no wait. A call on the host during a game reaches every S.A.M player too, and one who joins later; a joiner's own call during a game is refused. A joiner's game tells the host, which checks that the player still leads that monster and fires the event there. A machine without S.A.M, or a host without it, opens the menu as before.
   */
  function sam_claim_use(target: string, modifier: string): boolean;

  /**
   * Strip EVERY active status effect from a player at once: buffs and debuffs, vanilla and custom.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_clear_effects(player: number): number;

  /**
   * Put an entity's own look back after sam_set_entity_color: its model and its flames. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every S.A.M player sees the old look again.
   */
  function sam_clear_entity_color(uid: number): boolean;

  /**
   * Drop every immunity YOUR MOD declared, per player, per creature and per species.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_clear_immunities(): number;

  /**
   * Drop a script-set model and go back to whatever the entity would otherwise draw. Clients are told too, so a transformation can end cleanly.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Reaches every S.A.M player in order, so the entity goes back to its original look on their screens too.
   */
  function sam_clear_model(uid: number): boolean;

  /**
   * Put Barony's own nametag back on a creature styled with sam_set_monster_nametag: its leader sees it in the player colour again, and a creature that had no tag before has none. True for a monster that was not styled. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The vanilla tag comes back on every player's machine that runs S.A.M; a stock game never saw the style.
   */
  function sam_clear_monster_nametag(uid: number): boolean;

  /**
   * Make a monster forget its current target.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_clear_monster_target(uid: number, force?: boolean): boolean;

  /**
   * Undo sam_set_species_damage_resist. No arguments clears everything, a species alone clears every type for it.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns 0.
   */
  function sam_clear_species_damage_resist(species?: string, type?: string): number;

  /**
   * Take back every modifier YOUR MOD made, from one player, or with no argument from every player and every monster, which is what a mod's teardown wants. Other mods' contributions are left alone.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_clear_stat_modifiers(player?: number): number;

  /**
   * Take back your mod's XP curve. Levels no other mod has set go back to a flat 100; a level another mod also set keeps that mod's threshold.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_clear_xp_curve(): number;

  /**
   * Make a companion THRUST forward for a few ticks: the punch motion. Call it repeatedly on a fast repeating timer (e.g. every 3 ticks) during an ability to read as a continuous ORA-ORA flurry. Purely visual on the companion itself; combine with sam_cast_spell (forward projectile + real damage) and/or sam_get_nearby_entities + sam_deal_damage for the hits.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The lunge is animated on every S.A.M player's machine.
   */
  function sam_companion_punch(uid: number): boolean;

  /**
   * Spend mana only if the creature has it. Nothing is taken when it cannot afford the cost, which makes this the right one for a custom ability's cost.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_consume_mp(entity_uid: number, amount: number): boolean;

  /**
   * Change how ONE item, or every item of a kind, is named and drawn, what its box says, what its menu offers, what it weighs and whether it wears out: a sword you blessed becomes "Dawnbringer" with a gold border and tells the player what it now does. On one item it goes where the item goes, floors and the save included, exactly as sam_set_item_data does. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Works on any player's item, a creature's and a shop's. Every S.A.M player sees it, with the pictures of their own copy of your mod; an item of a player whose game does not run S.A.M is refused.
   */
  function sam_customize_item(item: number | string, options?: any): boolean;

  /**
   * The floating combat number the game shows on a hit. Lets a mod's custom damage read like real damage instead of being invisible.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_damage_number(uid: number, amount: number, type?: number): boolean;

  /**
   * Deal amount damage to any entity by UID (positive = damage); existence-validated. Name a player and it is that player's hit: the creature turns on them, their enemy bar shows it, and a kill is theirs, with its XP and in on_monster_died's killer. Doors, chests, furniture and other breakable things take damage from it too. (the player is new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_deal_damage(entity_uid: number, amount: number, player?: number): boolean;

  /**
   * Deal damage of a particular weapon class, so the target's own resistance applies. 10 magic damage is 5 against something that halves magic and 20 against something that doubles it, without your script needing to know which. Both stages the engine applies are applied here, in its order: the species damage table, then live effects such as blood ward and sanctuary.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_deal_damage_typed(entity_uid: number, amount: number, type: string, player?: number): number | undefined;

  /**
   * Delete a persisted per-mod key.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_delete_data(key: string): boolean;

  /**
   * Remove whatever behaviour a script attached to this entity. Safe on a uid that has none.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_detach_behavior(uid: number): boolean;

  /**
   * Take mana, and take anything you cannot afford out of HEALTH instead. That overdraw is the point: it is how a blood-magic cost is expressed.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_drain_mp(entity_uid: number, amount: number, notify?: boolean): boolean;

  /**
   * Give a player their own shape back, whatever changed it: sam_transform, a spell or a potion. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_end_transform(player: number): boolean;

  /**
   * Put on or wield an item a player carries, or take it off with false. It does what Equip in the item menu does, so what was in that slot goes back into the bag, a cursed item stays on, and player.on_equip and player.on_unequip fire. Good for loadouts and for a class that changes weapons by itself. (new in 3.20.0)
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by item_uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_equip_item(item_uid: number, on?: boolean): boolean;

  /**
   * Entities of a KIND near a tile. "portal" includes the portals behind the bosses and the last one of the game (new in 3.18.0), which are there but hidden until they open: ask sam_is_visible. This is the gap sam_get_nearby_entities leaves: that one skips anything which is not a monster or a player, so doors, chests, levers, gold and dropped items were invisible to scripts. A kind you spell wrong is logged by name and returns nothing, rather than returning the empty list that looks exactly like "nothing nearby"; each distinct wrong word is reported once. It never returns the engine's shared marker uids (particles, flames, a client's own local effects), so every uid it returns works with the other functions.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Never returns the engine's shared marker uids (particles, flames, a client's own local effects), so every uid it returns can be used with the other functions. Nor the parts of the first-person view, a player's hands and held things (new in 3.18.0). Each machine answers from its own copy, which on a client can lag the host.
   */
  function sam_find_entities(x: number, y: number, radiusTiles: number, kind?: string): any;

  /**
   * Fire a custom event to ALL Lua + JS/TS scripts cross-runtime. Numbers and strings cross over, and true and false arrive as 1 and 0. Nothing else does: no tables, no functions. Recursion is capped at depth 8.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_fire_hook(name: string, event?: any): number;

  /**
   * Armor class as the damage formula sees it, gear included.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_ac(uid: number): number;

  /**
   * What the player actually has an action bound to: use it to print a correct prompt instead of guessing a key.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine answers with the binding their game reported (nil until it has).
   */
  function sam_get_action_binding(player: number, action: string): string | undefined;

  /**
   * The melee attack figure the engine itself would use for this creature's next swing, weapon and stats included.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_attack(entity_uid: number): number | undefined;

  /**
   * Read a player's attack speed multiplier. (new in 3.17.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_attack_speed(player: number): number;

  /**
   * The rows mods added to a player's backpack. The Backpack cloak's rows are not counted. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_backpack_rows(player: number): number;

  /**
   * Read what sam_set_body_scale set. (new in 3.17.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_body_scale(uid: number): number;

  /**
   * How much extra attack this creature gets against that particular target: slayer enchantments and the like.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_bonus_attack_vs(entity_uid: number, target_uid: number): number | undefined;

  /**
   * Where the camera actually is, in the same tile units the setters take. mode is "vanilla", "orbit", "absolute", or "flat" with sam_set_camera_flat (new in 3.20.0).
   *
   * Multiplayer: local. Answers for the machine running the script. Given a player on another machine (player), it is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil for a player on another machine, and logs it once.
   */
  function sam_get_camera(player: number): any;

  /**
   * Whom a player or a creature carries. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_carried_creature(carrier_uid: number): any;

  /**
   * Which class a player is, as an identifier you can act on: a custom class's "namespace:class" id, or the vanilla class's own name. Accepted by sam_patch_class, sam_add_class_passive and the rest, so you can read a player's class and then change it. It is not a display string; a custom class returns its id rather than its title. To ask "is this player that class", use sam_is_class.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_class(player: number): string | undefined;

  /**
   * What is inside a chest, or what a creature is carrying. For a creature, sam_monster_get_inventory also tells worn gear from pockets and gives each item's uid.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_container_items(uid: number): any;

  /**
   * How much of a given weapon class this creature actually takes: 1.0 normal, 0.5 half, 2.0 double. Equipment, effects and magic resistance are all included: it is the same call the character sheet makes to draw the number a player sees. Defaults to "magic".
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_damage_resist(entity_uid: number, type?: string): number | undefined;

  /**
   * Today's date on this machine, which is how you make content that only appears at Halloween or over Christmas. Per-machine, so treat it as decoration rather than as a rule.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_date(): any;

  /**
   * Distance between two entities on the FLOOR PLANE. Height is ignored, so a bat hovering directly overhead reads as zero tiles away. That matches how the game's own range checks work, which is why it is not corrected for here. Use this rather than working it out from sam_get_position, which rounds to whole tiles and so is wrong by up to a tile in each axis.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_distance(uid_a: number, uid_b: number): number | undefined;

  /**
   * Distance from an entity to a tile, measured to the centre of that tile, which is where the game places things.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_distance_to(uid: number, x: number, y: number): number | undefined;

  /**
   * How many ticks of an effect are left (50 = 1s), so a debuff can scale or decay by time remaining.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). A client does not count effect timers (it only knows whether an effect is on), so its call is refused and returns nil rather than a misleading 0.
   */
  function sam_get_effect_duration(player: number, effect: string): number | undefined;

  /**
   * The effect's strength/magnitude for effects that store one (GROWTH tiers, potion STR).
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_get_effect_strength(player: number, effect: string): number | undefined;

  /**
   * A stat as the game actually uses it (gear, effects and curses folded in) rather than the raw number on the sheet.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_effective_stat(uid: number, stat: string): number;

  /**
   * Every active effect on a player at once: react to "any debuff" or strip all buffs without polling each effect by name. Names match the effect events in Lua and JavaScript alike: the lowercase vanilla name ("poisoned"), a mod's "namespace:effect" id, or "CUSTOM:<id>" for an unnamed custom slot, so a list from here can be compared directly against an event's effect_name.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript). A client does not count effect timers, so the ticks it could give would be wrong; its call is refused.
   */
  function sam_get_effects(player: number): any;

  /**
   * Read back the colour a mod set on an entity with sam_set_entity_color. (new in 3.16.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy: the host sends every colour to every S.A.M player, including one who joins later, so a client can lag the host by a moment.
   */
  function sam_get_entity_color(uid: number): any;

  /**
   * Read which way an entity is pointing. sam_get_facing takes a PLAYER index and reads where that player looks; this takes an entity uid, which is what a behaviour is handed. Feed it straight to sam_spawn_projectile to fire where the thing is aiming. Always in [0, 2π): an entity whose raw yaw was negative used to read as nil.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy of the entity. On a client it can lag the host, and a flag the host clears without telling clients can stay set there. Read on the host when the answer matters.
   */
  function sam_get_entity_facing(uid: number): number | undefined;

  /**
   * Read one of Barony's entity flags by name. An unknown name gives you nil, never false: false is a real answer to a question like "is this passable", so handing it back for a typo would send your script down the wrong branch without a word. Readable on a client, but a client's copy of a flag is only as fresh as the last update the host sent about that entity.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy of the entity. On a client it can lag the host, and a flag the host clears without telling clients can stay set there. Read on the host when the answer matters.
   */
  function sam_get_entity_flag(uid: number, flag: string): boolean | undefined;

  /**
   * The entity's collision box. Any overlap test or aim cone written in script needs this, and it was not readable before. In JavaScript this returns an array.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_entity_size(uid: number): any;

  /**
   * Which model an entity is currently drawing. Pairs with sam_get_model, which reports only a model your own script set.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_entity_sprite(uid: number): number | undefined;

  /**
   * Age of an entity in frames. Divide by sam_get_tick_rate for seconds. Useful for despawning your own spawns after a while without keeping a table of them.
   *
   * Multiplayer: local. Answers for the machine running the script. Each machine answers from its own copy. Each machine counts separately, and a client's count starts when that client first received the entity. Use the host's value for timing.
   */
  function sam_get_entity_ticks(uid: number): number | undefined;

  /**
   * What kind of thing a uid refers to. Lets one handler deal with a mixed list of uids without guessing from what other calls happen to succeed. Every word it returns is one sam_find_entities accepts, so you can read a kind and then go looking for more of the same.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_entity_type(uid: number): string | undefined;

  /**
   * Get the item NAME equipped in a slot (ARMOR==BREASTPLATE, BOOTS==SHOES). Vanilla items only: it can't name a custom item, so use sam_get_equipped_item_id to test for one. In JavaScript player and slot are required.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Ask on the host for anyone but yourself: the host's copy of every player's worn items is exact.
   */
  function sam_get_equipped_item(player: number, slot: string): string | undefined;

  /**
   * Get the item ID equipped in a slot. Compare it against sam_item_id("namespace:item") to check whether YOUR custom item is equipped: the id is a number, so the name-returning version above can never match it. In JavaScript player and slot are required.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Ask on the host for anyone but yourself: the host's copy of every player's worn items is exact.
   */
  function sam_get_equipped_item_id(player: number, slot: string): number | undefined;

  /**
   * Where the ladder or portal off this floor is, found the same way the game's own dowsing does it. The portals behind the bosses and the last one of the game count as well, once they have opened (new in 3.18.0). In JavaScript this returns an array.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_exit_position(): any;

  /**
   * How many rings a player may wear beside the one in the ring slot. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_extra_rings(player: number): number;

  /**
   * Read which way a player is looking. 0 = +x (east), increasing toward +y, so the forward unit vector is (cos yaw, sin yaw) and 'behind' is yaw + π. Use it to place things relative to a player's facing (a marker in front, a follower behind) or to aim. Host-authoritative for remote players; a client always sees its own facing correctly.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_facing(player: number): number | undefined;

  /**
   * Read a lobby setting the host chose at game start. Lets a mod adapt to the run it is actually in: skip a hunger mechanic when hunger is off, or scale difficulty when hardcore is on.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_flag(flag: string): any;

  /**
   * Get the current floor/dungeon level.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_floor(): number;

  /**
   * Whose follower a creature is. Works for any ally the player's side owns, not only party members: a recruited monster, a party member, a summon that follows. A wild monster, a player and a uid that is nothing all answer nil/undefined.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Host only, like the monsters themselves.
   */
  function sam_get_follower_leader(uid: number): number | undefined;

  /**
   * How filling a food is. Takes an item TYPE rather than a uid, so you can price food your mod has not spawned yet. Vanilla foods only: the engine's table has no entry for custom items, so your own food answers 0.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_food_satiation(item_type: number): number | undefined;

  /**
   * Read what a player is turned into right now. Their race is sam_get_race and does not change. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_form(player: number): number | undefined;

  /**
   * How fast this machine is drawing. Local to whoever asks, so never let it decide anything shared: two players will get different numbers and their games will disagree.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_fps(): number;

  /**
   * How fast the world is running compared with real time, as set by sam_set_game_speed or /sam_gamespeed. 1.0 with nothing set, and always 1.0 in a netgame, where a speed cannot be set.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_game_speed(): number;

  /**
   * The regeneration bonus this creature carries. It is what makes sam_get_regen_interval shorter.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_healring(entity_uid: number): number | undefined;

  /**
   * Read what is on a player's hotbar right now. slot is 0 to 9, the numbering a class's starting_items hotbar_slot uses. kind is "spell" or "item". For a spell, name is a mod spell's "namespace:spell" or a vanilla spell's internal name and type is the spell's id; for an item, name is the item's internal name (a mod item's "namespace:item") and type is its item type number. uid is the item's uid. Empty slots are left out. Read only: no script call sets a hotbar slot (the game's own auto-add can still place an item or spell that a script grants, when the player has that option on and a slot is free).
   *
   * Multiplayer: local. Answers for the machine running the script. Given a player on another machine (player), it is refused with a one-time warning and returns nil (undefined in JavaScript). Returns nil for a player on another machine, and logs it once for each such player. A seat nobody plays on also returns nil, with nothing logged.
   */
  function sam_get_hotbar(player: number): any;

  /**
   * Read any creature's health by UID.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_hp(entity_uid: number): number | undefined;

  /**
   * Read a player's hunger multiplier. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_hunger_rate(player: number): number;

  /**
   * The picture's own pixel size, so a script can centre or scale it instead of hard-coding the numbers it was exported at. Also the cheapest way to check a picture actually resolves.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_image_size(image: string): any;

  /**
   * List a player's inventory. Use each item's uid with the item functions and sam_remove_item. name is the vanilla internal name, or a mod item's own "namespace:item" id (in Lua and JavaScript alike), so it can be told apart from other mod items and fed back into sam_grant_item. equipped is true only for the exact item being worn, so a spare identical ring in the bag does not count; it agrees with sam_is_item_equipped.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own. The uids a remote player's list gives you work with every item function: readers answer from the host's copy, writers are carried to that player's machine. A remote player's item crosses as a type NUMBER, and a mod's item numbers follow the order that machine's mods loaded, so the host names it from its own table: right when both machines load the same mods in the same order, wrong otherwise. An item whose type this host has no definition for is left out of that player's list entirely rather than guessed at.
   */
  function sam_get_inventory(player: number): any;

  /**
   * Count how many of an item (vanilla or custom name) a player holds.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own.
   */
  function sam_get_inventory_count(player: number, item_name: string): number | undefined;

  /**
   * Everything plain about one item in a single call, rather than a dozen separate getters. The computed values live in their own functions (sam_get_item_name, sam_get_item_value, sam_get_item_weight) because each runs real engine code instead of reading a field.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.
   */
  function sam_get_item(uid: number): any;

  /**
   * The armour value. Same caveat as sam_get_item_attack: the optional wearer only matters for cursed-item inversion, not for their skill or stats.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.
   */
  function sam_get_item_ac(uid: number, player?: number): number | undefined;

  /**
   * The weapon's attack value. The optional player is passed to the engine, but it only affects a few special cases such as shapeshifting and cursed-item inversion: it does NOT add that character's skill or strength, so two ordinary humans get the same number. For a real to-hit you still need the character's own stats.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.
   */
  function sam_get_item_attack(uid: number, player?: number): number | undefined;

  /**
   * The category of an item (WEAPON / ARMOR / GEM / POTION / SCROLL / SPELLBOOK / …). Pass an event's item_type to react by category, for example to reward the player for identifying any GEM.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_item_category(item: any): string | undefined;

  /**
   * Read what a mod wrote on an item. (new in 3.17.0)
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. The host reads every player's items; a joiner's own code reads that player's own items.
   */
  function sam_get_item_data(uid: number, key: string): any;

  /**
   * Look up one item by type number or by name. The attributes sub-table is where a tooltip's numbers come from (ATK, AC and so on), so this is enough to render your own item description in a panel.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_item_info(item: number): any;

  /**
   * The item's name, using the alias an unidentified item shows rather than its true name. Note this is the bare name: the blessed, cursed and condition wording the player sees in the tooltip is added separately by the game and is not included here.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.
   */
  function sam_get_item_name(uid: number): string | undefined;

  /**
   * Who this item belongs to. It is what the shopkeeper's theft rules read, so it is also how a mod knows whether something was taken rather than bought. An item nobody owns returns nil rather than zero.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns false, not nil, when the uid names no item this machine can see, because nil already means nobody owns it. On the host it reads a remote player's items from the copy their game reports.
   */
  function sam_get_item_owner(uid: number): number | undefined;

  /**
   * Where this kind of item is worn. Works for custom items too, so an auto-equip mod does not need its own table.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_item_slot(item_type: number): any;

  /**
   * What this pile is worth: the engine's per-item value multiplied by how many you have. Blessing and condition are not part of it, because the engine's own gold value ignores them too; the shop applies those separately when it quotes a price.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.
   */
  function sam_get_item_value(uid: number): number | undefined;

  /**
   * Weight of the whole stack, with the engine's quiver rule applied. Add these up across sam_get_inventory for a carried total.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own.
   */
  function sam_get_item_weight(uid: number): number | undefined;

  /**
   * Get the SAM-tracked per-player kill count for this session.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_get_kills(player: number): number | undefined;

  /**
   * Everything about the current floor. sam_get_floor returns a bare number that cannot tell a secret branch from the main one, so location-gated content was impossible before this. map is the map's file name when the party came here by name (sam_travel_to_map, an exit or a custom portal that names one), else empty (new in 3.17.0).
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_level_info(): any;

  /**
   * How lit a tile is, computed exactly the way the engine computes it, so the number you get back is the number monster vision thresholds on rather than an approximation of it. Barony keeps one SHARED lightmap holding light that is there for everyone (a wall torch, a lit room) plus one per camera that also holds that player's own glow. This reads the shared one by default, because that is the one the AI reads. Pass a player index if you want what that player's screen actually shows instead.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. The shared lightmap the monster AI reads exists only on the host, so a client's call is refused with a warning. It answers with nothing at all rather than 0, because 0 is a real light level: pitch darkness.
   */
  function sam_get_light_at(x: number, y: number, player?: number): number | undefined;

  /**
   * One body part of a player, or of a creature the game can put a helmet on (a human, goblin, skeleton, gnome, kobold and the like), as the game left it this tick: the model the game put on it (sprite, and model when that is a mod's own .vox), whether the game hid it (visible), where it is, how it is turned, the point it is drawn from (focal) and its scale. A mod can check where a worn or held item really sits, or line an effect up with a hand or the head. On a player, extra_1 to extra_13 (from 3.9.1) are their race's extra_limbs, in the order the race lists them. Read-only.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_limb(uid: number, part: string): any;

  /**
   * The set of items a random roll of that category and level window would draw from: the sheet's item_level test (so a sam_patch_item level counts), mod-registered items, and the loot tables (an item weighted 0, outside its floor window, or kept out of the given context is absent). Without a context the context rule is not tested. The per-roll chance drops the engine makes on five items (tin opener, lantern, frying pan, backpack, grass sprig), the store-type exclusions and the GEM shortcut (nine gem rolls in ten return glass before the pool is read) are not in it; they happen inside the roll.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads tables every S.A.M machine keeps a copy of, so a client answers the same as the host once the host's table calls have reached it.
   */
  function sam_get_loot_pool(category: string, min_level: number, max_level: number, context?: string): any;

  /**
   * The raw magic-resistance point count. Each point is a separate reduction: this is the input, sam_get_damage_resist(uid, "magic") is the result.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_magic_resist(entity_uid: number): number | undefined;

  /**
   * The rules this particular map sets. Worth checking before a mod grants levitation or teleports someone, because a map that forbids it will simply undo your effect and the player will not know why.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_map_flags(): any;

  /**
   * The per-floor generation seed, which is the same number on the host and on every client because a client rebuilds the floor from it. Distinct from sam_get_seed, which identifies the whole run.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_map_seed(): number;

  /**
   * Read any creature's maximum health by UID.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_max_hp(entity_uid: number): number | undefined;

  /**
   * Read any creature's maximum mana by UID.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_max_mp(entity_uid: number): number | undefined;

  /**
   * The ceiling for this item and this player, which differs for arrows, thrown gems and scrap. Read it before writing a count.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_max_stack(player: number, uid: number): number | undefined;

  /**
   * Read back the model ID a script set on this entity, or the mod model a spawned entity was created with. Returns nil for an entity drawing its ordinary model.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Answers the same on every machine, because the model crosses the network by name. One exception: a player whose game never received the announcement -- it joined while the host already had more than 512 calls waiting for it, or it is not running S.A.M -- answers nil there. The host writes a line to the log when it has to refuse an announcement, so this is visible rather than silent.
   */
  function sam_get_model(uid: number): string | undefined;

  /**
   * Every S.A.M mod loaded right now. Cross-mod integration with zero engine work: soft-depend on another mod, avoid double registering, or light up extra content when a partner mod is present.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_mods(): any;

  /**
   * Read per-monster scratch data (boss phases, etc.); in-memory, cleared on shutdown.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_monster_data(uid: number, key: string): any;

  /**
   * How many ticks of an effect a monster has left.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_monster_effect_duration(uid: number, effect: string): number | undefined;

  /**
   * A monster effect's strength/magnitude.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_get_monster_effect_strength(uid: number, effect: string): number | undefined;

  /**
   * Every active effect on a monster at once. Custom slots appear under the id you declared them with, like "mymod:frostbite", and vanilla ones under the lowercase name the effect events use.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript). In Lua the names now match JavaScript and the effect events: lowercase for a vanilla effect, the mod's 'ns:effect' for a custom one, and 'CUSTOM:<id>' for an unnamed slot. A Lua script comparing against 'POISONED' must change.
   */
  function sam_get_monster_effects(uid: number): any;

  /**
   * For a mod's custom monster this is the variant name it was given ("Rathalos"). A plain vanilla creature carries an empty variant name, so this falls back to the species name and never hands a script an empty string. DISPLAY only: a named creature answers with its own epithet (a shopkeeper is "Adrian"), and no call takes that back. To clone or patch what you are looking at, use sam_get_monster_type, which returns the species name that sam_spawn_monster and sam_patch_monster accept.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_monster_name(uid: number): string | undefined;

  /**
   * Read a monster's stat by UID. DEX aliases SPEED.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_get_monster_stat(uid: number, stat: string): number | undefined;

  /**
   * Get the player index a monster is currently targeting (if any).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). A client's call returns nil, never 0, because 0 would read as "hunting the host".
   */
  function sam_get_monster_target(uid: number): number | undefined;

  /**
   * Read back what a monster is currently hunting, as a uid, whether that is a player, another monster or anything else with a body.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_get_monster_target_uid(uid: number): number | undefined;

  /**
   * Identify a creature by name instead of the raw integer in an event payload. NOTE this is the BASE type: a custom monster is a variant of a vanilla species, so a mod's "Rathalos" built on a bat answers "bat". Use sam_get_monster_name for the variant's own name, or sam_monster_has_trait to tell modded creatures apart.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_monster_type(uid: number): string | undefined;

  /**
   * Read a player's move-speed multiplier.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Every S.A.M machine holds every player's multiplier, so a client can read anyone's and gets the host's answer.
   */
  function sam_get_move_speed(player: number): number;

  /**
   * Read any creature's mana by UID.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_mp(entity_uid: number): number | undefined;

  /**
   * What is playing right now: one of a mod's tracks ("mymod:boss") or a vanilla name ("mines02", "shop").
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_music(): string | undefined;

  /**
   * List UIDs of monsters/players within radius tiles of a player (never raw pointers). In JavaScript both arguments are required.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Works on a client too (it used to return an empty table there). Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_nearby_entities(player: number, radius: number): any;

  /**
   * The rectangle the level generator is actually allowed to use, which excludes the perimeter gap some maps reserve. A spawner that ignores this can place things inside the outer wall. In JavaScript this returns an array.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_playable_bounds(): any;

  /**
   * Read back a per-player in-memory value set by sam_set_player_data.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_get_player_data(player: number, key: string): any;

  /**
   * Get a player's entity uid, so the uid-based world-ops (get/set position) can act on that player's body.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_player_uid(player: number): number | undefined;

  /**
   * What the player points at in the world, after sam_set_controls gave them a pointer: aim a blast at a spot on the floor, mark the monster under it, build where they click. (new in 3.20.0)
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host it works for every player: a joiner's game reports its pointer.
   */
  function sam_get_pointer(player: number): any;

  /**
   * Read any entity's map-tile position (player, monster or ground item). Get a player's uid with sam_get_player_uid.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_position(uid: number): any;

  /**
   * Exact position, including the sub-tile fraction and the z axis. sam_get_position rounds to a whole tile and drops z entirely, so nothing in script could tell a flying bat from a rat standing underneath it, or two creatures sharing one tile. In JavaScript this returns an array [x, y, z].
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_position_precise(uid: number): any;

  /**
   * Get a player's race: a custom race's "namespace:race" id, or the vanilla race name ("human", "skeleton", …). Use it in a race behavior script to gate logic to players of that race.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_race(player: number): string | undefined;

  /**
   * The ranged attack figure for this creature, optionally including a quiver bonus.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_ranged_attack(entity_uid: number, quiver_bonus?: number): number | undefined;

  /**
   * This machine's wall clock. Same warning as sam_get_fps: two players' clocks differ, so this must not feed a dice roll or anything you save.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_real_time(): number;

  /**
   * How often this creature regenerates health naturally. SMALLER is faster.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript). For a client's own player it can miss the vampiric-aura bonus while more than 5 seconds of it remain (clients do not count effect timers); read it on the host for an exact value.
   */
  function sam_get_regen_interval(entity_uid: number): number | undefined;

  /**
   * The room a place is in: its size, its doors, its openings and every tile you can stand on. For anything that happens room by room: lock the doors and start a fight, fill a room with monsters, put the camera in its middle. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_room(x: number, y: number, most_tiles?: number): any;

  /**
   * The run clock the game itself displays. It stops during the intro, while you are dead, and while THIS machine has the game paused. Not the same as sam_get_time_played, which counts wall time since the program started, menus included. In multiplayer each machine counts its own, and pausing is local, so a player who spent a minute in their menu is a minute behind everyone else: read it on the host if a rule depends on it.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_run_time(): number;

  /**
   * Read an entity's scale. The counterpart to sam_set_scale, which shipped without a reader. In JavaScript this returns an array.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy; on a client the scale is rounded to steps of 1/128.
   */
  function sam_get_scale(uid: number): any;

  /**
   * Read the seed identifying this run. Pair it with sam_random when you want per-run variety.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_seed(): number;

  /**
   * The value one of your settings holds right now on THIS machine: what the player confirmed in Settings, else what your settings file held at load, else the default. Cheap: read it when you need it rather than caching it.
   *
   * Multiplayer: local. Answers for the machine running the script. Per machine. The host's slider is the host's; a joiner's slider is the joiner's. A mod that needs one value everywhere reads it on the host and sends it with sam_send_packet.
   */
  function sam_get_setting(id: string): boolean | undefined;

  /**
   * Read a player's shop price multipliers. (new in 3.20.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_shop_prices(player: number): any;

  /**
   * A proficiency rank. Accepts both spellings: "PRO_SWORD" (the class schema) and "sword" (what player.on_proficiency_increased hands you). effective (default true) includes the equipment bonus the game actually uses; pass false for the raw trained rank. Ranks were completely unreadable before this, even though the framework has always fired the event.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (uid), and anything else is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_get_skill(uid: number, skill: string, effective?: boolean): number | undefined;

  /**
   * List the spells a player currently knows.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own. A remote player's spells are reported by NAME, so they are right whatever order the mods loaded in.
   */
  function sam_get_spells(player: number): any;

  /**
   * Read a live player stat.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. A client's own HUNGER is at most 5 seconds behind the host's.
   */
  function sam_get_stat(player: number, stat: string): number | undefined;

  /**
   * Read back what your own id currently contributes, so a mod does not have to remember. Only your mod's ids are visible to you.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_stat_modifier(player: number, stat: string, id: string): any;

  /**
   * The attack figure this creature would apply to a thrown weapon.
   *
   * Multiplayer: read. The host can read every creature; a client can read only its own player's uid (entity_uid), and anything else is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_get_thrown_attack(entity_uid: number): number | undefined;

  /**
   * Logic frames per second. Barony's step is fixed, so there is no delta time to ask for; this is the constant every per-second conversion needs.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_tick_rate(): number;

  /**
   * Read one map tile. Liquid comes from the FLOOR tile, and the engine decides which tiles are liquid from their image filename, so a mod's own tile named "...lava..." reports as lava here too.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_tile(x: number, y: number): any;

  /**
   * Get elapsed game ticks for the current run.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_get_time_played(): number;

  /**
   * Which spell a spellbook or a spell tome contains. This is the bridge from an item to the spell functions: pair it with sam_grant_spell to teach whatever a book holds without hardcoding the pairing. Anything that is not a book returns nil.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns false, not nil, when the uid names no item this machine can see, because nil already means the item teaches no spell. On the host it reads a remote player's items from the copy their game reports.
   */
  function sam_get_tome_spell(uid: number): number | undefined;

  /**
   * How fast something is moving and in what direction. Enough to lead a moving target, or to tell a charging monster from a standing one. In JavaScript this returns an array.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's own copy of the entity, which on a client is interpolated between the host's updates and can lag it by a fraction of a second. Two machines can therefore answer slightly differently at the same moment: decide anything that depends on the exact number on the host and send the verdict with sam_send_packet, rather than working it out inside on_packet.
   */
  function sam_get_velocity(uid: number): any;

  /**
   * Read a player's worn weight multiplier. (new in 3.17.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_worn_weight(player: number): number;

  /**
   * Read the current threshold. Answers 100 unless a mod said otherwise, so it is also how to read vanilla's number.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_get_xp_threshold(level: number): number;

  /**
   * Throw a chunk of gore off a creature. The optional sprite overrides the model.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The chunks are seen by every player. A custom gib sprite crosses as a model number, so use vanilla model numbers for gibs in multiplayer.
   */
  function sam_gib(entity_uid: number, sprite?: number): boolean;

  /**
   * Hands an item from a player's backpack to an ally that follows them. count is how many (leave it out, or 0, for the whole stack; more than the stack, or below 0, is bad_count). The whole stack moves as the same item, with the same uid; a part makes a new item for the part and the player keeps the rest under the old uid. Nothing moves until the next game tick, so the call is safe from inside any event handler.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_give_item_to_ally(player: number, uid: number, item_uid: number, count?: number): any;

  /**
   * Add gold to a player (clamped to >= 0), syncing the client HUD.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_grant_gold(player: number, amount: number): boolean;

  /**
   * Give an item to a player: a vanilla name (e.g. "IRON_DAGGER") or a custom "namespace:item". The optional beatitude, status and count shape the item. A grant never asks player.on_before_item_pickup, so it cannot be vetoed.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player on another machine receives it through the game's own item packet, so this works even for a player whose game does not run S.A.M; a mod item arrives as a rock for a player whose game does not have that mod. In singleplayer, slots 1 to 3 are not players and are refused.
   */
  function sam_grant_item(player: number, item_name: string, beatitude?: number, status?: number, count?: number): boolean;

  /**
   * Teach a player a spell: a vanilla SPELL_ name, a custom "namespace:spell", or the number sam_get_tome_spell returns. player.on_spell_learned fires once, on the host, when the spell is actually learned.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Carried to the player's own machine, where their spell list lives. Works for every player whose game runs S.A.M; a player without S.A.M is refused with a warning. When granting to another player prefer the NAME, because a mod's spell numbers follow mod load order. If their game refuses (the spell is already known), the reason shows in the host's log.
   */
  function sam_grant_spell(player: number, spell: string): boolean;

  /**
   * Give a player experience. Crossing the threshold levels them up naturally on the next tick, firing player.on_level_up, and respects any curve set with sam_set_xp_curve.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_grant_xp(player: number, amount: number): number | undefined;

  /**
   * Whether a key exists, without loading it. This genuinely distinguishes stored-but-empty from never-stored: saving nil writes a real entry, so sam_has_data is true while sam_load_data gives you nothing back. Use sam_delete_data when you want a key to actually be gone.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_has_data(key: string): boolean;

  /**
   * Check whether a player currently has a status effect.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_has_effect(player: number, effect: string): boolean | undefined;

  /**
   * Restore health to any player or monster by UID. Returns what actually landed, not what you asked for: health is clamped to the maximum, so a 50-point heal on something three short of full restores three.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_heal(entity_uid: number, amount: number): number | undefined;

  /**
   * Take the overlay away early. With no player it hides the overlay of the player the current event is about (outside an event: your own, and in splitscreen every local player's); -1 hides every player's in multiplayer.
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_hide_image(player?: number): boolean;

  /**
   * Singleplayer only. Briefly freeze enemy and projectile logic, a freeze-frame, for duration_ms (capped ~400). The player, HUD weapon and hand magic keep animating, so it reads as a punchy impact beat.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. In multiplayer it does nothing and says so once in the log: freezing the host's logic would desync the clients.
   */
  function sam_hitstop(duration_ms: number): boolean;

  /**
   * Hold one of the game's own actions down for a player, as if its key were held, until sam_release_input. It goes through the same code as the real key, so a player on keyboard and mouse walks with the walk animation, turns with the camera, and Use picks up what the player is looking at (all three tried in the game); footsteps and Attack go through the same code but were only read in it. sam_set_position, sam_move_entity and sam_apply_force only place or shove a player. The actions are the game's Controls names: Move Forward, Move Backward, Move Left, Move Right, Turn Left, Turn Right, Look Up, Look Down, Quick Turn, Use, Attack, Cast Spell, Defend and Sneak. strength is how far an analog action is pushed, which sets the turning speed for Turn Left and Turn Right; a key press is 1, and 0, a negative number or NaN count as 1. The player's own keys keep working alongside. A player on a game controller moves, turns and looks with the stick, so a held Move, Turn or Look action does nothing for them (read in the code); Use, Attack, Cast Spell, Defend, Sneak and Quick Turn work for them too. Otherwise, where the real key does nothing (the game paused, for example) a held one does nothing either. No key needs to be bound: the hold is added to the action itself (read in the code).
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Runs on the machine the player plays on, where their buttons are read: the host's call about a joiner is carried there and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning, and so is a call made by a script on a joiner's own machine.
   */
  function sam_hold_input(player: number, action: string, strength?: number): boolean;

  /**
   * Show or update a horizontal bar: a custom resource, a charge meter, a boss health track. frac is clamped to 0..1; 0 draws as empty rather than a sliver.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_hud_bar(id: string, x: number, y: number, w: number, h: number, frac: number, color?: number, player?: number): boolean;

  /**
   * Remove one HUD element. No id removes the whole script HUD: sam_hud_clear(nil, p) clears everything on one player's screen. The HUD is also dropped automatically when the mod unloads, so it can never outlive the mod that drew it.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_hud_clear(id?: string, player?: number): boolean;

  /**
   * A PERSISTENT picture that rides on one follower's bar in Barony's own ally list (top right of the screen): dx and dy are from that bar's top-left corner, in virtual screen pixels, so a negative dx puts it just left of the bar. It moves with the list as it scrolls and animates, fades with it, and is hidden while that follower's bar is not shown (scrolled away, the list closed, the follower gone), then comes back on its own. The image takes the same names as sam_hud_image, "game:" paths included. Cleared with sam_hud_clear(id), like any HUD element. Use it for anything about one follower that belongs beside its health bar: a rank, a mood, a marker. (new in 3.16.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. The bar is looked for in the lists of the players on the machine it is shown on, so show it on the screen of the follower's leader.
   */
  function sam_hud_follower_image(id: string, uid: number, dx: number, dy: number, w: number, h: number, image: string, color?: number, player?: number): boolean;

  /**
   * Choose the font of one HUD text: one of the game's own ("fonts/pixelmix.ttf#16#2", "fonts/pixel_maz.ttf#32#2") or a .ttf in your mod. Call it before or after sam_hud_text; the text keeps it until sam_hud_clear. (new in 3.17.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_hud_font(id: string, font: string, player?: number): boolean;

  /**
   * The image is a name from your mod.json "images" list, a path inside your mod folder, or "game:" and a path to one of Barony's own pictures ("game:images/ui/HUD/..."), which is read where it is so your mod never ships a copy ("game:" is new in 3.16.0). A PERSISTENT picture in the script HUD: a portrait, a custom gauge, a marker. Stays until sam_hud_clear(id) or the mod unloads, unlike the overlay. The parts of the HUD are drawn in the alphabetical order of their ids, texts and bars included, so name what lies behind "1_frame" and what lies on it "2_fill". w/h of 0 means the picture's own pixel size. The colour is MIXED into the art, so white (the default) leaves it untouched and the alpha byte fades it.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_hud_image(id: string, x: number, y: number, w: number, h: number, image: string, color?: number, player?: number): boolean;

  /**
   * Show or update a line of text on screen. Calling again with the same id moves/retitles the existing line rather than stacking a new one.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message. To name a player without a colour, pass nil (null in JS) for the colour.
   */
  function sam_hud_text(id: string, x: number, y: number, text: string, color?: number, player?: number): boolean;

  /**
   * Identify an item the way a scroll does, through the engine's own path, so player.on_item_identified fires (once, on the host) and the owning player's screen updates. Calling it on an already-identified item succeeds quietly. An item on the floor, in a chest or in a shop belongs to nobody and is identified for the player you name; only an item in ANOTHER player's backpack is refused.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_identify_item(player: number, uid: number): boolean;

  /**
   * The EXAGGERATED version of the flash: a colour pop PLUS manga speed lines converging on screen centre PLUS a bright core flare. Pair it with sam_camera_shake and sam_hitstop for a full impact beat. lines is the speed-line count (0 = a plain flash). In JavaScript player, r, g and b are required: a missing colour is refused instead of flashing black.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_impact_frame(player: number, r: number, g: number, b: number, intensity?: number, duration_ms?: number, lines?: number): boolean;

  /**
   * Whether the bag has room. This one is genuinely local-only: the inventory grid exists on the machine drawing it, so asking about a remote player would answer about the wrong bag. It returns nil and logs why rather than lying.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Answers only for a player on this machine, because it reads that machine's inventory grid: nil for anyone else, on the host too.
   */
  function sam_inventory_has_space(player: number): boolean | undefined;

  /**
   * Check whether a BOUND action is held. Reads Barony's own binding, so it follows whatever the player rebound it to (and works with mouse buttons, which raw keys can't see).
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. On the host it works for every player: a joiner's game reports its buttons (false for a player whose game does not run S.A.M).
   */
  function sam_is_action_held(player: number, action: string): boolean | undefined;

  /**
   * The armour counterpart of sam_is_better_weapon, covering shields, helmets, breastplates, cloaks, boots, gloves and masks. Omit the second item to ask whether it is worth wearing at all, which is only ever true for something that actually goes in one of those slots.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns nil, not false, when either uid names no item this machine can see, including a second uid that was given but names nothing, so it never silently compares against nothing.
   */
  function sam_is_better_armor(uid_new: number, uid_current?: number): boolean | undefined;

  /**
   * The same comparison monsters use when deciding what to pick up. Omit the second item to ask whether it is worth taking at all, which is only ever true for an actual weapon.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. Returns nil, not false, when either uid names no item this machine can see, including a second uid that was given but names nothing, so it never silently compares against nothing.
   */
  function sam_is_better_weapon(uid_new: number, uid_current?: number): boolean | undefined;

  /**
   * Is this player that class? Takes a custom class's "namespace:class" id, its display name, or a vanilla class like "barbarian", in any case. Class scripts hear every player's events, so start an ability with it: if not sam_is_class(event.player, "mymod:knight") then return end (new in 3.17.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_is_class(player: number, class_: string): boolean;

  /**
   * Whether a script has made this entity immune to damage with sam_set_damage_immune.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). The immunity set exists only on the host, so a client's call returns nil rather than a confident false.
   */
  function sam_is_damage_immune(uid: number): boolean | undefined;

  /**
   * Whether this floor is one of the unlit ones.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_is_dark_level(): boolean;

  /**
   * Whether the player is actually blocking right now: the real engine state, not just the Defend button being down.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_defending(player: number): boolean | undefined;

  /**
   * Would these two fight? The engine's own allegiance answer, so charm, race and faction are all accounted for.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_enemy(uid_a: number, uid_b: number): boolean | undefined;

  /**
   * The other side of sam_is_enemy: allies, followers and charmed creatures.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_friend(uid_a: number, uid_b: number): boolean | undefined;

  /**
   * Whether a dead player is walking around as a ghost. Worth checking before granting items or applying effects, since a ghost is not an ordinary player.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_ghost(player: number): boolean | undefined;

  /**
   * Whether this machine is the host. Functions of kind host warn once on a client; check this first to skip a whole block of host work.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_is_host(): boolean;

  /**
   * Ask before wasting a cast, which is impossible in vanilla.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_immune(uid: number, effect: string): boolean | undefined;

  /**
   * Whether a run is actually in progress. Worth checking at the top of a timer callback, which can otherwise fire while nobody is playing.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_is_in_game(): boolean;

  /**
   * Whether this specific item is currently equipped, as opposed to merely being in the bag. A spare identical ring in the bag does not count.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host it answers for a remote player's items too, from the copy their game reports. It returns nil when the uid names no item this machine can see, and it is true only for the exact item being worn, so a spare identical ring does not read as equipped. It agrees with the equipped flag in sam_get_inventory.
   */
  function sam_is_item_equipped(player: number, uid: number): boolean | undefined;

  /**
   * Check whether a RAW key is currently held. Takes any key name the game itself uses, so what sam_get_action_binding hands back works here: single letters and digits, F1 to F12, and the spelled-out keys such as "Space", "Return", "Escape" and "Left Shift". A MOUSE binding has no key behind it and cannot be answered here; it says so in the log rather than returning false forever. Ignores the player's keybinds: prefer sam_is_action_held, which follows them and handles every binding kind.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Left out, player is the player the current event is about, else this machine's own. On the host, a player on another machine reads the keys their game reported: A-Z, 0-9 and F1-F12 only, and false for a player whose game does not run S.A.M.
   */
  function sam_is_key_held(key_name: string, player?: number): boolean | undefined;

  /**
   * Whether the game is mid-level-change. Entities are being destroyed and rebuilt during this, so it is the wrong moment to touch uids you were holding.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_is_loading(): boolean;

  /**
   * The engine's own test, so it agrees with what the game counts as melee for skill and damage purposes.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. On the host this answers for every player's items, including the uids sam_get_inventory hands back for a remote player. When the uid names nothing this machine can see it returns nil rather than false, and a warning names the function once.
   */
  function sam_is_melee_weapon(uid: number): boolean | undefined;

  /**
   * Is a given mod namespace loaded? The cheap form of sam_get_mods.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_is_mod_loaded(namespace: string): boolean;

  /**
   * Whether a player's parry window is currently open. The engine consumes this in melee resolution to produce parried damage; nothing exposed it before.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_parrying(player: number): boolean | undefined;

  /**
   * Whether the player has the game paused. Each machine has its own answer in multiplayer, where the world keeps running for everyone else.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_is_paused(): boolean;

  /**
   * The same judgement the game's own AI uses when deciding whether to throw a potion at you rather than drink it.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. On the host this answers for every player's items, including the uids sam_get_inventory hands back for a remote player. When the uid names nothing this machine can see it returns nil rather than false, and a warning names the function once.
   */
  function sam_is_potion_bad(uid: number): boolean | undefined;

  /**
   * Takes a TYPE, so it answers for an item you have not spawned.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_is_ranged_weapon(item_type: number): boolean;

  /**
   * Covers everything worn in the shield hand, not only shields: lanterns, torches, quivers, spellbooks and crystal shards all count, as does any custom item your mod marks for the shield slot.
   *
   * Multiplayer: read. Answers for the items this machine can see. On the host that includes every player's: a remote player's items (the uids sam_get_inventory gives the host) are read from the copy their game reports. A client sees only its own. On the host this answers for every player's items, including the uids sam_get_inventory hands back for a remote player. When the uid names nothing this machine can see it returns nil rather than false, and a warning names the function once.
   */
  function sam_is_shield(uid: number): boolean | undefined;

  /**
   * Is this a sane place to put something: in bounds, not inside a wall, not lava. Check before spawning instead of dropping a monster into rock.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_is_spawnable(x: number, y: number): boolean;

  /**
   * The stricter ghost test: a spirit ghost specifically, rather than any ghost state.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_is_spirit_ghost(player: number): boolean | undefined;

  /**
   * Whether the map's rules allow digging here: it returns false for water and lava, the Hell and fortress edges, and any tile marked no-dig. It does NOT check that there is a wall to dig, so it is true on ordinary open floor too. Pair it with sam_get_tile if you need something solid to be there. Out-of-bounds coordinates return false rather than reading past the map.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_is_tile_diggable(x: number, y: number): boolean;

  /**
   * Whether an entity is visible. The counterpart to sam_set_visible.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Reads this machine's copy of the entity. On a client it can lag the host, and a flag the host clears without telling clients can stay set there. Read on the host when the answer matters. When a monster's invisibility effect ends, every player now sees it again (while scripts are loaded).
   */
  function sam_is_visible(uid: number): boolean | undefined;

  /**
   * Whether a player has one of the game's own windows open. (new in 3.18.0)
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Left out, player is the player the current event is about, else this machine's own. On the host a joiner's answer is what their game last said, so it lags by the network delay; the ones that never close (hotbar, health, mana, xp, minimap, screen) read false for a joiner. A joiner's own code can only ask about that joiner.
   */
  function sam_is_window_open(window: string, player?: number): boolean | undefined;

  /**
   * The item counterpart of sam_monster_has_trait. Takes a TYPE. Answers for the twelve traits a mod can declare. RANGED, QUIVER, FOCI, INSTRUMENT and THROWN_BALL are also true for the vanilla items the game already puts on those lists. The other seven, UNBREAKABLE included, report only what a mod declared, so every vanilla item answers false for them, a vanilla artifact too. An unknown trait name is refused with the valid list logged rather than silently returning false.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_item_has_trait(item_type: number, trait: string): boolean;

  /**
   * Resolve an item's numeric type id: compare it against event fields like on_block's shield_type to react only to a specific item. Accepts a vanilla name or a custom "namespace:item".
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_item_id(name: string): number | undefined;

  /**
   * Kill a monster by UID (runs its normal death + drops; fires on_monster_died).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_kill_monster(uid: number): boolean;

  /**
   * Level a player up count times (default 1) through the real engine path: attribute rolls, HP/MP gain, the level-up screen and sound, and full client sync. These are the actual benefits, unlike bumping LVL with sam_set_stat. Fires the player.on_level_up hook once per level.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_level_up(player: number, count?: number): boolean;

  /**
   * Can a straight line get from A to B? This is the engine's own trace, so it agrees with what is drawn, unlike plain distance, which sees through solid rock.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_line_of_sight(x1: number, y1: number, x2: number, y2: number, blockedByEntities?: boolean): any;

  /**
   * List the keys sam_save_data has written for your mod, so you can iterate stored state without having to remember every key name. Returns an empty table when nothing has been saved yet.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_list_data_keys(): any;

  /**
   * List every item the game knows about, including items added by mods (those have custom = true). This is what a recipe browser, a shop's stock list or a bestiary of loot is built from. The name it gives you is accepted by sam_grant_item, sam_spawn_item, sam_item_id and the rest, so listing and then granting works; if two items happen to share a displayed name the call refuses and names both rather than guessing.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_list_items(category?: string): any;

  /**
   * List the game's monster types. Note what this does NOT include: a S.A.M custom monster is a variant of a base species rather than a new entry in the engine's table, so it will not appear here as its own row: you will see the species it is built on. The NOTHING sentinel and the engine's reserved padding slots are filtered out. Pair with sam_spawn_monster for an arena mod, or with a panel for a bestiary.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_list_monsters(): any;

  /**
   * The ids sam_play_music and a monster's "music" accept. /sam_music in the console prints the same, plus the vanilla names a replacement can target.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_list_music(): string[];

  /**
   * Everything your mod declared with sam_register_setting and what each one holds now. min and max appear only when declared, step only for a slider, options only for a dropdown. For a debug print or a panel of your own; the game's Settings screen already shows the same rows.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_list_settings(): any;

  /**
   * The ids sam_play_sound accepts. /sam_sounds in the console prints the same; /sam_sounds vanilla <text> searches the game's own.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_list_sounds(): string[];

  /**
   * List the spells a player can actually be given, with their mana cost. Spells the game hides from its own UI are left out, so what you get back is the set that is meaningful to show a player.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_list_spells(): any;

  /**
   * Read back a persisted per-mod value.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_load_data(key: string): any;

  /**
   * Put a link on every empty player slot of the host's lobby, like "+ Add Companion". Pressing it fires lobby.on_slot_action with your namespace as mod, this id as action and the slot. Call it at top level, beside sam_register_action. Registering the same id again changes its label.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Every machine registers it as the mod loads; only the host draws the links, because only the host can claim a slot.
   */
  function sam_lobby_add_slot_action(id: string, label: string): boolean;

  /**
   * Give a slot back: your card goes, the slot unlocks, and it shows what an empty slot shows again, links included.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_lobby_clear_card(slot: number): boolean;

  /**
   * What a lobby slot holds right now: a player (with the name shown for them), a mod's card, nothing (open: no player is there, and the host may claim it while a lobby is open), or nothing that can be used (closed by the player-count setting, or a saved game's lobby). Use it to offer "follows: <player>" choices on a card.
   *
   * Multiplayer: local. Answers for the machine running the script. Per machine: a client knows the cards the host sent it.
   */
  function sam_lobby_get_slot(slot: number): any;

  /**
   * Claim an empty player slot and show your own card in it, or redraw a card you already show there. The slot is locked while you hold it, so nobody can join into it. The host's card has its controls: a cycle row draws < and > (input "prev" / "next"), a buttons row draws its buttons (input "click"), and every press fires lobby.on_card_input with the control's id. Redraw by calling this again with the new card; nothing about the card is kept but what you send.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A S.A.M player in the lobby sees the card read-only and follows every change; a player on a stock game sees a locked slot. (new in 3.16.0) The preview is drawn on every S.A.M machine that has that race and class; one that does not shows the card without a character.
   */
  function sam_lobby_set_card(slot: number, card: any): boolean;

  /**
   * The player index THIS machine controls.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_local_player(): number;

  /**
   * Write a line to sam_log.txt (the only output channel). Also exposed as sam.log(msg) in Lua.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_log(msg: string): void;

  /**
   * Turn one entity to face another. This is the one a turret wants: it does the trigonometry so you do not have to. Because your behaviour owns the entity, the engine has no opinion about which way it points; you do. Refuses to turn a PLAYER: their facing belongs to whoever is holding the mouse, and a script fighting their input every frame would feel broken.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A spawned entity turns smoothly on every player's screen; a pinned prop turns for S.A.M players.
   */
  function sam_look_at(uid: number, target_uid: number): boolean;

  /**
   * Make a monster a real follower of a player, the way the Scroll of Summon does: it fights on the player's side, stops hunting them, shows on the ally panel and follows their orders. leader is a player index (0 to 3), or the uid of a player's entity. Refused (false, with a line in sam_log.txt) when the monster is a boss (a mod monster flagged as a boss counts), a shopkeeper or other trader, a mimic, a hologram, a bat, a tinkering construct (a mod monster flagged as one counts), an Inner Demon or a summoned ally (the same creatures the Dominate spell refuses); when it already has a living leader (it is never taken from one, not even from the same player); or when the player already leads as many followers as their Leadership allows: 4 below Leadership 60, 6 from 60, 8 from 80, the same cap as recruiting by hand (tinkering bots do not count). A monster that is dying, or a uid that names no entity, is refused without a log line. The Scroll of Summon ignores that cap, this does not, so a spell that summons several should check the result and call sam_remove_entity on any monster that was refused, which is otherwise still a wild one. The call itself gives no Leadership experience and records no recruit in the Compendium (the Scroll of Summon does); after that it is an ordinary follower, so when it kills something its leader earns Leadership experience and the Compendium kill credit.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only. For a player on another machine the engine sends that machine its own recruit packet (the one the Scroll of Summon uses) and the follower's ally-panel stats; nothing new goes to a stock client.
   */
  function sam_make_follower(leader: number, uid: number): boolean;

  /**
   * Show a line in a player's in-game message log.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A line sent to a player on another machine is shown with one leading space, so that player's game can never mistake it for one of Barony's own messages that it acts on.
   */
  function sam_message(player: number, text: string): boolean;

  /**
   * Change a creature's mana by a relative amount. Negative takes it away.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_mod_mp(entity_uid: number, amount: number): number | undefined;

  /**
   * Rewrite incoming damage (clamped to >= 0). ONLY valid inside an on_before_damage callback.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_modify_damage(player: number, new_value: number): void;

  /**
   * Rewrite the damage a MONSTER is about to take. Only valid inside an on_before_monster_damage callback. No subject argument: only one monster is ever mid-dispatch.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_modify_monster_damage(newValue: number): boolean;

  /**
   * Rewrite the number the engine is about to use, from inside any hook that offers one (player.on_xp_gained today, and every future modifiable hook; player.on_gold_collected offers no value to rewrite). Only valid inside such a callback: the error names the hook you ARE inside, so a wrong-place call says something useful.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_modify_value(newValue: number): boolean;

  /**
   * Make a monster swing immediately, using whatever attack pose its current weapon calls for.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_attack(uid: number): boolean;

  /**
   * Asks whether an ally may wear an item in a slot, and changes nothing. The checks run in the order the reasons are listed: the creature must be a monster that follows a player, the slot must exist, the item must exist, it must belong in that slot, the ally's body must allow it (a kobold wears no helmet, an insectoid no gloves), the item in the slot must not be cursed, and last item.on_before_monster_equip gives mods the final say. An item given as a number is read as the uid of an item in the ally's pockets or in a player's backpack when there is one, and as an item type otherwise.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_can_equip(uid: number, item: number, slot: string): any;

  /**
   * Whether a creature's AI knows how to use a kind of item. Only five species have that behaviour at all: goblins, humans, goatmen, automatons and shadows. Everything else answers false, including custom races, even though sam_monster_equip will happily put the item in their hand. It runs on the host, because it reads the monster's stats.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_monster_can_wield(uid: number, item_type: number): boolean | undefined;

  /**
   * Make a monster (or a companion) cast a spell along its own facing. Free cast, host-only. With at (new in 3.19.0) it casts at a creature ({ uid }) or a tile ({ x, y }), as a player aims, without turning its body. Spells that need a target or a place (a touch spell, a wall, an area, a summon) need it: without it they do little or nothing.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_monster_cast_spell(uid: number, spell: string, at?: any): number | undefined;

  /**
   * Send a monster into a straight-line charge for N ticks (50 = 1 second, default 50, max 500). Aims at its target if it has line of sight, otherwise charges along its current facing. A creature that is asleep or paralysed stays where it is.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_charge(uid: number, ticks?: number): boolean;

  /**
   * Make a creature hold its shield up for that many ticks (50 to a second), in a fight or before one, with all a raised shield does for it. 0 lowers it. A new call replaces the time that is left. (new in 3.19.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_defend(uid: number, ticks: number): boolean;

  /**
   * Put an item into a monster's equipment slot. Resolves a custom "ns:item" first and falls back to a vanilla item name. An unknown slot is refused and the valid list is logged. The last three arguments are the same three sam_grant_item takes, so a monster can be given a cursed, a broken or a stacked item.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_equip(uid: number, slot: string, item: string, beatitude?: number, status?: number, count?: number): boolean;

  /**
   * Puts an item from an ally's pockets on it. It runs the checks sam_monster_can_equip runs, then moves the SAME item (its uid stays) into the slot; what was worn there goes back to the pockets, never to the floor. Nothing is lost on a refusal.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_equip_item(uid: number, slot: string, item_uid: number): any;

  /**
   * Turn a monster to look at a tile. Aims at the tile centre. Pair it with sam_monster_charge to aim a charge.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_face(uid: number, tileX: number, tileY: number): boolean;

  /**
   * What a monster carries in its pockets and what it wears, with the uid of each item. An item a slot points to is listed under worn only, and its equipped is true. Unlike sam_get_container_items it tells worn gear from pocket gear, and the uids work with the other ally item functions.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_get_inventory(uid: number): any;

  /**
   * The monster counterpart of sam_has_effect, for example to react when a monster you just hit is POISONED. Pass a monster UID (from a monster event or sam_get_nearby_entities).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_monster_has_effect(uid: number, effect: string): boolean | undefined;

  /**
   * Reads back what the mod declared in JSON. Without this a mod can SAY a monster is undead and the engine agrees, but the mod's own script cannot ask, so a "bonus vs undead" rule had no way to test for undead. False for every vanilla monster, so it is a no-op without a mod.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_monster_has_trait(uid: number, trait: string): boolean | undefined;

  /**
   * Marks an item in an ally's pockets as only carried, or takes the mark off. Barony's own creatures leave a kept item alone: an automaton does not melt it, a goatman does not throw it, and nobody takes it in hand or casts from it. The pocket rows of sam_monster_get_inventory say keep, so a mod can leave it alone too. The mark is the item's: it stays across floor changes and is saved with the game, a whole stack keeps it when it goes to another ally, and putting the item on or taking it back clears it. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_keep_item(uid: number, item_uid: number, keep: boolean): any;

  /**
   * Locks or unlocks an ally's slot. Barony's ally AI picks up gear it rates higher and throws what it wore on the floor; it does not do that with what a locked slot holds, the same rule it applies to cursed gear and to an item a player handed over by hand (a player's own pickup order through Barony's follower menu still overrides it, and creatures that change weapons in a fight, such as goatmen and insectoids, still do). The lock belongs to the slot: it stays across floor changes (run in game) and is meant to survive a save and load (read in the code, not yet run in game), an item put on with sam_monster_equip_item into a locked slot is kept too, and an item that leaves the slot comes out unlocked. Emptying the slot drops the lock, and an empty slot cannot be locked. The worn rows of sam_monster_get_inventory say locked for a locked slot. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_lock_slot(uid: number, slot: string, locked: boolean): any;

  /**
   * Make a creature parry with the weapon in its hand, as a player does with a rapier or a claymore: for 35 ticks (0.7 seconds) the weapon counts as armour in place of its shield, and a rapier strikes back at whoever hits it. (new in 3.19.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_parry(uid: number): boolean;

  /**
   * Path a monster to a tile using the engine's real pathfinder, then put it in the hunt state so it walks there. Tile coordinates, matching sam_get_position. Returns false when the destination is unreachable.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_path_to(uid: number, tileX: number, tileY: number): boolean;

  /**
   * A monster throws one tinkering gadget from its pockets: a bomb, a decoy, a bot, or a mod item with the trait tinker_throwable. With at it throws just hard enough to land there; without, straight ahead. What an ally throws belongs to the player it follows, as if they had thrown it: a bot joins that player and counts against the number of bots they can control (those that have landed). A bomb stays the monster's own, so its friends do not set it off. (new in 3.19.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_throw_item(uid: number, item_uid: number, at?: any): any;

  /**
   * Empty one of a monster's equipment slots. Pairs with sam_monster_equip for disarm effects and for swapping a creature's loadout mid-fight.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_monster_unequip(uid: number, slot: string): boolean;

  /**
   * Takes what an ally wears in a slot back into its pockets (the same item, the same uid). A cursed item will not come off, and a full set of pockets keeps it on. Barony counts an ally's pockets as full at 9 items (5 for an automaton), the numbers its own pick-up code uses, and refuses one more once the list holds one beyond that.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_unequip_to_inventory(uid: number, slot: string): any;

  /**
   * A monster drinks one potion from its pockets, any monster, ally or not. The engine's own potion code runs with the monster as the drinker, so the effect and the sound are the ones a player gets; one is used up and the rest of the stack stays. Bad potions work too: what to drink is the mod's choice. It also reads four scrolls on what it wears in slot, with the result a player gets: SCROLL_REPAIR, SCROLL_REMOVECURSE, SCROLL_ENCHANTARMOR and SCROLL_ENCHANTWEAPON (the last also on knuckles and spiked gauntlets). (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_monster_use_item(uid: number, item_uid: number, slot?: string): any;

  /**
   * Moves an item from one ally's pockets to another's. Both must follow the same player. It is done when the call returns, with no ticket and no event. A whole stack is the same item: it keeps its uid and its keep mark. A part of a stack becomes a new item without the mark. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_move_ally_item(uid: number, to_uid: number, item_uid: number, count?: number): any;

  /**
   * Nudge an entity by a relative distance, sliding along whatever it runs into rather than stopping dead or passing through. The answer is the distance it MANAGED, so 0 means something is right there and 0.3 out of a requested 2 means it hit a corner: a plain true or false would have hidden the difference. Distances are in tiles, like every other spatial call here, and a long move is walked in short steps so it cannot skip over a wall: the engine's collision test only looks at where you land, not at the path, so a single two-tile step used to step clean over a one-tile wall and report the whole distance as clear. A ground item or gold bag is woken, so it settles exactly like a dropped item (drops to the floor, falls into a pit, floats on water), in singleplayer too. Use sam_set_position to teleport, or sam_apply_force to shove.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). On a connected player it really moves them: their own machine applies the move through its own collision, and the returned distance is what the host computed. A player whose game does not run S.A.M is corrected with the engine's own position packet, which can occasionally be lost. A ground item or gold bag moves for every player. Moving a prop Barony never updates on a client (a gate, a torch) reaches players who run S.A.M; a player without S.A.M keeps seeing the old spot, and the log says so once.
   */
  function sam_move_entity(uid: number, dx: number, dy: number): number | undefined;

  /**
   * Give a scripted kill a proper death message and credit the killer. sam_kill_monster just sets health to 0, so today a scripted kill produces the generic message and nobody gets credit.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_obituary(killer_uid: number, victim_uid: number, from_spell?: boolean): boolean;

  /**
   * Open one of the game's own windows for a player, or close them all. A window that is already open stays open. (new in 3.18.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_open_window(window?: string, player?: number): boolean;

  /**
   * The character screen's own rule for this machine: DLC ownership, and the race unlocks that gate some classes. A S.A.M custom class carries no gate of its own, so it is always allowed; a S.A.M custom race carries none either, but the vanilla class it is paired with still does, as on the character screen.
   *
   * Multiplayer: local. Answers for the machine running the script. Per machine, like the character screen: it reads this machine's own DLC, so the host's answer is about the host.
   */
  function sam_party_choice_allowed(race: string, class_: string): boolean | undefined;

  /**
   * The classes and races this game can give a party member, vanilla first and then every S.A.M custom class and race that is loaded, with the id sam_party_spawn takes, the name to show, and the engine's number. Fetch it once (a lobby is a good time) rather than every frame.
   *
   * Multiplayer: local. Answers for the machine running the script. Per machine: a class from a DLC this machine does not own is still listed; ask sam_party_choice_allowed.
   */
  function sam_party_choices(): any;

  /**
   * The party members who died with respawn on and will rejoin beside their leaders when the party reaches the next floor. One that has nowhere to stand there waits another floor.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript).
   */
  function sam_party_fallen(): any;

  /**
   * Everything about one party member: class and race as the ids sam_party_spawn takes (and their numbers), the player it follows (still that player while they are down; -1 only for a member that has lost its leader entirely), the tag you gave it, the mod that made it, and its options. order is what its player last told it: follow, wait or move. ordered_target is the creature its player told it to attack, while that is still its target, else 0.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_party_get_info(uid: number): any;

  /**
   * Whether a creature is a party member. Cheap: one integer test on its stats.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript.
   */
  function sam_party_is_member(uid: number): boolean | undefined;

  /**
   * Every living party member on the current floor, whichever mod made it. Filter on mod or tag for your own.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript).
   */
  function sam_party_list(): any;

  /**
   * A name from the game's own player-name lists, the ones the character screen's random button draws from.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_party_random_name(sex?: string): string;

  /**
   * How many party members the next run counts as players when it builds floors: monster numbers, the hunger rate and the Devil's shadows follow it, exactly as they follow connected players. Set it in the lobby (the host reads it when the run starts, and again for a restart in place); it goes back to 0 every time a lobby opens. The connected players plus the count are capped at 4.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The host decides at the start of the run and the number travels with the game's own start packet, so every S.A.M machine builds the same floors.
   */
  function sam_party_set_difficulty_count(count: number): boolean;

  /**
   * Change a party member's options after it exists. Only the keys you give change. Turning respawn off makes its next death final; turning wait_at_exit off lets the party leave without it; turning carry_on on or off changes whether the run can go on while it stands.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_party_set_options(uid: number, options: any): boolean;

  /**
   * Make a party member beside a player. It starts from the same baseline stats a player does and takes its class's stats (a S.A.M custom class's through the same hook a player's go through) and its class's starting kit, equipped where a player would wear it. It levels up through the class's growth rather than a monster's roll, is left out of its leader's follower count when the leader recruits with Leadership (a jewel recruit still counts it), stays on the players' side when its leader dies, and crosses floors as a follower does. With wait_at_exit, every exit waits for it (party.on_waiting_at_exit); with respawn, it comes back beside its leader on the next floor after it dies (party.on_member_died). party.on_member_spawned fires once it exists. With carry_on (off unless you ask), the run does not end when every player is down while this member stands: the fallen wait as ghosts, the member takes the party to the next exit, and the run ends when no carry_on member is left standing. Online that needs S.A.M on every machine; with a player on a stock game the run ends with the last player, as in vanilla. A monster's Charm or a player's Dominate cannot take a party member away from its party.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Party members are monsters, so every machine sees them the way it sees any ally the host spawned.
   */
  function sam_party_spawn(leader: number, spec: any): number | undefined;

  /**
   * Override a class's STARTING stats/skills (patch = { STR, DEX, ..., MAXHP, skills = {...} }). Reverts on unload. Tables are read the same way in Lua and JavaScript: keys are case-insensitive, number fields take only numbers and text fields only strings.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table. A patch left over from an earlier singleplayer game can still shape a client's FIRST character in a co-op run, because that character is built before the host's table arrives: patch classes when your mod loads, or reload mods before hosting.
   */
  function sam_patch_class(class_: any, patch: any): boolean;

  /**
   * Override an item type's base fields live: { weight, value/gold_value, level, category, slot, tooltip, name/name_identified, name_unidentified, attributes = {...} }. An unrecognised category or slot name is refused rather than being read as WEAPON or NO_EQUIP, which are real values that would have applied silently. The whole patch is checked before any of it is written, so a false really does mean the item is untouched. Tables are read the same way in Lua and JavaScript: keys and category and slot names are matched without regard to case, number fields take only numbers and text fields only strings, and value beats gold_value and name_identified beats name.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_patch_item(item: any, patch: any): boolean;

  /**
   * Override a monster type's base stats (e.g. { HP, MAXHP, STR }) for future spawns; also zero RANDOM_* for exact values.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_patch_monster(monster: any, patch: any): boolean;

  /**
   * Ask a player to choose one of their own items. Their inventory opens with your words over it, what does not fit is greyed out, and their next click on an item is the answer: player.on_item_picked. A right-click, or closing the inventory, answers with item_uid 0. (new in 3.18.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_pick_item(id: string, options?: any, player?: number): boolean;

  /**
   * Take over the music for every player -- a boss fight, a cutscene, a victory sting. track is a file in your mod's music/ folder: "boss" from your own scripts, or "mymod:boss". It plays until sam_stop_music(), or until the floor changes unless persist is true. "game:" and a name plays one of Barony's own tracks: game:herxboss, game:minotaur, game:devil, game:shop, game:mines_combat (new in 3.20.0); /sam_music vanilla in the console lists them all.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player hears it, including a player who joins while it plays, and it is dropped when a game ends or a new one starts. "Until the floor changes" really means the floor; it used to last until the area name changed.
   */
  function sam_play_music(track: string, fade_seconds?: number, loop?: boolean, persist?: boolean): boolean;

  /**
   * Play a sound for every player. sound_id is a vanilla numeric index OR one of your mod's sounds: a file sounds/boom.ogg is "mymod:boom", or just "boom" from your own scripts. vol 0-255 (default 128).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Plays once per computer, however many splitscreen players share it. A mod sound reaches the other players by NAME, so everyone hears the same sound whatever order their mods loaded in; a player without the mod hears nothing for it. A client's call is refused with one log line, so an event that fires on every machine never plays it twice and needs no sam_is_host() guard.
   */
  function sam_play_sound(sound_id: number | string, vol?: number): boolean;

  /**
   * Positional audio: it attenuates with distance and pans, so a trap firing across the level is quiet, and in co-op each player hears it from where THEY are.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player hears it from where they stand, and a mod sound goes by name. A client's call is refused with one log line, so an event that fires on every machine never plays it twice.
   */
  function sam_play_sound_at(sound: number | string, tileX: number, tileY: number, volume?: number): boolean;

  /**
   * The same, at an entity's position -- and if that entity is a monster or wears an item with its own "sounds" map, that map applies.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player hears it. A sound map's sound reaches a player without the mod as the game sound it replaces. A client's call is refused with one log line.
   */
  function sam_play_sound_entity(sound: number | string, uid: number, volume?: number): boolean;

  /**
   * How many players are actually connected right now.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Correct on every machine after a player times out or is kicked with /kick (while a mod is loaded).
   */
  function sam_player_count(): number;

  /**
   * Check whether a player already knows a spell (vanilla or custom).
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). On the host, a player on another machine is answered from a copy their own game sends a moment after joining and whenever it changes (at most five times a second). nil means this machine cannot see that player's things: the host before their game has reported, or a player whose game does not run S.A.M. That 'not reported yet' moment comes at the start of EVERY run, not only after a join: the host drops the last character's copy when a new run starts and that player's game sends the new one a moment later, so read another player's backpack or spells from a timer or a later event, never from game.on_game_start. A removal is no more visible than any other change until that next report, so never write 'if they still have it, give the reward' without a flag of your own.
   */
  function sam_player_knows_spell(player: number, spell: string): boolean | undefined;

  /**
   * Power a mechanism on or off, as a switch wired to it would.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_power_entity(uid: number, on: boolean): boolean;

  /**
   * Tap one of the game's own actions for a player: it is held for ticks game ticks (50 to a second), counted from the frame the game first sees it, then let go by itself. Use it for a single Use, Attack or Quick Turn. The same actions as sam_hold_input. Calling it again for the same action restarts the tap.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input.
   */
  function sam_press_input(player: number, action: string, ticks?: number): boolean;

  /**
   * Work out what one creature's melee swing would do to another, dealing nothing. Built from the same three terms the real melee path combines: attack, the target's AC effectiveness, and its AC.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_preview_damage(attacker_uid: number, target_uid: number): number | undefined;

  /**
   * Let a carried creature go. It drops to the floor where it is held, or to the nearest free spot, and is itself again a moment later. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_put_down_creature(uid: number): boolean;

  /**
   * Deterministic random drawn from a named stream owned by your mod. The same run seed, the same stream and the same order of calls give the same number, which ordinary random() cannot promise.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.
   */
  function sam_random(stream: string, min: number, max: number): number;

  /**
   * Rolls a percentage chance. 0 or less is always false and 100 or more is always true, so you never have to clamp. Drawn from one of your mod's named streams, so the same run and the same call order give the same rolls.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.
   */
  function sam_random_chance(stream: string, percent: number): any;

  /**
   * A deterministic fraction from one of your mod's named streams. The same run, the same stream and the same call order give the same number.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.
   */
  function sam_random_float(stream: string): number;

  /**
   * Picks one entry at random, deterministically. Note that Lua lists start at 1 and JavaScript arrays start at 0; each version follows its own language, so the same list gives the same element in both.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.
   */
  function sam_random_from_list(stream: string, list: any): any;

  /**
   * Picks a key with probability proportional to its weight, for loot tables and spawn tables. Weights need not add up to anything in particular, and a weight of zero or less can never come up. Number keys count by their text in Lua and JavaScript alike ({[1]=5} and {1:5} both mean the key "1"), and the key comes back as a string.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.
   */
  function sam_random_weighted(stream: string, weights: any): any;

  /**
   * Give your mod its own rebindable row in Settings > Controls > Bindings, under your mod's name. The action's full name is "<namespace>:<id>": that is what on_action_pressed / on_action_released carry in action, and what sam_is_action_held and sam_get_action_binding take. id is letters, digits, '_', '-' and '.'. default_key is the name the Bindings page shows for a key: a letter or digit ("F", "3"), "F1".."F12", "Keypad 0".."Keypad 9" (NOT "KP0"), "Space", "Return", "Tab", "Left Shift", "Left Ctrl", "Left Alt", "Escape", "Backspace", "Up"/"Down"/"Left"/"Right", "Home", "End", "Page Up"/"Page Down", "Insert", "Delete", a punctuation key as its character, "Mouse1".."Mouse15", "MouseWheelUp", "MouseWheelDown", or "[unbound]". default_pad is a controller input without the seat prefix: "ButtonA/B/X/Y" (or just "Y"), "ButtonBack", "ButtonStart", "ButtonLeftBumper", "ButtonRightBumper", "ButtonLeftStick", "ButtonRightStick", "LeftTrigger", "RightTrigger", "DpadX+/X-/Y+/Y-", "StickLeftX+".."StickRightY-", or "[unbound]" (the default). They are DEFAULTS: whatever the player already has bound to this action in config.json wins, survives a restart and survives the mod being unloaded, and Restore Defaults puts your default back. Call it at top level: the registry is rebuilt on every load, registering the same id again is a no-op that refreshes the label, and a row registered from an event only exists from that moment.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_register_action(id: string, label: string, default_key: string, default_pad?: string): boolean;

  /**
   * Give a name to a function that will BE an entity's brain. Barony runs every entity through a function pointer once per frame; this puts yours behind one. Your function is called with the entity's uid, once per frame, for every entity you spawned with that behaviour, and everything else in this reference is available inside it, so it can look around, move, shoot, damage, or open a window. Nothing about what it does comes from a list. Register at the top of your script rather than inside a handler, so the name exists before you spawn anything with it. Registering the same name twice replaces the function, and entities already in the world follow the new code. Behaviours are dropped when mods reload.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_register_behavior(name: string, fn: (...args: any[]) => any): boolean;

  /**
   * Declare a namespaced custom hook. Name must contain a colon ("namespace:hook_name").
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_register_hook(name: string): void;

  /**
   * Give your mod its own row in Settings > General, in a MOD SETTINGS section under your mod's name, in both the main menu and the pause menu. A slider needs min and max and takes an optional step (values are snapped to it); a toggle takes a boolean default; a dropdown needs options and defaults to the first one; a number takes an optional min and max; a text holds up to 31 characters and may leave the default out (empty). The default must fit the declaration. The value in force is what the player confirmed in Settings, else what your mod's own settings file holds from an earlier run, else the default: it is read from the file the first time each id is registered per load, so a value survives a restart and survives the mod being unloaded, and it is never in config.json. Call it at top level, next to sam_register_action; registering the same id again refreshes the declaration and keeps the current value when the new declaration still accepts it.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_register_setting(id: string, spec: any): boolean;

  /**
   * Let go of an action a script holds for a player, or of every action the scripts hold for that player when action is left out. It never touches the player's own keys.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input.
   */
  function sam_release_input(player: number, action?: string): boolean;

  /**
   * Remove a class passive effect previously added.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_remove_class_passive(class_: any, effect: any): boolean;

  /**
   * Clear a status effect from a player.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_remove_effect(player: number, effect: string): boolean;

  /**
   * Remove a non-player world entity by uid: a sam_spawn_portal marker, a spawned monster, a companion, a ground item, etc. Refuses players (use the normal death/teleport paths for those). Frees any light the entity owned, and closes the chest UI first if it is a chest somebody has open. A follower is also taken off its leader's follower list and ally HUD, on the leader's own machine too. The removal is QUEUED and happens on the next frame, so the uid still resolves for the rest of the current event. That is deliberate: your handler was called from inside the engine, which is still holding a pointer to that entity, so freeing it immediately corrupted memory.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Removing a follower also takes it out of its leader's follower list and ally HUD, on the leader's own machine too.
   */
  function sam_remove_entity(uid: number): boolean;

  /**
   * Remove a whole item stack from a player's inventory by its uid (from sam_get_inventory). Refuses an equipped item; unequip it first. The removal is queued and happens at the end of the tick, so it is safe inside an item event.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by item_uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_remove_item(item_uid: number): boolean;

  /**
   * Take an item out of a chest, a mimic, a creature's pockets or a shop's stock: by the item's own uid, or by type (the first stack of that type). count takes that many from the stack; 0 or omitted removes it.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only; see sam_add_item_to_container.
   */
  function sam_remove_item_from_container(uid: number, item: any, count?: number): boolean;

  /**
   * Clear a status effect from a monster by UID: the monster counterpart of sam_remove_effect.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_remove_monster_effect(uid: number, effect: string): boolean;

  /**
   * The monster twin of sam_remove_stat_modifier.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_remove_monster_stat_modifier(uid: number, id: string): number;

  /**
   * Un-learn a spell. Also takes the spell's item out of the backpack and hotbar (and a vanilla spell's shapeshift twin), and drops it from the selected, hotbar-alternate and quick-cast slots. It happens at the end of the tick, so removing a spell inside a cast or item handler is safe. Until then sam_player_knows_spell still answers true, and a sam_grant_spell of the same spell CANCELS the queued removal -- so "remove the vanilla spell, then grant my own version of it" in one handler leaves the player with the spell rather than with neither. The counterpart to sam_grant_spell.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Carried to the player's own machine. Works for every player whose game runs S.A.M; a player without S.A.M is refused with a warning.
   */
  function sam_remove_spell(player: number, spell: string): boolean;

  /**
   * Take back everything your mod contributed under one id, across every stat, leaving other mods' contributions alone.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_remove_stat_modifier(player: number, id: string): number;

  /**
   * Hand the camera back to the engine. Call it when your mod unloads, or the player keeps your camera.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_reset_camera(player: number): boolean;

  /**
   * Bring a dead player back with half their health, at a tile you name or at their ghost's own position.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Revives any player in co-op whose game runs S.A.M; a player without S.A.M is refused with a warning, because only their own machine can take their ghost down. The gear the death dropped or bagged is removed from the revived player, so nothing is duplicated.
   */
  function sam_revive_player(player: number, x?: number, y?: number): boolean;

  /**
   * One roll of the engine's own loot curve, exactly as a chest or a shop makes it: the level window, the loot tables, world.on_before_loot_roll, the spellbook re-draw, world.on_loot_rolled. Use it for your own drops instead of re-implementing the curve. The context (default "other") is what the tables and the events see.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Draws happen on the host only and are not synchronized between machines: roll on the host and send the result with sam_send_packet if a client needs it.
   */
  function sam_roll_loot(category: string, min_level: number, max_level: number, context?: string): number | undefined;

  /**
   * Persist a value (number/string/bool/table) for the calling mod under savegames/sam_mod_data/<ns>/.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_save_data(key: string, value: any): boolean;

  /**
   * Flash a player's whole screen in an RGB colour that fades to nothing: the anime "impact frame". intensity 0..1 is the peak opacity. Drawn on the machine the player lives on. In JavaScript player, r, g and b are required: a missing colour is refused instead of flashing black.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_screen_flash(player: number, r: number, g: number, b: number, intensity?: number, duration_ms?: number): boolean;

  /**
   * Send a mod-defined message to another machine. Barony's packet ids are a fixed table, so before this a co-op mod had no way to tell the other side anything at all. On a client the target is ignored and the packet always goes to the host. The other side receives an "on_packet" event with .from, .tag and .payload. The tag is 1 to 32 characters and the payload at most 400 bytes: one datagram, so split bulk data into several packets.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Works only once the game has started: in the lobby it is refused with a warning, and in singleplayer it returns false. A packet that gets lost on a bad connection is sent again, and they arrive in the order they were sent (new in 3.18.0; up to 3.17.0 a packet could get lost there, or two change places). A payload may contain zero bytes: Lua handlers receive the exact bytes, JavaScript handlers receive text (invalid UTF-8 is replaced), so send text or JSON from mods meant for both runtimes. The host ignores a packet that claims to come from slot 0 or from an empty slot. This is how a client's own script (in on_packet) tells the host something.
   */
  function sam_send_packet(target: number, tag: string, payload: string): boolean;

  /**
   * The least light this player sees by. Dark places get at least this colour, and torches and spells still light up above it: 0x182038FF makes a cold blue night in which nothing is pitch black. It is only a picture: monsters see the player exactly as well as before. (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_ambient_light(player: number, color?: number): boolean;

  /**
   * How fast a player swings: 1.3 is 30% faster, 0.5 half as fast. The whole swing changes, its wind-up and its recovery, for every melee weapon, bare hands, staves and thrown things. Bows, slings and crossbows draw and reload that much faster. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player's own machine makes their swing, so it is sent there. A player whose game does not run S.A.M swings at the normal speed.
   */
  function sam_set_attack_speed(player: number, mult: number): boolean;

  /**
   * Give a player more room: rows of 5 slots under the normal backpack. The Backpack cloak's 2 rows come on top, 5 in all. The rows are kept in the savegame. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player whose game does not run S.A.M keeps the normal bag.
   */
  function sam_set_backpack_rows(player: number, rows: number): boolean;

  /**
   * Draw a creature or a player larger or smaller, with everything it wears and holds, growing from the floor under its feet. Call it again to grow a little at a time. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the size, including one who joins later; a stock game sees the usual one.
   */
  function sam_set_body_scale(uid: number, scale: number): boolean;

  /**
   * Point the camera somewhere fixed. Yaw is radians, the same way sam_get_facing reports them. Called with no angle it goes back to following the player's own look, which is what the mouse drives.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_camera_angle(player: number, yaw?: number, pitch?: number): boolean;

  /**
   * Whether the boom shortens when a wall is between the player and the camera. On by default. Turn it off for a camera meant to pass through geometry.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_camera_collision(player: number, on: boolean): boolean;

  /**
   * Turn the game 2D: the whole picture is drawn without perspective, from above, so every tile is the same size wherever it is on the screen. tiles is how many tiles fit across a wide (16:9) screen (4 to 80, 20 if left out). tilt is how much of the walls and of anything tall you see: 0 is a plan straight from above, 1 (the default) shows walls at their full height like a 2D adventure, up to 1.5. turn turns the picture in radians: 0 has north at the top, math.pi/4 with a tilt of 0.7 is the isometric look. lead (0 to 1) slides the picture toward the pointer, smooth is how many seconds the camera takes to catch up, see_through (true by default) fades a wall or a big monster that hides the player, and sight (true by default) draws only what the player could see; false draws the whole floor. walls and edges are colours (0xRRGGBBAA) for the inside of the walls, which is black without them, and for a line where a wall meets a floor. outline is a colour for a line around every creature, one drawn pixel wide, which is what makes small bodies stand out from the floor; outline_self is the line around the player's own body, so they find themselves in a crowd. Calling it again with some options changes only those. (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. The host's call for a player on another machine is carried there. Every player can have another view of the same game.
   */
  function sam_set_camera_flat(player: number, options: any): boolean;

  /**
   * How wide the camera sees, in degrees up and down: a small number zooms in like a spyglass, a big one feels faster. The player's own setting is not changed and comes back when you leave degrees out. (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_camera_fov(player: number, degrees?: number): boolean;

  /**
   * Put the camera behind the player and keep it there: back tiles behind, up tiles above, right tiles to their right. It follows their yaw and pitch, so looking down swings the camera up and over rather than sliding along the floor, and the boom shortens when a wall is in the way. This is the whole of a third-person camera.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_camera_offset(player: number, back: number, up?: number, right?: number): boolean;

  /**
   * Pin the camera in the world instead of on the player: a security camera, a cutscene, a fixed view of a room. x and y are tiles, height is tiles above the floor.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_camera_position(player: number, x: number, y: number, height?: number): boolean;

  /**
   * Keep the camera pointed at something, recomputed every frame so it tracks a moving subject. Pass 0 to stop.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_camera_target(player: number, uid: number): boolean;

  /**
   * Turn an existing chest into permanent storage. Its contents then live in the player's savegame instead of on the floor, surviving descending, dying later, quitting and loading. This is the game's own void-chest storage, so the window, the networking and the save round-trip are all vanilla. Every stash with the same name shares one set of contents, and so does every stash without a name; each name is a stash of its own, for all mods together, so begin it with your mod's namespace. The chest window holds 12 stacks. For more room make pages: call this again with another name while the chest is open, and the window shows that stash. Converting a chest that already holds loot hides that loot until you turn the stash back off; prefer converting an empty one. (name: new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_chest_stash(chest_uid: number, on?: boolean, name?: string): boolean;

  /**
   * Change how the keys and the mouse steer a player, for any view that is not from the eyes. move = "screen" makes the movement keys push up, down, left and right on the screen whichever way the player looks ("facing" is the game's own). aim = "pointer" shows a pointer the mouse moves, and the player turns to it, attacks, throws and casts toward it, and uses the thing nearest to it; on a controller the right stick points. aim = "move" turns the player the way they walk. aim = "facing" is the game's own. pointer is a picture for the pointer (one of your images, or "none"), pointer_size its size in pixels, and reach how many tiles away a controller points. Calling it again changes only what you name. (new in 3.20.0)
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input: it runs on the machine the player plays on.
   */
  function sam_set_controls(player: number, options?: any): boolean;

  /**
   * Make a player or a monster stop taking damage, or let them take damage again. It works at the one place every point of damage to a CREATURE is applied, right beside the engine's own invulnerabilities, so for a creature nothing gets through by another route. Anything else is refused and the refusal says why: chests, doors, furniture and breakable decorations do not have health in that sense, they carry their own separate pools that a hit decrements directly, and no immunity here could reach them. The hit still lands, the sound still plays and the knockback still happens; only the loss of health is stopped, which is what invulnerable means everywhere else in Barony. You could already do this from an on_before_damage handler, and still can; this costs nothing per hit and needs no bookkeeping. It is session state: never saved, and cleared on every floor and at the start of a run, because entity uids restart from 1 on each level and a leftover entry would hand your boss's invulnerability to a rat downstairs.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_damage_immune(uid: number, on: boolean): boolean;

  /**
   * Put a player into or out of the blocking stance.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. On a player on another machine the override lasts exactly one host logic pass. It only changes the host's hit resolution: the player's own screen and the other players never show the raised shield.
   */
  function sam_set_defending(player: number, on: boolean): boolean;

  /**
   * Open or close a door. Find one with sam_find_entities(x, y, r, "door"), or "iron_door" (new in 3.20.0).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_door(uid: number, open: boolean): boolean;

  /**
   * Lock or unlock a door.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_door_locked(uid: number, locked: boolean): boolean;

  /**
   * Retime an ALREADY-ACTIVE effect in place, without re-triggering it. No-op if the effect isn't active (never spawns a fresh one). 50 ticks = 1s.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_effect_duration(player: number, effect: string, ticks: number): boolean;

  /**
   * Change the magnitude/tier of an ALREADY-ACTIVE effect while keeping its remaining duration. strength 1-255.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_effect_strength(player: number, effect: string, strength: number): boolean;

  /**
   * Set how high an entity floats. This is the engine's raw z, the third value sam_get_position_precise gives you, so reading and writing it round-trips. Barony's z axis points DOWN (gravity adds to it), so negative numbers are up and 0 is the floor. Clamped to -1023..1023, which is what the network can carry. REFUSED on players and monsters: their height is rewritten from scratch by their own species code on every single frame, so the call would report success and be erased before the next frame drew. Lift a creature with a levitation effect instead. Also refused on a companion, whose own hover curve rewrites its height every tick for the same reason. Use this on props, ground items, spawned portals, and entities your script owns through sam_register_behavior (though if your own handler writes the height, it wins).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A ground item's height reaches S.A.M players. On a ground item this sets the height WITHOUT waking it, so an item you have already placed stays at the height you give it and it no longer matters whether you call this before or after sam_set_position. An item that is still falling or sliding is under the engine's physics and pulls itself back down, so lift items that are at rest.
   */
  function sam_set_elevation(uid: number, z: number): boolean;

  /**
   * Colour one entity (0xRRGGBBAA; the last byte, AA, is the strength: FF the full colour, 80 half-way): its model (and a creature's limbs and gear) and the flames it gives off while it burns. "tint" keeps the model's shading, so a light model takes the colour best; "fill" repaints it, so a brown model becomes a clean blue one. Flames are washed toward the colour, so a prop set BURNABLE and lit with sam_set_on_fire burns in your colour; a dark colour gives a dark, smoky flame rather than true black. The entity itself does not change: sam_clear_entity_color puts its own look back exactly. Calling it again replaces the colour, so a script can pulse or fade one. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the colour, including one who joins later; a stock game sees the entity's own look.
   */
  function sam_set_entity_color(uid: number, color: number, opts?: any): boolean;

  /**
   * Point an entity at an angle. The primitive under sam_look_at, for when you are computing a direction yourself: a sweep, a spin, a lead on a moving target. The angle is normalised, so a behaviour that keeps adding to it will not drift out of range.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A spawned entity turns smoothly on every player's screen; a pinned prop turns for S.A.M players.
   */
  function sam_set_entity_facing(uid: number, radians: number): boolean;

  /**
   * Turn one of Barony's entity flags on or off, and tell the other players about it. PASSABLE for a decoration nobody should bump into, BLOCKSIGHT for a prop that should cast a shadow, UNCLICKABLE for scenery, BRIGHT for something that glows, BURNABLE to make a prop able to catch fire. Four flags are read-only here and the refusal tells you why: INVISIBLE belongs to sam_set_visible and BURNING to sam_set_on_fire, both of which know extra rules this one does not, while NOUPDATE and UPDATENEEDED are how the network sweep decides who to tell about what, and STASIS_DITHER is rewritten from the stasis effect on every frame so setting it would be undone before you saw it.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Also refused where the game rewrites the flag every frame: BLOCKSIGHT on players and monsters, INVISIBLE_DITHER on players, and BURNABLE on ground items.
   */
  function sam_set_entity_flag(uid: number, flag: string, on: boolean): boolean;

  /**
   * Set an entity's collision box. The number is a half-extent in world units, 16 to a tile, so 4 is the usual monster and 0 means nothing collides with it. size_y defaults to the same value. Clamped to 0..127 in every mode: the network carries the size as one signed byte, so anything larger arrives negative on the other machines and turns the hitbox inside-out there while looking correct to you. Pair it with sam_set_scale when you grow a model and want the swing to match. Unlike sam_set_elevation this sticks, because the engine only writes sizes when an entity is created. In JavaScript a size that is not a whole number is refused, as in Lua.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. On a player on another machine the new size reaches their own machine if it runs S.A.M; a player whose game does not run S.A.M is refused, because their machine could not be told and they would stick in doorways. A pinned prop's size reaches S.A.M players.
   */
  function sam_set_entity_size(uid: number, size: number, size_y?: number): boolean;

  /**
   * Let a player wear more rings than one. With a ring in the ring slot, Equip on another ring puts that one on as well: it stays in the backpack with the worn mark, and its power counts. Equip on it again takes it off, unless it is cursed. player.on_equip and player.on_unequip fire with slot "ring". The count and the worn rings are kept in the savegame. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A player whose game does not run S.A.M wears one ring.
   */
  function sam_set_extra_rings(player: number, count: number): boolean;

  /**
   * Turn a player to face an angle at once: the number sam_get_facing gives, 0 east and increasing toward +y, so facing a point is atan2(targetY - myY, targetX - myX). The camera turns with the body. It turns only left and right: hold Look Down to look at the floor. Pair it with sam_hold_input(player, "Move Forward") to walk a player toward something, and with sam_press_input(player, "Use") to pick up or use what the player is looking at.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input. The player's own machine reports the new facing to everyone as it reports any turn.
   */
  function sam_set_facing(player: number, yaw: number): boolean;

  /**
   * Singleplayer only. Run the simulation at multiplier times real time, 0.1 to 8. Everything counted in game ticks scales with it (monsters, hunger, effect durations, the run timer, your timers and on_tick); everything on a wall clock does not (rendering, the message feed, sam_hitstop, a screen flash, sam_get_real_time). ticks > 0 makes it temporary: after that many GAME ticks at the new speed it goes back to what it was, which is how a mod does bullet time on a critical hit (ticks = real_seconds * 50 * multiplier, so half a real second at 0.25x is 6). A window opened inside a window still returns to the original speed. Setting the value already set does nothing and fires nothing, so a preset key may call it every frame. 0, NaN and anything outside 0.1-8 are refused and change nothing. Above 1x is best effort: 8x needs every game tick to finish inside 2.5 ms, and a slower machine gets less than it asked for.
   *
   * Multiplayer: local. Answers for the machine running the script. In a netgame it does nothing and says so once in the log: the host's world would run at Nx while every joiner's own body, moved by its own machine, stayed at 1x.
   */
  function sam_set_game_speed(multiplier: number, ticks?: number): boolean;

  /**
   * Make anything glow: a shot, a monster, a player, something your script placed. light = one of the game's own lights, by its name in data/lights.json (magic_blue, magic_red, magic_green, player_torch and others): it follows the thing around. sparks = ticks between two sparks behind it (1 is a thick trail, 20 a slow one, 0 none). The sparks are small copies of the thing itself; spark = the name of one of your models makes them look like that instead, which a glowing monster wants. bright = false lets a dark room darken it (by default it does not). Calling it again replaces the glow. (new in 3.18.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player sees it. Each machine makes the light and the sparks itself, so nothing is sent while it glows.
   */
  function sam_set_glow(uid: number, opts: any): boolean;

  /**
   * Hide one of the game's own HUD parts, to draw your own in its place, and bring it back later. The parts are "hp", "mp", "xp", "hotbar", "minimap", "allies", "effects", "enemy_bar" (the bars over monsters and at the top), "prompts" (the name and key beside something you can use), "level_up", "timer", "crosshair", "log" (the messages) and "all". (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_set_hud_visible(part: string, on: boolean, player?: number): boolean;

  /**
   * How fast a player gets hungry: 0 never, 0.5 half as fast, 2 twice as fast. What the game itself does to hunger (a ring of slow digestion, the race, a floor without hunger) still counts on top. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Sent to every S.A.M player, so the bar on that player's screen agrees with the host.
   */
  function sam_set_hunger_rate(player: number, rate: number): boolean;

  /**
   * Make a player immune to a named effect: poison, curse, polymorph, anything the game has.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_immunity(player: number, effect: string, on?: boolean): boolean;

  /**
   * Add your own entries to the menu a player gets by right-clicking that kind of item: "Consume" on a rock, "Sharpen" on every weapon. Picking one does nothing by itself; it fires player.on_item_action on the host and your script does the rest. For one single item use sam_customize_item's actions. (new in 3.17.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_set_item_action(item: string, words: string | string[] | null, player?: number): boolean;

  /**
   * Set the appearance number, which chooses a readable book's contents and which potion or scroll look an unidentified item shows. REFUSED on the types where this field is not decoration: a spell tome stores its spell here, a loot bag its contents, the robots their health and a scepter its charges, and all of that is written to the save, so changing it would permanently alter what the item is.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_set_item_appearance(uid: number, appearance: number): boolean;

  /**
   * Bless or curse an item. Clamped to a range the tooltips and damage maths can actually represent. A worn item's new blessing reaches the host's copy used for combat.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_set_item_beatitude(uid: number, value: number): boolean;

  /**
   * Set how many are in a stack, up to the item's own limit; a larger number is refused rather than silently wrapped, and sam_get_max_stack tells you the ceiling. A count of zero or less DESTROYS the item, which happens a moment later rather than instantly: the game is still using that item at the point your script runs, so the removal is queued and carried out on the next frame. Destroying an equipped item is refused, because the engine's cleanup identifies items by their contents and cannot tell two identical ones apart.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_set_item_count(uid: number, count: number): boolean;

  /**
   * Write something on ONE item, and it stays with that item: how many it has killed, who made it, which enchantment it holds. A number, a string, true or false, or a table. It goes where the item goes: worn, dropped, in a chest, in a shop, with an ally or another player, to the next floor and into the save. Read it back with sam_get_item_data. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Works on any player's item. The host keeps the data and sends it to every S.A.M player; an item of a player whose game does not run S.A.M is refused. Write when something happens (a kill, a hit), not on every tick: each write is a message to every player.
   */
  function sam_set_item_data(uid: number, key: string, value: any): boolean;

  /**
   * Set an item's droppable flag. Know what the game reads it for: a monster's items when it dies (and no item uid can reach a monster's inventory today), and worn armour a thief steals, which copies the flag. On a player's item it therefore matters only if a thief steals it while it is worn. The true or false is required: leaving it out is refused rather than treated as false.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_set_item_droppable(uid: number, droppable: boolean): boolean;

  /**
   * Reassign ownership. This is how a soulbound or stolen-goods mod says what it means using the game's own bookkeeping instead of inventing a parallel one.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning. An owner set on a client player's item stays while it is in their backpack, but is lost if they drop it: the game's drop packet carries no owner.
   */
  function sam_set_item_owner(uid: number, owner_uid: number): boolean;

  /**
   * Set an item's condition, as a name or as a number from 0 (BROKEN) to 4 (EXCELLENT). Anything outside that range is refused rather than quietly rounded to the nearest end, so a wrong number tells you instead of half working. A string is always read as a name, so pass 3 and not "3". Note that dropping a worn item to BROKEN does not take it off: the game refuses to USE a broken item but leaves it equipped, and that is vanilla behaviour rather than something this call gets wrong.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by uid) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. Call it on the host. An item uid that sam_get_inventory(p) gave you for a player on another machine is carried to that player's machine and changed there, so true means the change was SENT; if their game refuses it (the item was used up, it is equipped, it is over the stack limit) the reason shows in the host's log. The host's copy shows the change after that player's next report, a few ticks later, so reading it back in the same tick still gives the old value. Do NOT call one of these every tick for another player's item: every call is carried over the reliable channel whether or not it changes anything, so call it when the value changes. If the item is one that player is WEARING, the host's own copy of it (the one combat, AC and sam_can_unequip read) is corrected too; if they swap to a different item in the same instant the correction is dropped and logged rather than applied to the wrong item, unless the two share a type AND an appearance, which the host cannot tell apart. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_set_item_status(uid: number, status: string): boolean;

  /**
   * How often the "any category" draw lands on a category. Four places make that draw: a random floor item, a completely-random chest, the general store, and a troll's hoard. 1 is vanilla, 0 never, N is N times as likely. With no category weighted the draw is the vanilla code, including its quirks (a floor THROWN result is re-rolled two times in three, a floor BOOK half the time); the moment any category is weighted the draw becomes one weighted pick and those quirks are gone for it.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_set_loot_category_weight(category: string, weight: number): boolean;

  /**
   * Keep an item out of one kind of roll (false) or let it back in (true, the default): "artifacts on the floor and in chests, never in a store" is sam_set_loot_context("ARTIFACT_SWORD", "shop", false). The contexts: floor (items placed while the level is built), chest (a chest or mimic being filled), shop (a shopkeeper stocking), monster (a creature's starting gear), recipe (the potion an alchemy skill-up teaches), console (/sam_loot, /itemlevelcurve), other (sam_roll_loot with no context).
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_set_loot_context(item: any, context: string, allowed: boolean): boolean;

  /**
   * What a roll returns when NOTHING in the category fits its window, instead of the engine's GEM_ROCK. The Hamlet's Arms & Armour store rolls weapons from level 10 up: a sheet where every weapon is level 0 fills it with fourteen rocks. A fallback swaps each rock for the one named item, so it does not make that store work: widen its window in world.on_before_loot_roll (e.min_level) for that. Set per category, and per context when it should differ (a rock in a chest is fine, in a shop it is a bug); "ANY" is the any-category draw the lockpick capstone reward makes. item nil removes the rule.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_set_loot_fallback(category: string, item: any, context?: string): boolean;

  /**
   * A window on the CURRENT FLOOR NUMBER inside which the item may roll, checked beside the sheet's item_level. max_floor is the ceiling vanilla has no knob for ("leather armour stops appearing after floor 10"); leave it out for no ceiling. sam_set_loot_floor_range(item, 0) removes the rule.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_set_loot_floor_range(item: any, min_floor: number, max_floor?: number): boolean;

  /**
   * How likely one item is inside any roll that considers it: 1 is vanilla, 0 is never, 5 is five times as likely as a weight-1 item in the same draw. Applies everywhere the engine rolls from the item sheet: floor items, chests, shops, monster gear, the lockpick reward, sam_roll_loot. Last call wins.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table. A client of a host without S.A.M, and a stock 5.0.2 client, roll vanilla floor loot from the seed, so their floors differ from the host's.
   */
  function sam_set_loot_weight(item: any, weight: number): boolean;

  /**
   * Set one of this floor's own rules, the ones a map is given in the level editor and sam_get_map_flags reads: no_digging (walls cannot be dug or broken), no_teleport, no_levitation, no_opening (locks cannot be opened by magic), no_messages (the messages a player gets on arriving) and no_hunger (nobody gets hungrier here). It holds until the party leaves; the next floor has its own rules. A safe town is no_digging and no_hunger. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every machine is told, late joiners as well.
   */
  function sam_set_map_flag(flag: string, on?: boolean): boolean;

  /**
   * Swap any entity's model while the game is running. What crosses the wire is the model ID, never an index, so machines with different mod orders still agree. This is what makes transformations, boss phases and damage states possible; before it, a model was fixed at spawn.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The model crosses BY NAME and in order, and a player who joins later is told as well, so every machine that has the mod draws the same model whatever order their mods loaded in. A player whose game does not run S.A.M keeps seeing the entity's original look.
   */
  function sam_set_model(uid: number, model_id: string): boolean;

  /**
   * Whose side one creature is on, whatever its kind: "peaceful" is a friend to every player and is fought by neither side (a townsperson), "recruitable" is the same and can be talked into following as a friendly human can, "hostile" is an enemy, and "default" gives it its own mind back. A creature that is already after a player it is now friends with lets go at once. The same setting a monster file's own force allegiance makes, for a creature that is already in the world. sam_is_enemy reads the result. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_monster_allegiance(uid: number, allegiance: string): boolean;

  /**
   * Store any primitive/table value in a monster's scratch store (JSON-marshaled). Returns true in Lua and JavaScript alike.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_monster_data(uid: number, key: string, value: any): boolean;

  /**
   * Make one creature immune to a named effect.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_monster_immunity(uid: number, effect: string, on?: boolean): boolean;

  /**
   * Rename a living monster. The name is what the player sees when targeting it and what appears in the obituary, so this is how a scripted boss or a named rare gets its title.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A follower's new name reaches its owner's ally panel and nametag, if the owner's game runs S.A.M.
   */
  function sam_set_monster_name(uid: number, name: string): boolean;

  /**
   * Give one creature a styled nametag: its own colour, font, glow, glint and range, shown to every player. The tag shows the creature's current name, so a rename (sam_set_monster_name) shows at once. It replaces Barony's own tag for that creature (one is made when it has none), so there is never a second name over it, and it keeps that tag's hide rules: a wall between hides it, and so does each player's "show player nametags" setting. Calling it again restyles the same tag. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the styled tag; a stock game keeps Barony's own tag on its own followers.
   */
  function sam_set_monster_nametag(uid: number, opts?: any): boolean;

  /**
   * Make a creature sneak, or stop: other creatures notice it as late as they notice a sneaking player, at about half the distance. (new in 3.19.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_monster_sneaking(uid: number, on: boolean): boolean;

  /**
   * Set a monster's stat by UID (bounded). MAXHP is capped at 32767, the enemy HP bar's wire size.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A remote player's follower shows its new MAX HP and level on its owner's ally panel.
   */
  function sam_set_monster_stat(uid: number, stat: string, value: number): boolean;

  /**
   * (new in 3.16.0) Tell one creature how to fight, a follower or an enemy. With keep_distance it steps back from a target closer than that, facing it, at Barony's own backing-up speed, round an obstacle when it can; with no way out it stands and fights. It never steps back farther than it can see its target in the dark. With approach_to it walks closer to a target farther than that, and stays put in between; without it, it walks closer when its weapon does not reach (10 tiles for one that holds no ranged weapon). With retreat_below it backs away while its health is under that part of the maximum, also when it follows a player, which Barony otherwise never allows. With attacks = false it walks and turns as always but never strikes, shoots or casts by itself, so your script can give it moves of its own (sam_show_attack for the swing, sam_world_image for the warning on the floor, sam_deal_damage for the blow); sam_monster_attack still makes it strike (new in 3.20.0). Each call replaces what was set, and nil (or an empty table) puts the creature back to normal.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The host's, like all monster AI. Every player sees the creature move as usual, with or without S.A.M.
   */
  function sam_set_monster_tactics(uid: number, tactics?: any): boolean;

  /**
   * Make a monster acquire a player as its attack target.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_monster_target(uid: number, player: number): boolean;

  /**
   * Point a monster at ANY entity, not just a player: another monster, a companion, anything with a body. With attack_now (new in 3.16.0) it starts fighting that target at once, the way an attack order to a follower does; without it the monster goes looking first and may settle on someone nearer.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_monster_target_uid(uid: number, target_uid: number, was_hit?: boolean, attack_now?: boolean): boolean;

  /**
   * Set a player's move-speed multiplier, clamped to [0.1, 3.0]. 1.0 is normal speed.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Reaches every S.A.M player's machine in order, and is caught up at the start of every run. A player whose game does not run S.A.M still walks at vanilla speed, because their own machine computes their movement.
   */
  function sam_set_move_speed(player: number, mult: number): boolean;

  /**
   * Set something alight, or put it out with sam_set_on_fire(uid, false). The answer is whether it is burning NOW, which is deliberately not what the engine's own function returns: that one answers false for an entity that was already on fire, so a script retrying on false would retry for ever. Two things stop a fire starting and each logs its reason. An entity that is not BURNABLE will never light (turn the flag on with sam_set_entity_flag first), and skeletons, automatons, anyone in a machinist apron and anyone wearing an amulet of burning resistance are immune. One thing to know about props: the burn timer only runs for players and monsters, so a chest or a decoration you light stays lit for the rest of the level and hurts nothing. That is useful for a brazier, and the second argument is how you undo it.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_on_fire(uid: number, on?: boolean): boolean;

  /**
   * Open a parry window for a number of ticks. 0 closes it.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_parry(player: number, ticks: number): boolean;

  /**
   * Draw the world in big square pixels. size is how many lines of a 720 line picture one pixel covers, so 3 looks the same on every screen. Only the world is drawn that way: names, bars, menus and everything a mod draws on the screen stay sharp. It works in first person as well as with sam_set_camera_flat, and it makes the game lighter to draw. With a flat view the number of tiles is then rounded a little, so that every pixel of the game's own art stays whole. (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_set_pixel_size(player: number, size: number): boolean;

  /**
   * Give a player a whole new body while the game is running: a wolf, a slime, a walking chest. The model takes the place of the player and everything they wear, and stands on the floor by itself. With one of your monsters as the look, its walking, attack and casting frames play too. options: hands (a model the player sees as their own hands; without it they see none) and lift (how far off the floor, for something that flies). (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game has the mod sees the body, including one who joins later. Anybody else sees the player as they were.
   */
  function sam_set_player_body(player: number, look: string, options?: any): boolean;

  /**
   * Store a per-player value (number/string/bool/table) in memory for THIS session: the right tool for cooldowns, ability flags and stack counters you read often. Unlike sam_save_data it never touches disk, and it is cleared when a game starts.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet. A value written in player.on_player_joined (the lobby) is cleared when the game starts: set per-player state up in game.on_game_start or game.on_level_entered.
   */
  function sam_set_player_data(player: number, key: string, value: any): void;

  /**
   * Move an entity to a map tile. Players go through the safe teleport path and cannot tunnel into walls; everything else is relocated and re-broadcast to clients. Anything that is not a player is placed where you asked even when the tile is blocked, because putting a decoration inside a wall alcove is a real thing mods do, but you get a logged warning: a monster dropped into a wall is stuck there for good. Call sam_can_stand first when the answer matters. A shared engine marker uid (0 or a negative number) and a limb uid are both refused with a reason.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Items, gold bags and pinned props reach every player that can be told: S.A.M players see props Barony never updates on a client (a gate, a torch) move too, while a player without S.A.M keeps seeing the old spot and the log says so once. A teleported player on another machine does not snap back. A ground item or a bag of gold that has already come to REST stays at rest: it is placed exactly where you ask -- in mid-air, over a pit, inside a wall alcove -- and it does not fall, in any mode. Use sam_apply_force when you want it to fall or slide; that call wakes the item on purpose. An item still in flight is simply moved mid-fall and lands where it lands.
   */
  function sam_set_position(uid: number, tile_x: number, tile_y: number): boolean;

  /**
   * Change a shot that is already in the air: stop it, turn it, speed it up, let it start chasing, make it bounce. Only the fields you name change. Naming pierce again also makes it forget whom it has already gone through, so a circling shot can hit the same enemy on every round. A new orbit keeps the shot's place on the circle, so it can wind outwards. lifetime is counted from now. (new in 3.18.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A turn is sent to every player at once, so nobody sees the shot fly on through a wall.
   */
  function sam_set_projectile(uid: number, opts: any): boolean;

  /**
   * Run callback (a function) every interval_ticks until cancelled.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Timers run on the host only. Every machine drops all timers when a run starts, so set them from game.on_game_start or later, never from top-level script code. A timer callback is not an event: a screen call inside it with no player shows on the host's screen.
   */
  function sam_set_repeating_timer(id: string, interval_ticks: number, callback: any): void;

  /**
   * Scale an entity. A scale of 0 or less is REFUSED, not quietly treated as 1.0 the way it used to be, which turned a script easing a model down to nothing into a model that popped back to full size on the last frame. To make something disappear use sam_set_visible. Clamped at the bottom to 1/128 with a warning as well, because the wire packs scale into one byte as scale times 128, so anything smaller arrives as 0 and vanishes on every other machine. Clamped at 1.99 with a logged warning, in EVERY mode including singleplayer: Barony quantises scale on the wire in 1/128 steps with a cap just under 2, so a larger value looks right to you and wrong to everyone else. The clamp used to be skipped in singleplayer, which meant a mod authored at 3.0 worked for its author and was broken the moment anyone hosted it.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Refused for players and slimes, whose scale the game rewrites every frame on every machine. A pinned prop's exact scale reaches S.A.M players.
   */
  function sam_set_scale(uid: number, scale: number): boolean;

  /**
   * Change one of your settings from the script: validated against the declaration (a slider is snapped to its step), written to your settings file at once, and announced with mod.on_setting_changed with source "script". Setting the value already in force is true and silent. The Settings screen shows the new value the next time it opens.
   *
   * Multiplayer: local. Answers for the machine running the script. Changes this machine's value only.
   */
  function sam_set_setting(id: string, value: number): boolean;

  /**
   * What a player pays in shops and what they get there: 0.5, 2 is half price and double pay. The game works its price out first, trading skill and all, and this multiplies it. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Sent to every S.A.M player. A player whose game does not run S.A.M trades at the usual prices.
   */
  function sam_set_shop_prices(player: number, buy: number, sell: number): boolean;

  /**
   * Replace a shopkeeper's stock with exactly this list, then run the engine's price-sorted slot layout. The data-driven consumables the store type always sells (the bottom-right row) stay. Meant for world.on_before_shop_stock (return false, then stock it from world.on_shop_stocked) or for any shop at any time. An empty list empties the shop of everything but the consumables.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only. A player on another machine who has the shop open has their window closed with the engine's own SHPC; their next talk serves the new stock.
   */
  function sam_set_shop_stock(shopkeeper_uid: number, items: any): boolean;

  /**
   * What kind of store a shopkeeper opens. Only before it has stocked: the tick it was spawned with sam_spawn_monster, or a shopkeeper placed by the map before its first tick. After that the type has been read and the call is refused with the reason.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Host only; the store type travels with the shopkeeper's stats.
   */
  function sam_set_shop_type(shopkeeper_uid: number, store_type: number): boolean;

  /**
   * Change how much of a weapon class an entire species takes. 1.0 normal, 0.5 halves it, 2.0 doubles it. Every creature of that species, now and later.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_species_damage_resist(species: string, type: string, multiplier: number): boolean;

  /**
   * Make every creature of a kind immune to an effect, now and later. Skeletons that cannot be poisoned, automatons that cannot be charmed.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_species_immunity(species: string, effect: string, on?: boolean): boolean;

  /**
   * Whether a spell's book (or tome) may come out of a spellbook roll, from min_floor (default 0), or never. Every rolled spellbook is re-drawn by the engine from the spell table after the item roll, using each spell's drop_table floor and hiding class, race and monster spells outright; this overrides that rule for one spell. This is the way to put a class spellbook into the loot pool: a level patch on the book alone is undone by the re-draw.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_set_spell_droppable(spell: any, allowed: boolean, min_floor?: number): boolean;

  /**
   * Set a live player stat, bounded (HP never exceeds MAXHP, stats clamped, etc.). The change reaches the player's own machine, and a LVL write updates every player's party display at once.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_set_stat(player: number, stat: string, value: number): boolean;

  /**
   * Write one map tile: dig a passage, wall something in, flood a room. Refuses out of bounds rather than corrupting the map array. Check sam_tiles_connected afterwards if the edit could seal the exit.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Edits reach every S.A.M player in the order they were made, including a player who finishes loading late. A player whose game does not run S.A.M sees only dug walls (a wall set to 0), not placed walls or floor and ceiling changes. Tile ids only mean the same tile when every player has the same mods.
   */
  function sam_set_tile(x: number, y: number, layer: number, tileId: number): boolean;

  /**
   * Run callback (a function) once after delay_ticks (50/sec). Replaces any timer with the same id.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Timers run on the host only. Every machine drops all timers when a run starts, so set them from game.on_game_start or later, never from top-level script code. A timer callback is not an event: a screen call inside it with no player shows on the host's screen, so keep the player in a local and pass it.
   */
  function sam_set_timer(id: string, delay_ticks: number, callback: any): void;

  /**
   * Recolour the game's own interface: the hotbar, the health bar, windows, buttons, any picture under images/ui. One line makes a neon pink action bar: sam_set_ui_color("images/ui/HUD/hotbar/*", 0xFF33CCFF). target is a picture's path as it is in the game's folder, or the start of one and * for every picture that begins so; a full path beats a *, and a longer start beats a shorter one. The last two digits of the colour are its strength: FF recolours fully, 80 half. Bright stays bright, dark stays dark and see-through stays see-through, so the shapes and shading are kept. It lasts until you take it away or the mods are unloaded, and it works from the top level of a script, so the menus have it too. Cheap: each picture is repainted once, not every frame. (new in 3.17.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_set_ui_color(target: string, color: number | null, player?: number): boolean;

  /**
   * Swap one of the game's own interface pictures for another while the game runs. target is as in sam_set_ui_color; image is a name from your mod.json "images" list, a path in your mod folder, or "game:" and a path to another of Barony's own pictures. The game stretches it to the place the old one had. A colour set on the same target is painted over the new picture. (new in 3.17.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_set_ui_image(target: string, image: string | null, player?: number): boolean;

  /**
   * Let players press Use on anything: a creature, something you made with sam_spawn_entity, a dropped item, a chest. Your prompt shows over it the way "Open chest" does (60 characters at most), and Use fires player.on_use_entity with target "usable" instead of whatever Use did on it before. Leave the prompt out, or give "", to put its old use back. Quest givers, benches, altars and signs all start here. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every S.A.M player sees the prompt and can use the thing, one who joins later too; the event fires on the host with that player's number. A player without S.A.M sees no prompt, and Use does what it always did.
   */
  function sam_set_usable(uid: number, prompt?: string): boolean;

  /**
   * Show or hide an entity. The flag is REQUIRED: leaving it out is refused rather than guessed. A numeric 0 counts as false in both runtimes. Refused, with a logged reason, for players, monsters, ground items and a creature's LIMB (its weapon, shield, helmet or an arm), whose visibility the game rewrites every frame: use sam_apply_effect(player, "INVISIBLE", ticks) for a player or sam_apply_monster_effect(uid, "INVISIBLE", ticks) for a monster. On a limb INVISIBLE is how the game says the slot is EMPTY, so hiding one lasted a single tick; take the item off the creature instead. sam_set_model on a limb still works, which is how a cosmetic is floated in an empty hand. On props, spawned entities and companions it works even when they have a custom model.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Players, monsters, ground items and a creature's limb are refused, because the game rewrites their visibility every frame; use sam_apply_effect(uid, 'INVISIBLE', ticks) for a creature. On props, spawned entities and companions it works even when they have a custom model, and the change reaches every player.
   */
  function sam_set_visible(uid: number, visible: boolean): boolean;

  /**
   * How much of its weight a player feels of what they WEAR and hold: 0 makes the heaviest armour weigh nothing, 0.5 half. The backpack and the gold count as always. The weight on the character sheet follows. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Sent to every S.A.M player. A player whose game does not run S.A.M feels the full weight.
   */
  function sam_set_worn_weight(player: number, mult: number): boolean;

  /**
   * How much experience the next level costs. Barony's is a flat 100 at every level (the vanilla scaling is literally commented out beside it in the engine) so every progression mod has had to fake it by writing EXP directly. The XP bar follows the curve, on clients too, and sam_level_up grants what the curve charges.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A curve declared when your mod loads reaches clients on the first floor. The XP bar and a client's own EXP stay correct above 255 on S.A.M clients; a player whose game does not run S.A.M sees EXP modulo 256 on the bar.
   */
  function sam_set_xp_curve(level: number, threshold: number): boolean;

  /**
   * Play the attack move and nothing else: the arm swings with what it holds, and nobody is hit, no arrow flies and no weapon wears down. For attacks your script works out itself: block the Attack key with sam_block_input, show the swing with this, and hurt who stands in front with sam_deal_damage. A creature shows its own wind-up first. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_show_attack(uid: number, move?: string): boolean;

  /**
   * Cover a player's screen with one of the mod's pictures, over the world AND the HUD, for duration_ms (0 or omitted = until sam_hide_image). This is the jumpscare / title-card / death-splash layer: it removes itself, so there is nothing to clean up. alpha is 0..255 (default 255). "contain" keeps the picture's aspect ratio; "stretch" (default) fills the view. In multiplayer it is drawn on that player's own machine, from its own copy of the mod.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_show_image(player: number, image: string, duration_ms?: number, alpha?: number, fit?: string): boolean;

  /**
   * The same overlay, placed rather than full-screen. Coordinates are virtual screen pixels (the space sam_hud_text uses), so a fixed layout survives any resolution. w or h of 0 means the picture's own size on that axis. Still drawn over the HUD. For a picture that sits IN the HUD, use sam_hud_image.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_show_image_at(player: number, image: string, x: number, y: number, w: number, h: number, duration_ms?: number, alpha?: number): boolean;

  /**
   * Whether you can see your own character. Normally you cannot: the camera is inside your head, so the engine hides your body and draws a first-person weapon instead. Turning this on shows the body and hides that weapon, which is what any camera outside the head needs.
   *
   * Multiplayer: screen. Shows on the screen of the player player names; -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen.
   */
  function sam_show_own_body(player: number, on: boolean): boolean;

  /**
   * A creature says a line in Barony's own speech bubble, the one a follower answers an order with. Only that player sees it, and the line goes in their message log too (in splitscreen, only the first player's: Barony's own rule). It types itself out, follows the creature, fades out beyond 8 tiles and stays 3 seconds, plus 2 for each extra line of text. (new in 3.16.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A joining player sees it with a stock game too: it is Barony's own message.
   */
  function sam_show_speech_bubble(player: number, uid: number, text: string): boolean;

  /**
   * Put a chest on a tile. It is empty unless loot is true, which fills it as the game fills the chests of this floor. locked makes it need a key or a lockpick; facing turns it, in radians, as in sam_set_facing. Fill it yourself with sam_add_item_to_container, or make it a stash that is kept in the savegame with sam_set_chest_stash. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it and can open it. A player whose game does not run S.A.M sees it and cannot.
   */
  function sam_spawn_chest(tile_x: number, tile_y: number, opts?: { loot?: boolean; locked?: boolean; facing?: number }): number | undefined;

  /**
   * Spawn a floating COMPANION (a JoJo-style "Stand" / familiar) that renders one of your custom .vox models and trails the player a short distance behind, with a gentle hover. Follows the player every frame and faces where they face. The optional scale (default 1.0) sizes the model; it is clamped to 1.99 with a warning, the most the network can carry. Drive the punch motion with sam_companion_punch, and clear it with sam_remove_entity. It's a decorative follower (PASSABLE, no AI, does no damage on its own; pair it with sam_cast_spell / sam_deal_damage for the actual attack). Re-spawn it on each new floor (entities are cleared on descent).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every S.A.M player sees it follow and animate. A player whose game does not run S.A.M cannot draw a companion's mod model at all.
   */
  function sam_spawn_companion(player: number, model_id: string, scale?: number): number | undefined;

  /**
   * Put something in the world that runs your behaviour. This is the other half of sam_register_behavior: that one supplies the code, this gives it a body. The entity starts passable with no collision of its own, because your behaviour decides what it collides with. Leave model empty and it is invisible, which is almost never what you want.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it move, turn, rise and fall smoothly, and its mod model is sent by NAME, so a player whose mods loaded in another order still sees the right model; sam_get_model(uid) answers the model it was spawned with on every machine. A player whose game does not run S.A.M sees a spawned entity with a special vanilla model (a torch, door, gate, chest lid, portal or gold bag) behave like that object, and it may stay where it first appeared: use a mod model or an ordinary vanilla model for anything that moves.
   */
  function sam_spawn_entity(tile_x: number, tile_y: number, behaviour: string, model?: string): number | undefined;

  /**
   * Put a way off this floor on a tile. Players use it as they use the game's own: look at it and hold Use, and the party goes. look is "trapdoor" (the default, the ordinary way down), "portal", "dark_portal" or "gold_portal". label is what the prompt over it says (up to 60 characters), for example "Go to town"; left out, the game's own words. Where it leads: map is a map by name, as in sam_travel_to_map; floor is a floor number; both together are that map as that floor; neither is the next floor. seed asks for a certain layout, as in sam_travel_to_level. A map or a look that does not exist is refused here, not when somebody walks over to it. It is removed with sam_remove_entity, and it does not outlive the floor: make it again in game.on_level_entered. sam_find_entities lists it under "portal", as it now does the portals placed in the level editor. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it, its label and its look, and any of them can use it. A player whose game does not run S.A.M sees no label.
   */
  function sam_spawn_exit(tile_x: number, tile_y: number, opts?: { look?: "trapdoor" | "portal" | "dark_portal" | "gold_portal"; label?: string; map?: string; floor?: number; secret?: boolean; seed?: number }): number | undefined;

  /**
   * Spawn a ground item at a map tile. status, beatitude and count let you put an item back exactly as you found it. Without them a stash could record that you owned a cursed, worn ring and then only ever hand back a pristine one. The uid comes back so you can move it (sam_set_position) or clear it (sam_remove_entity) later; a uid is never 0, so an older if sam_spawn_item(...) check still behaves as it did.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). A ground stack above 255 shows as its count modulo 256 on other players' screens (the game's own packet carries one byte), but picking it up gives the full count. Spawn smaller stacks if the display matters.
   */
  function sam_spawn_item(x: number, y: number, item_name: string, status?: number, beatitude?: number, count?: number): number | undefined;

  /**
   * Summon a monster at a map tile. "shopkeeper" makes a working shop; the optional shop_type (0-14) picks the store kind.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript).
   */
  function sam_spawn_monster(tile_x: number, tile_y: number, monster_name: string, shop_type?: number): number | undefined;

  /**
   * Spawn count (1-8) monsters of a type near an anchor entity's UID. They are ordinary wild monsters, hostile to the players, and you get a count back, not their uids. For allies, spawn each with sam_spawn_monster and hand it to sam_make_follower.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0.
   */
  function sam_spawn_monsters(near_uid: number, monster_type: string, count: number): number;

  /**
   * A vanilla particle burst at a tile, so a mod's own effect looks like part of the game.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. A poof's scale is clamped to 0.01..655 with a warning, so every player sees the same size.
   */
  function sam_spawn_particle(kind: string, tileX: number, tileY: number, z?: number, scale?: number): boolean;

  /**
   * Spawn a purely DECORATIVE portal (the swirling vortex) at a map tile: it animates and glows but is never interactive and never sends anyone to the next floor. Walkable, so a player can stand on it. Returns the uid so you can move it (sam_set_position) or clear it (sam_remove_entity), e.g. a portal-gun marker. In JavaScript both tile arguments are required.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Every player sees it (it used to show on the host only).
   */
  function sam_spawn_portal(tile_x: number, tile_y: number): number | undefined;

  /**
   * Fire a moving projectile with its own speed, model, damage and lifetime. Until this the only thing a script could launch was a fixed vanilla spell, which ruled out ranged enemies with real attack patterns, telegraphed boss volleys, and weapons that fire anything but an arrow. It stops on the first thing it hits and fires an "on_projectile_hit" event with .projectile, .target, .x, .y and .damage: spawn a follow-up there for a burst or an explosion. Giving an owner stops the shot killing the player who fired it on its first frame. Leave model empty and the projectile is INVISIBLE, which is almost never what you want. The last argument (new in 3.18.0) says what the shot does besides fly straight, and every field is optional: bounces = walls it bounces off; pierce = creatures it goes through; homing = radians a tick it can turn towards the nearest enemy of its owner (0.1 is gentle, 0.3 sharp), within homing_range tiles (8); returns = comes back to its owner and hits again on the way; orbit = circles its owner at this many tiles; height = the height it starts at (0 is the middle of the room, 7 the floor, -30 the ceiling) and fall = how fast it drops from there; friends = true hits its owner's friends as well; owner = the uid of any creature, so a monster can be the shooter; skip = the uid of one creature it flies through; through_walls = true lets no wall or furniture stop it, only creatures, its lifetime and the edge of the map. Without the table a shot flies as it always did.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Damage, collisions and the hit event are decided on the host, and every player sees the shot fly smoothly between network updates (it used to stand still between them).
   */
  function sam_spawn_projectile(tile_x: number, tile_y: number, angle: number, speed: number, damage?: number, lifetime?: number, model?: string, owner?: number, opts?: any): number | undefined;

  /**
   * Stop a player dead. Their walking momentum, forward and sideways alike, the push a heavy crossbow's recoil gives and any knockback are cleared at once, so they do not slide on after the keys are let go. sam_set_move_speed only scales new steps: momentum already built up keeps sliding until the game's drag wears it off. With ticks (50 to a second) the player is kept stopped for that many game ticks after the call, so held movement keys move them nowhere in that window; a new call replaces the window, and 0 ends one early. Scripts can still move them: sam_move_entity keeps its collision checks and sam_set_position still places them. Call it right before a scripted leap so leftover walking cannot push the player off its path.
   *
   * Multiplayer: owner. The state lives on the player's own machine: on the host, a call about a player on another machine (named by player) is carried to that machine and done there, and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning. A client's call is refused with a one-time warning and returns false. As sam_hold_input: it runs on the machine the player plays on, where their movement is worked out, so the host's call about a joiner is carried there and returns true once it is sent. A player whose game does not run S.A.M is refused with a warning.
   */
  function sam_stop_momentum(player: number, ticks?: number): boolean;

  /**
   * Hand the music back. The game crossfades to whatever it would have been playing.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_stop_music(): boolean;

  /**
   * Stop every playing copy of one of your sounds, for every player. The way to end a sound declared with "loop": true, which otherwise plays until the floor changes.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns 0. Reaches S.A.M players in order after the play it stops.
   */
  function sam_stop_sound(sound: string): number;

  /**
   * Takes an item out of an ally's pockets into a player's backpack. count is how many (leave it out, or 0, for the whole stack; a part leaves the rest in the pockets under the old uid; more than the stack, or below 0, is bad_count). Barony's own pick-up places it, and it may join a stack there, so item.on_ally_transfer_done tells you the uid it ended up under (new_item_uid). Something the ally wears has to come off first (sam_monster_unequip_to_inventory).
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Host only, like the monsters themselves.
   */
  function sam_take_item_from_ally(player: number, uid: number, item_uid: number, count?: number): any;

  /**
   * End an unattended test run started with barony.exe -samtest=YourMod. Writes the verdict to sam_log.txt and quits the game, setting the process exit code to 0 when failed is 0 and 1 otherwise, so a script can run your mod's tests and read the answer without anyone playing.
   *
   * Multiplayer: local. Answers for the machine running the script.
   */
  function sam_test_done(passed: number, failed: number): boolean;

  /**
   * Throw a creature. It need not be carried: a catapult or an explosion can throw one from the floor. It flies straight until a wall, a creature or something solid stops it or it comes down, and world.on_creature_landed says which. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player whose game runs S.A.M sees the flight; in a stock game the creature slides along the floor.
   */
  function sam_throw_creature(uid: number, yaw: number, speed: number, up?: number): boolean;

  /**
   * The number sam_set_tile takes and sam_get_tile gives, for a wall, floor or ceiling you know by name. (new in 3.19.0)
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_tile_id(name: string): number | undefined;

  /**
   * Can something WALK (or fly) from A to B at all? The softlock check: after a mod edits terrain, ask whether the exit is still reachable before committing. With barred true, a shut gate and a locked iron door are in the way too, so it answers whether a player can get there right now (new in 3.20.0).
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler. Answers correctly on a client after the host changes terrain.
   */
  function sam_tiles_connected(x1: number, y1: number, x2: number, y2: number, flying?: boolean, barred?: boolean): boolean;

  /**
   * Flip a lever or switch, driving whatever it is wired to.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false.
   */
  function sam_toggle_switch(uid: number): boolean;

  /**
   * Turn a player into a creature for ticks (50 = 1 second), or until sam_end_transform when ticks is left out. rat, spider, troll and imp play like that creature: its speed, strength and hands, and no equipment. Every other name changes the body and keeps the equipment. A new form replaces the old one. (new in 3.20.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Every player sees the new shape, also one without S.A.M.
   */
  function sam_transform(player: number, creature: string, ticks?: number): boolean;

  /**
   * Send the party to any floor, including BACK UP, which the game otherwise never does: a ladder only ever counts upward, so before this no hub, home base or shop you walk back to was possible. The trip is deferred exactly as a ladder defers it, so it is safe to call from inside an event handler. Refused, with a logged reason, on a client, while another level change is already under way, or before a game has started. Nothing on the old floor is preserved: put anything that must survive in a stash chest or in sam_world_save. A floor is made anew every time, with new rooms (the same ones when the run was started from a seed), unless you ask for the layout it had: read sam_get_map_seed() while you are there, keep it, and pass it as opts.seed to come back to the same rooms (new in 3.17.0). Floor 0 and the floor the party is already on work online too (new in 3.17.0). The game has no floors of its own past 35: a number past them needs sam_travel_to_map, which takes any map as any floor (examples/EndlessMode). opts.secret follows one rule in both runtimes: in Lua, { secret = 0 } means not secret, as in JavaScript.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. The engine's periodic level-change reminder is held back while a change is pending, so a player cannot be sent to the wrong floor. In Lua, opts.secret = 0 now means not secret, as it does in JavaScript.
   */
  function sam_travel_to_level(floor: number, opts?: any): boolean;

  /**
   * Send the party to a map BY NAME: a town, a boss arena, a dungeon of your own, or one of the game's own maps. The file is maps/<name>.lmp in your mod or in the game; when maps/<name>00.lmp exists as well it is a set of rooms and a floor is generated from it. No levels.txt entry is needed. floor is the floor NUMBER the party is on while it is there, which decides what monsters, loot and shops are like; left out, the number stays as it is. The way off that map leads to that number plus one unless your mod says otherwise (sam_spawn_exit, player.on_before_exit). The map's name is remembered in the savegame, so a run saved in your town continues in your town; without the mod, that save starts on the ordinary floor of the same number. sam_get_level_info().map is the name while you are there. (new in 3.17.0)
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Everybody travels. A joiner loads the map from its own copy of the mod, so the mod must be on every machine, as it must for any map or model.
   */
  function sam_travel_to_map(map: string, opts?: { floor?: number; secret?: boolean; seed?: number }): boolean;

  /**
   * Put your panel inside one of the game's own windows. It shows while that window is open, moves with it, and its buttons take clicks and items there. The panel's corner lies on the same corner of the window, moved by x and y. It has no background or border unless you give it one with sam_ui_panel_style. (new in 3.18.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_attach(panel: string, window?: string, corner?: string, x?: number, y?: number, player?: number): boolean;

  /**
   * Put a clickable button in a panel. Clicking it fires a "ui.on_click" event whose .panel and .widget match what you passed here, so one handler can serve every button by switching on .widget. The panel must have been opened with modal = true, or belong to a window that is open (sam_ui_attach), or the player will have no cursor to click with. sam_ui_button_style gives it pictures of its own.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_button(panel: string, id: string, x: number, y: number, w: number, h: number, text: string, player?: number): boolean;

  /**
   * Make a button look like one of the game's own: your picture for normal, under the mouse and pressed, a greyed-out look, and words that explain it. (new in 3.18.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_button_style(panel: string, id: string, options?: any, player?: number): boolean;

  /**
   * Remove every widget from a panel but leave the panel itself open. This is how you rebuild a changing screen (clear, then re-declare the rows) without the window flickering shut and open again.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_clear(panel: string, player?: number): boolean;

  /**
   * Close one panel, or every panel your mod has open if you pass nothing (sam_ui_close(nil, p) closes all of them on one player's screen). Closing the last modal panel restores the player's camera control. Always close your panels on player.on_death and game.on_game_start so a leftover window cannot follow the player into the next run.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_close(panel?: string, player?: number): boolean;

  /**
   * Change the font of one widget, or of an entire panel by passing an empty id -- which is the only way to restyle a panel's text in one call rather than widget by widget. Panels default to a small 16px face because the game's standard 32px font makes any list look enormous. The number after the first # is the pixel size: raise it for a heading, and raise the row height to match if it is a list.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_font(panel: string, id: string, font: string, player?: number): boolean;

  /**
   * Put one of your mod's pictures in a panel, scaled to w by h. Resolves the same way sam_show_image does; "game:" and a path draws one of Barony's own pictures ("game:images/ui/HUD/..."), read where it is so your mod never ships a copy ("game:" is new in 3.16.0). The colour argument tints the picture and its alpha fades it, so the same file can be reused greyed-out for a locked entry.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_image(panel: string, id: string, x: number, y: number, w: number, h: number, image: string, color?: number, player?: number): boolean;

  /**
   * Put an editable text box in a panel: a search field, a name entry, a price offer. Read what the player typed with sam_ui_input_text. Place the box clear of any label: a label wide enough to overlap the box will sit on top of it.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_input(panel: string, id: string, x: number, y: number, w: number, h: number, text?: string, player?: number): boolean;

  /**
   * Read what the player has typed into one of your text boxes. Poll it from a button handler, or when a ui.on_submit arrives. Pressing Enter in the box also fires "ui.on_submit" with the text in .value.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nil (undefined in JavaScript). Left out, player is the player the current event is about, else this machine's own. On the host, a player on another machine is answered from what their game last reported (typing is reported a few times a second), so right after sam_ui_input it can still hold the old text for a moment.
   */
  function sam_ui_input_text(panel: string, id: string, player?: number): string;

  /**
   * Ask whether one of your panels is on screen. Useful to make a key or an item toggle a window instead of re-opening it, and to skip expensive refresh work while it is closed.
   *
   * Multiplayer: read. The host can read every player; a client can read only its own player (player), and asking about another is refused with a one-time warning and returns nothing at all -- no value in Lua, undefined in JavaScript. Left out, player is the player the current event is about, else this machine's own. On the host, a player on another machine is answered from what their game last reported, so right after sam_ui_open it can still say closed for a moment.
   */
  function sam_ui_is_open(panel: string, player?: number): boolean | undefined;

  /**
   * Put a button in a panel that shows an item with Barony's own icon (right for unidentified items and appearances), and its stack count bottom-right when more than 1. Clicks fire "ui.on_click" and "ui.on_right_click" exactly as sam_ui_button's do. A uid is looked up when you call: any player's backpack or worn items and any monster's pockets or worn slots. A uid that names nothing, or a row with no type, draws an empty slot that is still clickable. The button does not follow the item: call it again when the item changes. Re-declaring the same id keeps its style. A row's beatitude, status and identified are carried, but the button draws only the icon and the count: no identified label, no curse colouring. In a modal panel, Barony's own item box appears beside the button while the mouse is over it, with the numbers of the player who looks, as in their own inventory; an unidentified item stays unidentified. A player with a controller gets the box for the button that has the focus (new in 3.18.0). (new in 3.16.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_item_button(panel: string, id: string, x: number, y: number, w: number, h: number, item: number | { type?: number; appearance?: number; identified?: boolean; beatitude?: number; status?: number; count?: number } | null, player?: number): boolean;

  /**
   * Mark an item button: an outline around it (selected, say) and a small picture in its corner (a lock, say). While a corner picture is set the count moves to the bottom-left. nil clears either one. (new in 3.16.0)
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_item_button_style(panel: string, id: string, outline?: number | null, corner_image?: string | null, player?: number): boolean;

  /**
   * Put a line of text in a panel. x/y are measured from the panel's top-left corner, not the screen. Give w enough room for the text or it will be cut off: sam_ui_text_size measures a string before you place it. Re-declaring the same id replaces the text, which is how you update a running total.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_label(panel: string, id: string, x: number, y: number, w: number, text: string, color?: number, player?: number): boolean;

  /**
   * Create an empty scrolling list in a panel. Fill it with sam_ui_list_add. This is the widget for a shop's stock, a bestiary, a recipe index or a quest log: anything with more entries than fit on screen.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_list(panel: string, id: string, x: number, y: number, w: number, h: number, player?: number): boolean;

  /**
   * Append one row to a list. Clicking a row fires "ui.on_select" with .panel, .widget set to the list and .value set to the row_id you chose here, so make row_id something you can act on, like an item id, rather than a display string.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_list_add(panel: string, id: string, row_id: string, text: string, color?: number, player?: number): boolean;

  /**
   * Empty one list without touching the rest of the panel. Use this before re-filling a list from a search box or a filter, so the old results do not pile up under the new ones.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_list_clear(panel: string, id: string, player?: number): boolean;

  /**
   * Set how tall each row of a list is. Raise it if you switched that list to a larger font, or rows will overlap.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_list_row_height(panel: string, id: string, pixels: number, player?: number): boolean;

  /**
   * Open one of your mod's panels at a position and size given in VIRTUAL screen units (1280x720 at the default UI scale, not your monitor's pixels). modal = true frees the mouse cursor so the player can click your widgets, and hands camera control back when the panel closes: use it for anything with buttons. A controller works in it too (new in 3.18.0): the first button has the focus, the D-pad or the left stick moves it to the next button, item button or list row that way, A presses and B is ui.on_cancel. It does not reach text boxes. A non-modal panel is display-only and leaves the player in normal look-around mode. Opening a panel id that is already open re-positions it instead of opening a second one.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message. A modal panel shown to a client frees that client's mouse, and typing into its text box does not move that player. Clicks fire ui.on_click, ui.on_select and ui.on_submit on the host, with .player set to who clicked.
   */
  function sam_ui_open(panel: string, x: number, y: number, w: number, h: number, title?: string, modal?: boolean, player?: number): boolean;

  /**
   * Recolour a panel's background and border. Nothing about a panel's look is fixed by the framework: set the background fully transparent for a bare overlay, or opaque for a solid window. Colours accept the same forms as the HUD calls.
   *
   * Multiplayer: screen. Shows on one player's own screen, picked by the optional last argument player: left out, the player the current event is about, else this machine's own; -1 is every player. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_ui_panel_style(panel: string, background: number, border: number, border_width?: number, player?: number): boolean;

  /**
   * Measure a string before you place it. This is how you lay a panel out properly instead of guessing: size a label to its own text so it cannot overlap the widget beside it, right-align a column of numbers, or centre a heading in a panel of known width.
   *
   * Multiplayer: any. The same answer on every machine; safe to call anywhere, including a client's on_packet handler.
   */
  function sam_ui_text_size(text: string, font?: string): number | undefined;

  /**
   * Revert a class stat/skill patch.
   *
   * Multiplayer: all. Changes a table every machine keeps its own copy of: a host call runs on the host and on every S.A.M client, and is replayed to a client that joins later. A client's call is refused with a one-time warning and returns false. Call it on the host or when your mod loads. A host call applies on every S.A.M player's machine, and a player who joins later gets the host's whole table.
   */
  function sam_unpatch_class(class_: any): boolean;

  /**
   * How much of the savegame's mod-state budget is in use. sam_world_save shares one 64 KB allowance between every mod in the run.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_world_bytes(): number | undefined;

  /**
   * How much room is left before sam_world_save starts refusing writes. Check this before storing something large, rather than discovering the ceiling when a save quietly fails mid-run.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_world_bytes_free(): number | undefined;

  /**
   * Forget one key for the current character. The whole store is dropped automatically when a run ends, so you only need this to reset something mid-run.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_world_clear(key: string): boolean;

  /**
   * Put a picture or a shape in the world, in tiles, until you clear it or its life is over: a warning on the floor before a blow lands, a glowing circle to stand in, a slash, a bullet, a shadow, a sign over a door. The same id again moves and changes it. Options: color 0xRRGGBBAA; life in seconds, fade_in and fade_out; size and size_y in tiles for a picture; for shapes radius, arc in radians (cone), length and width (line, and width for a ring) and fill (the seconds it takes to fill up from its middle, to show when the blow comes); height in tiles, vx, vy and rise in tiles a second, grow in tiles a second; angle and spin; follow = a uid it sticks to, x and y then being the distance from it, and turn_with = true to turn with it; frames and fps for a strip of pictures side by side; stand = true to stand up instead of lying on the floor; lit = true to be lit like the room; over = true to be drawn over everything; walls = true to end at a wall; seen = true to be drawn only where the player can see the place; once = true to stop on the last picture of a strip instead of starting over; flip. (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_world_image(id: string, image: string, x: number, y: number, options?: any, player?: number): boolean;

  /**
   * Take away a picture sam_world_image put in the world, or all of them. A new floor and a new run clear them too. (new in 3.20.0)
   *
   * Multiplayer: screen. Shows on the screen of the player player names (left out: the player the current event is about, else this machine's own); -1 is every player in a multiplayer game. On the host, a call for a player on another machine is carried there and returns true once it is sent; a player whose game does not run S.A.M is refused with a warning. A client can show things only on its own screen. Inside an event about a player, leaving the player out shows it to THAT player. A timer callback is not an event: there, with no player, it shows on the host's own screen, so keep the player in a local (local p = e.player) and pass it. Update on change rather than every tick: every call for a remote player is a network message.
   */
  function sam_world_image_clear(id?: string, player?: number): number;

  /**
   * List the keys your mod has saved for this character. Handy for migrating an older save's data, or for showing the player what a mod is remembering about their run.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns an empty table (an empty array in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_world_keys(): any;

  /**
   * Read a value back from the current character's savegame. nil on a key you have never written is the signal that this is a fresh character: that is the natural place to run first-time setup, like anchoring a home floor.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns nil (undefined in JavaScript). Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_world_load(key: string): any;

  /**
   * Save a value inside the CURRENT character's savegame. A brand new character starts with none of it, so a hub's unlock flags, a quest's progress or a bank balance cannot leak from one run into the next. Deliberately size-capped (8KB per value, 64KB across all mods) because oversized save data can produce a savegame that fails to load: keep flags and counters here and keep items in a stash chest, which the game persists properly on its own.
   *
   * Multiplayer: host. Runs on the host (and in singleplayer). A client's call is refused with a one-time warning and returns false. Uses the host's store; a client's call is refused. Send values a client's panel needs with sam_send_packet.
   */
  function sam_world_save(key: string, value: any): boolean;

  /**
   * Where a place in the world is on the player's screen right now, in any view: to put a name above a monster, a line to a door, a marker on the edge of the screen for something outside it. (new in 3.20.0)
   *
   * Multiplayer: local. Answers for the machine running the script. Given a player on another machine (player), it is refused with a one-time warning and returns nil (undefined in JavaScript). Works for a player on this machine: the picture of a player on another machine is made there.
   */
  function sam_world_to_screen(player: number, x: number, y: number, height?: number): any;

  /** Every event name the engine fires. */
  type SamEventName =
    /** Fires a script calls sam_fire_hook("namespace:name", event); delivered cross-runtime (Lua<->JS<->TS) to every loaded script's on_event. Multiplayer: Fires on the machine that calls sam_fire_hook, which is the host (a client's call is refused). */
    | "<namespace>:<hook_name>"
    /** Fires the game is won or the party wipes. Multiplayer: Fires on the host, once per run (a party wipe and every win path alike). While a party member with carry_on carries the run on after every player is down, the run has not ended: it fires when it does, naming the last player who fell. */
    | "game.on_game_end"
    /** Fires a new game begins. Multiplayer: Fires on the host, once for every player. */
    | "game.on_game_start"
    /** Fires a floor finishes loading. Multiplayer: Fires on the host, once for every connected player on every arrival (ladders, portals, teleports and sam_travel_to_level alike). */
    | "game.on_level_entered"
    /** Fires the simulation speed really changes: a sam_set_game_speed or /sam_gamespeed that set a different value, a temporary window ending, and the reset to 1x when a run ends or a new one starts. Multiplayer: Fires on the host, in singleplayer. */
    | "game.on_speed_changed"
    /** Fires an item moved between a player and an ally, the tick after sam_give_item_to_ally or sam_take_item_from_ally accepted it. Multiplayer: Fires on the host. */
    | "item.on_ally_transfer_done"
    /** Fires a transfer that a call accepted could not be finished. Multiplayer: Fires on the host. */
    | "item.on_ally_transfer_failed"
    /** Fires an ally is about to be allowed to wear an item: sam_monster_can_equip and sam_monster_equip_item ask, after every built-in check has passed. Multiplayer: Fires on the host, each time one of those calls reaches this point. */
    | "item.on_before_monster_equip"
    /** Fires the host pressed a control on a card a mod shows in a lobby slot. Multiplayer: Fires on the host. */
    | "lobby.on_card_input"
    /** Fires the lobby screen has been built, before anyone presses anything. Multiplayer: Fires on the host, and in a local lobby. A client's lobby fires nothing: it asks the host for the cards instead. */
    | "lobby.on_lobby_opened"
    /** Fires the host pressed one of a mod's links on an empty player slot. Multiplayer: Fires on the host. */
    | "lobby.on_slot_action"
    /** Fires the value one of a mod's settings holds really changes: the player pressed Confirm in Settings (source "ui"), pressed Restore Defaults and then Confirm ("reset"), or a script called sam_set_setting ("script"). Multiplayer: Fires on the machine whose setting changed. */
    | "mod.on_setting_changed"
    /** Fires a BOUND action goes down, for example when the player presses whatever they have "Use" mapped to. Multiplayer: Fires on the host (and in singleplayer), for every player: each local seat, and each joiner's buttons as their game reports them. A joiner whose game does not run S.A.M produces none. */
    | "on_action_pressed"
    /** Fires a bound action goes back up. Multiplayer: Fires on the host (and in singleplayer), for every player, the same way as on_action_pressed. */
    | "on_action_released"
    /** Fires before a player's HP is reduced (bracketed around Entity::modHP). Multiplayer: Fires on the host, for every player. */
    | "on_before_damage"
    /** Fires a status effect is about to be applied to any creature, before the engine's own immunity checks. Multiplayer: Fires on the host. */
    | "on_before_effect_applied"
    /** Fires before a monster's HP is reduced. Multiplayer: Fires on the host. */
    | "on_before_monster_damage"
    /** Fires while a hit's damage multiplier is being decided, after every vanilla effect has had its say. Multiplayer: Fires on the host. */
    | "on_damage_multiplier"
    /** Fires a supported RAW key transitions to down (A-Z, 0-9, F1-F12). Multiplayer: Fires on the host, for every player: the host's keyboard (player is the seat holding it) and each joiner's keys (A-Z, 0-9, F1-F12) as their game reports them, a moment after the press. A joiner whose game does not run S.A.M produces no key events. */
    | "on_key_pressed"
    /** Fires a supported key transitions to up (A-Z, 0-9, F1-F12). Multiplayer: Fires on the host, for every player, the same way as on_key_pressed. */
    | "on_key_released"
    /** Fires any monster takes damage. Multiplayer: Fires on the host. */
    | "on_monster_damaged"
    /** Fires any monster dies (melee, ranged, magic, or scripted). Multiplayer: Fires on the host. */
    | "on_monster_died"
    /** Fires a mod-defined message sent with sam_send_packet arrives. Multiplayer: Fires on the machine the packet was sent to: a client's scripts for a packet from the host, the host's scripts for a packet from a client. */
    | "on_packet"
    /** Fires a projectile from sam_spawn_projectile hits a wall or an entity. Multiplayer: Fires on the host. */
    | "on_projectile_hit"
    /** Fires every game tick (50/sec), for every script that defines on_tick(event). Multiplayer: Fires on the host only (and in singleplayer). A client gets no tick: update HUD and panels when something changes and pass the player, because every call for a remote player is a network message. */
    | "on_tick"
    /** Fires a party member has died, before its gear drops. Multiplayer: Fires on the host, for every party member, whichever mod made it: check e.mod or e.tag. */
    | "party.on_member_died"
    /** Fires a party member has been made by sam_party_spawn, or a fallen one has come back beside its leader on a new floor. Multiplayer: Fires on the host, once per member it makes or brings back. */
    | "party.on_member_spawned"
    /** Fires a player tried an exit that is waiting for a party member: one set to wait_at_exit is alive on this floor and more than 4 tiles from it. Multiplayer: Fires on the host, for the player who tried the exit, on every kind of exit (ladders and every portal). */
    | "party.on_waiting_at_exit"
    /** Fires a player starts an attack swing (any weapon). Multiplayer: Fires on the host, for every player. */
    | "player.on_attack_start"
    /** Fires a dead player becomes a ghost. Multiplayer: Fires on the host, for every player. */
    | "player.on_became_ghost"
    /** Fires before a player equips an item. Multiplayer: Fires on the equipping player's own machine, before anything is equipped or sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked. */
    | "player.on_before_equip"
    /** Fires the party is about to leave the floor by a ladder, a portal or an exit a script made (new in 3.17.0). Multiplayer: Fires on the host, for every player, before anything has changed. */
    | "player.on_before_exit"
    /** Fires a player is about to pick up gold (new in 3.20.0). Multiplayer: Fires on the host, for every player. */
    | "player.on_before_gold_collected"
    /** Fires a player's melee swing has connected and the damage is decided, but not yet applied. Multiplayer: Fires on the host, for every player. */
    | "player.on_before_hit"
    /** Fires a player is about to buy from a shop (new in 3.20.0). Multiplayer: Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked. */
    | "player.on_before_item_buy"
    /** Fires a player is about to drop an item on the floor (new in 3.20.0). Multiplayer: Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked. */
    | "player.on_before_item_drop"
    /** Fires before an item the player walked over enters the inventory. Multiplayer: Fires on the host, for every player (a client's pickup is decided there). A grant with sam_grant_item never fires it. */
    | "player.on_before_item_pickup"
    /** Fires a player is about to sell to a shop (new in 3.20.0). Multiplayer: Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked. */
    | "player.on_before_item_sell"
    /** Fires before a dead player is brought back. Multiplayer: Fires on the host only (or in splitscreen singleplayer), once per dead player, before the level change. Its answer applies on every machine; a joiner's game no longer asks its own scripts. */
    | "player.on_before_revive"
    /** Fires a player's bow, sling or crossbow is about to let an arrow, a rock or a bolt go (new in 3.17.0). Multiplayer: Fires on the host, for every player. */
    | "player.on_before_shot"
    /** Fires a player is about to start casting a spell (from 3.15.0). Multiplayer: Fires on the caster's own machine when the cast starts, before anything is spent or sent: the host for its own and splitscreen players, the joiner's own game for a joiner. A joiner whose game does not run S.A.M is never asked. */
    | "player.on_before_spell_cast"
    /** Fires a player is about to learn a spell from a spellbook or tome (new in 3.20.0). Multiplayer: Fires on that player's own machine, before anything happens or is sent: the host for its own and splitscreen players, the joiner's own game for a joiner. In a joiner's game, use only functions that work there (reads of that player, and kinds any and local) and return false to refuse. A joiner whose game does not run S.A.M is never asked. */
    | "player.on_before_spell_learned"
    /** Fires a player is about to use something in the world: a door, a chest, a fountain, a ladder, an item on the floor, a creature (new in 3.20.0). Multiplayer: Fires on the host, for every player. A refused joiner may hear the door or see the chest move for a moment on their own screen. */
    | "player.on_before_use"
    /** Fires bleeding ticks damage on a player. Multiplayer: Fires on the host, for every player. */
    | "player.on_bleed_tick"
    /** Fires a player blocks a hit while defending with a shield (partial or full). Multiplayer: Fires on the host, for every player. */
    | "player.on_block"
    /** Fires a player uses the callout / ping command. Multiplayer: Fires on the host, for every player (a joiner's ping arrives there). A veto hides the ping from everyone; on a S.A.M joiner it also takes the marker off their own screen, but their ping sound has already played. A joiner without S.A.M keeps their own marker. */
    | "player.on_callout"
    /** Fires a player opens a chest. Multiplayer: Fires on the host, for every player. */
    | "player.on_chest_opened"
    /** Fires a player takes damage from any source. Multiplayer: Fires on the host, for every player. */
    | "player.on_damage_taken"
    /** Fires a player dies. Multiplayer: Fires on the host, for every player. */
    | "player.on_death"
    /** Fires a status effect is newly applied to a player (a genuine off→on transition, not a refresh). Multiplayer: Fires on the host, for every player. */
    | "player.on_effect_applied"
    /** Fires a status effect runs out on a player. Multiplayer: Fires on the host, for every player. */
    | "player.on_effect_expired"
    /** Fires a status effect ends (cleared or expired). Multiplayer: Fires on the host, for every player. */
    | "player.on_effect_removed"
    /** Fires a player equips an item. Multiplayer: Fires on the host, for every player (a joiner's equip arrives there as the game's own echo). */
    | "player.on_equip"
    /** Fires the party takes a ladder to a new floor. Multiplayer: Fires on the host, once for every connected player when the party takes a ladder; initiator is the player who climbed. */
    | "player.on_floor_change"
    /** Fires a player turned into a creature or back, whatever did it: sam_transform, a spell, a potion, water, or the time running out (new in 3.20.0). Multiplayer: Fires on the host, for every player. */
    | "player.on_form_changed"
    /** Fires a player's game-over window opens on their own machine. Multiplayer: Fires on the dying player's own machine (a client's own game for a client) when that player's game-over window opens. In co-op that can be a death while others still live (survived tells you), not only the end of the run. While a party member with carry_on carries the run on after every player is down, the Dismiss window does not fire it; the final window, when the party is wiped, does, so a player who fell earlier while another still stood gets it a second time then. The host never sees a remote player's. */
    | "player.on_game_over"
    /** Fires a player picks up gold. Multiplayer: Fires on the host, for every player. */
    | "player.on_gold_collected"
    /** Fires a player's melee weapon hits an entity. Multiplayer: Fires on the host, for every player (melee is resolved there). */
    | "player.on_hit"
    /** Fires hunger crosses a tier edge. Multiplayer: Fires on the host, for every player (hunger is counted there). */
    | "player.on_hunger_change"
    /** Fires a player picks the entry sam_set_item_action put in an item's menu (new in 3.17.0). Multiplayer: Fires on the host, for every player. */
    | "player.on_item_action"
    /** Fires a player buys from a shop. Multiplayer: Fires on the host, for every player. */
    | "player.on_item_bought"
    /** Fires a player's equipped item breaks. Multiplayer: Fires on the host, for every player. */
    | "player.on_item_broken"
    /** Fires a player drops an item. Multiplayer: Fires on the host, for every player. */
    | "player.on_item_dropped"
    /** Fires a player identifies an item. Multiplayer: Fires on the host, for every player, once per identification: directly for the host's own players, and as reported by a joiner's own game (appraisal, a scroll or spell, a curse revealed on equip, a carried sam_identify_item). A joiner whose game does not run S.A.M reports nothing, except a curse the host sees on its copy of their worn item. */
    | "player.on_item_identified"
    /** Fires a player answers a sam_pick_item question (new in 3.18.0). Multiplayer: Fires on the host, for every player. */
    | "player.on_item_picked"
    /** Fires a player picks an item up off the ground. Multiplayer: Fires on the host, for every player. */
    | "player.on_item_pickup"
    /** Fires a player sells to a shop. Multiplayer: Fires on the host, for every player. */
    | "player.on_item_sold"
    /** Fires a player uses a consumable (potion / scroll / food). Multiplayer: Fires on the host, for every player. A joiner whose game runs S.A.M asks the host before using anything deliberately, so a veto uses up nothing and an allowed use happens one network round trip later. For a joiner without S.A.M (or in the first moment of a game) a veto stops the effect, but their game has already used the item up. */
    | "player.on_item_use"
    /** Fires a player's melee blow kills an entity. Multiplayer: Fires on the host, for every player (melee is resolved there). */
    | "player.on_kill"
    /** Fires a player gains a level. Multiplayer: Fires on the host, for every player. */
    | "player.on_level_up"
    /** Fires a player's melee swing connects with nothing. Multiplayer: Fires on the host, for every player. */
    | "player.on_miss"
    /** Fires a client joins the lobby. Multiplayer: Fires on the host, in the lobby, when a client joins. It is a lobby notification only: per-player state written here (sam_set_player_data) is cleared when the game starts, and anything sent to the joiner here is dropped. Set per-player state up in game.on_game_start or game.on_level_entered. */
    | "player.on_player_joined"
    /** Fires a client leaves, times out or is kicked, in the lobby or in a game. Multiplayer: Fires on the host, exactly once per departure: a leave, a keep-alive drop or a kick (including /kick), in the lobby or in a game. It pairs with player.on_player_joined. */
    | "player.on_player_left"
    /** Fires a dead player comes back: on a new floor, or when their ghost respawns. Multiplayer: Fires on the host. floor_load fires once the new level has loaded, just before game.on_level_entered; ghost_respawn fires when a dead player's ghost respawns (the host's own or a joiner's). */
    | "player.on_player_revived"
    /** Fires poison ticks damage on a player. Multiplayer: Fires on the host, for every player. */
    | "player.on_poison_tick"
    /** Fires a skill rank goes up. Multiplayer: Fires on the host, for every player. */
    | "player.on_proficiency_increased"
    /** Fires a player opens trade with a shopkeeper. Multiplayer: Fires on the host, for every player. */
    | "player.on_shop_entered"
    /** Fires a player casts a spell. Multiplayer: Fires on the host, for every player (a joiner's cast arrives before mana is spent; in single-player the casting animation has already spent most of it). */
    | "player.on_spell_cast"
    /** Fires a cast fizzles or is blocked. Multiplayer: Fires on the host, for every player: a fizzle from the host's own cast, and not_enough_mana as reported by the caster's own game. A joiner whose game does not run S.A.M reports no mana failures. */
    | "player.on_spell_failed"
    /** Fires a player learns a spell. Multiplayer: Fires on the host, for every player, once, when the spell is actually learned: a joiner's own game reports it (including a carried sam_grant_spell). A joiner whose game does not run S.A.M reports nothing. */
    | "player.on_spell_learned"
    /** Fires an active status effect ticks. Multiplayer: Fires on the host, for every player (effect timers are counted there). */
    | "player.on_status_effect_tick"
    /** Fires a player unequips an item. Multiplayer: Fires on the host, for every player (a joiner's unequip arrives there as the game's own echo). */
    | "player.on_unequip"
    /** Fires a player presses Use on something a mod made usable with sam_set_usable (target "usable"), or uses their own follower with a modifier key a mod claimed with sam_claim_use (target "own_follower", new in 3.16.0). Multiplayer: Fires on the host. The host's own player fires it at once; a joiner's game sends it, and the host first checks that the thing is still usable and near that player, or that the player still leads that monster. A joiner whose game does not run S.A.M never sends one. */
    | "player.on_use_entity"
    /** Fires a player gains XP from a kill. Multiplayer: Fires on the host, for every player. */
    | "player.on_xp_gained"
    /** Fires the player presses Escape, or B on a controller (new in 3.18.0), while a panel you opened with modal = true is on their screen (new in 3.16.0). It fires once for each modal panel open there, to that panel's owner. With no modal panel open, or while the inventory, a chest or a shop is open, Escape is left to the game. Multiplayer: Fires on the host (in singleplayer, locally), with player = who pressed. A client's press is sent to the host and does not fire in the client's own scripts. */
    | "ui.on_cancel"
    /** Fires the player clicks a button you placed with sam_ui_button or sam_ui_item_button (new in 3.16.0). Multiplayer: Fires on the host (in singleplayer, locally), with player = who clicked. A client's click is sent to the host and does not fire in the client's own scripts. */
    | "ui.on_click"
    /** Fires a player drags one of their items onto a button of yours and lets go (new in 3.18.0). The item goes back to where it was. Multiplayer: Fires on the host, for every player. */
    | "ui.on_item_drop"
    /** Fires the player right-clicks a button you placed with sam_ui_button or sam_ui_item_button, in a panel opened with modal = true (new in 3.16.0) or attached to an open window (new in 3.18.0). A controller's alternate action button on the button it has focused counts too (read in the code, not tested). A right-click anywhere else is left to the game.. Multiplayer: Fires on the host (in singleplayer, locally), with player = who clicked. A client's right-click is sent to the host and does not fire in the client's own scripts. */
    | "ui.on_right_click"
    /** Fires the player clicks a row in a list you built with sam_ui_list / sam_ui_list_add. Multiplayer: Fires on the host (in singleplayer, locally), with player = who clicked the row. A client's click is sent to the host and does not fire in the client's own scripts. */
    | "ui.on_select"
    /** Fires the player commits the contents of a text box placed with sam_ui_input. Multiplayer: Fires on the host (in singleplayer, locally), with player = who typed. A client's submit is sent to the host and does not fire in the client's own scripts. */
    | "ui.on_submit"
    /** Fires a player closes one of the game's own windows (new in 3.18.0). Multiplayer: Fires on the host, for every player. */
    | "ui.on_window_close"
    /** Fires a player opens one of the game's own windows (new in 3.18.0). Multiplayer: Fires on the host, for every player. */
    | "ui.on_window_open"
    /** Fires a chest (or a mimic, which is a chest with legs) is about to be filled, after its type and quality floor are decided and before any item is made. Multiplayer: Fires on the host, on the main thread only, for a chest filled during play. */
    | "world.on_before_chest_fill"
    /** Fires before a chest opens. Multiplayer: Fires on the host, for every player. */
    | "world.on_before_chest_open"
    /** Fires before the engine rolls a random item from the item sheet during play: a shopkeeper stocking, a creature's starting gear, a chest summoned during play, the lockpick capstone reward, the potion an alchemy skill-up teaches, /sam_loot, /itemlevelcurve and sam_roll_loot. It does NOT fire for the rolls made while a floor is generated (floor items, the map's own chests, the mimics made from them): those run on the level loader's thread, where scripts cannot be entered, and are governed by the loot tables. Multiplayer: Fires on the host, on the main thread only (never on the level loader's thread, never on a client), for every roll during play. */
    | "world.on_before_loot_roll"
    /** Fires a shopkeeper is about to stock its store, after the map's and the editor's flags decided the store type, the item count, the shop level and the blessing tier, and before any item is made. Multiplayer: Fires on the host, for every shopkeeper on its first tick. */
    | "world.on_before_shop_stock"
    /** Fires a roll produced a spellbook and the engine is about to replace it with a spell drawn from the spell table (its drop_table floor, its school rotation, its difficulty ladder), before that candidate list is built. Multiplayer: Fires on the host, on the main thread only, for every spellbook rolled during play (shops, monster pockets, a summoned chest, sam_roll_loot). */
    | "world.on_before_spellbook_reroll"
    /** Fires a boulder trap is about to drop a boulder. Multiplayer: Fires on the host. */
    | "world.on_boulder_triggered"
    /** Fires a chest's (or mimic's) inventory has been generated and laid out, or left empty because world.on_before_chest_fill said so. Multiplayer: Fires on the host, on the main thread only, for a chest filled during play. */
    | "world.on_chest_filled"
    /** Fires a player first walks up close to a chest (proximity: fires once per chest, NOT on opening it). Multiplayer: Fires on the host, for every player. */
    | "world.on_chest_found"
    /** Fires a creature thrown with sam_throw_creature hits something or comes down (new in 3.20.0). Multiplayer: Fires on the host. */
    | "world.on_creature_landed"
    /** Fires a player opens a wooden door. Multiplayer: Fires on the host, for every player. */
    | "world.on_door_opened"
    /** Fires one of the small fixtures that never consult the item sheet is about to hand out an item: a fountain's potion splash (goatmen), a sink's ring, the luckstone a boulder leaves when it blocks the only way on, and the lockpick capstone's chest reward. Multiplayer: Fires on the host, for the player who used the fixture (player is -1 for a boulder). */
    | "world.on_fixture_loot"
    /** Fires a player drinks from / uses a fountain. Multiplayer: Fires on the host, for every player. */
    | "world.on_fountain_used"
    /** Fires a thrown gadget lands and something must be built there. Multiplayer: Fires on the host (a thrown gadget lands there), for every player. */
    | "world.on_item_deployed"
    /** Fires after a rolled item's final type is known (after the spellbook re-draw and the thrown-weapon status rule) and the item exists: every roll world.on_before_loot_roll covers, plus a monster's rolled worn slots and pockets and a troll's or ghoul's rolled loot, which run no post-processing in vanilla and get this event directly. Multiplayer: Fires on the host, on the main thread only, for every rolled item during play. */
    | "world.on_loot_rolled"
    /** Fires a map's Text Source runs a script with @sam=namespace:name in it (new in 3.17.0). Multiplayer: Fires on the host. */
    | "world.on_map_script"
    /** Fires a creature that is not a player begins a melee swing, before the blow lands (new in 3.19.0). Multiplayer: Fires on the host. */
    | "world.on_monster_attack_start"
    /** Fires a creature that is not a player gets HP back from a healing spell or a thrown healing potion (new in 3.16.0). Multiplayer: Fires on the host. */
    | "world.on_monster_healed"
    /** Fires a creature's species init has finished making its starting gear (worn slots and pockets alike), on its first tick. Multiplayer: Fires on the host, for every creature on its first tick. */
    | "world.on_monster_inventory"
    /** Fires a monster is summoned at runtime. Multiplayer: Fires on the host. */
    | "world.on_monster_spawned"
    /** Fires a monster casts a spell (new in 3.16.0). Multiplayer: Fires on the host, for every monster's cast, allies and enemies alike: check e.uid. */
    | "world.on_monster_spell_cast"
    /** Fires a player places an orb on a pedestal. Multiplayer: Fires on the host, for every player. */
    | "world.on_orb_placed"
    /** Fires an arrow, a bolt or a sling stone strikes an entity (a spell does not fire this). Multiplayer: Fires on the host. */
    | "world.on_projectile_hit"
    /** Fires a shopkeeper's stock has been generated, laid out by price and had its consumables added (potions are normalised right after). Multiplayer: Fires on the host, for every shopkeeper on its first tick. */
    | "world.on_shop_stocked"
    /** Fires a player uses a sink. Multiplayer: Fires on the host, for every player. */
    | "world.on_sink_used"
    /** Fires a player flips a lever or switch. Multiplayer: Fires on the host, for every player. */
    | "world.on_switch_toggled"
    /** Fires a player uses a teleporter (pad or tunnel-spell). Multiplayer: Fires on the host, for every player. */
    | "world.on_teleport"
    /** Fires an arrow, spear or magic trap is about to go off. Multiplayer: Fires on the host. */
    | "world.on_trap_triggered";

  interface SamEvent {
    name: SamEventName;
    [field: string]: any;
  }
}

export {};
