/*
 * Block catalog for the visual script builder ("Basic" tab).
 *
 * DESIGN RULE: derive from samApi.js wherever possible instead of re-listing things.
 * The manifest already carries every event with its real payload fields and every
 * function with its real params, so a hand-written copy here would just drift out of
 * sync and start offering hooks and functions that don't exist -- which is precisely
 * the class of bug this builder is meant to make impossible.
 *
 * The three lists below (effects / slots / spells) can't be derived -- they're engine
 * tables the manifest doesn't enumerate -- so they're transcribed from the source and
 * annotated with where to re-check them.
 */
import { SAM_EVENTS, PLAYER_FORMS, PLAYER_STATS, EFFECTS as API_EFFECTS, SPELLS as API_SPELLS } from '@/data/samApi.js';

/** Effect names the engine knows -- from the manifest, so this can't drift from the
 *  runtime's table (it did: both sat at 14 of 135 for months). */
export const EFFECTS = API_EFFECTS;

/** Slot names samEquippedSlot() understands. ARMOR==BREASTPLATE, BOOTS==SHOES. */
export const SLOTS = [
  'WEAPON', 'SHIELD', 'HELMET', 'ARMOR', 'GLOVES', 'BOOTS', 'RING', 'AMULET', 'CLOAK', 'MASK',
];

/**
 * Attributes sam_get_stat / sam_set_stat accept -- taken from the manifest so this can't
 * drift. HUNGER is 0..1500 (0 = starving); the tier edges are per-race, so scripts read
 * the raw number and player.on_hunger_change tells you when a tier is crossed.
 */
export const STATS = PLAYER_STATS.filter((s) => s !== 'LVL'); // LVL is just an alias of LEVEL

/** Castable spells -- from the manifest, so this can't drift into a second copy. */
export const SPELLS = API_SPELLS;

export const TICKS_PER_SECOND = 50; // the engine's tick rate; "every N seconds" -> N*50 ticks

/** The synthetic trigger: on_tick throttled to an interval. Not an event -- its own handler. */
export const EVERY_SECONDS = 'every_seconds';

/**
 * Triggers = every real event, straight from the manifest, plus the tick.
 * `payload` tells the builder which event fields exist, which is how we stop it from
 * emitting e.g. event.target_uid on an event that has no such field.
 */
export const TRIGGERS = [
  {
    id: EVERY_SECONDS,
    label: 'Every N seconds',
    category: 'tick',
    whenFired: 'repeatedly, on a timer',
    payload: [],
    params: [{ name: 'seconds', type: 'number', default: 5, min: 0.1, label: 'seconds' }],
    gotcha: 'Runs on the tick handler. It repeats for every player who is in the game and alive, '
      + 'so it works in multiplayer and stops on death. Add an "is playing a class" condition to '
      + 'keep it to your class.',
  },
  ...SAM_EVENTS
    .filter((e) => e.name !== 'on_tick')
    .map((e) => ({
      id: e.name,
      label: e.name,
      category: e.category,
      whenFired: e.whenFired,
      payload: e.payload || [],
      params: [],
      gotcha: e.gotcha || '',
    })),
];

/**
 * Events that carry a `player` field which is NOT always a player.
 *
 * Several hooks sit at a place in the engine where the thing that did it may be a monster
 * or a trap rather than one of the four players. They still carry `player`, because for a
 * player's own action it is the useful answer -- but the fire site writes -1 otherwise, and
 * -1 is not a player index. Every S.A.M function that takes a player refuses it: the loud
 * ones log "invalid player index -1" and return false, the quiet ones just answer no. So a
 * generated script that reads `event.player` and hands it straight to an action does
 * nothing at all on those fires, with no error the author will ever see in game.
 *
 * Each entry is the fire site that produces the -1, checked in the source:
 *
 *   on_before_effect_applied   framework/sam_rules.cpp:827
 *       `const int player = ( e->behavior == &actPlayer ) ? e->skill[2] : -1;`
 *       The hook is inside Entity::setEffect, so it runs for every buff, poison tick and
 *       shrine on every creature in the game. Monsters are the COMMON case here, not the
 *       edge case.
 *   world.on_projectile_hit    Barony/src/actarrow.cpp:568
 *       -1 when a monster archer or an arrow trap fired the shot.
 *   world.on_trap_triggered    Barony/src/actmagictrap.cpp:310, actspeartrap.cpp:153
 *       always -1 for magic traps and spike traps (nobody "fired" them), and
 *       actarrowtrap.cpp:210 writes -1 when the trap had no player to aim at.
 *   world.on_item_deployed     Barony/src/item_tool.cpp:2060
 *       -1 when a monster threw the gadget.
 *
 * Re-check this list against those files when an event is added. The manifest scan below
 * is a safety net for the case where nobody does: an event whose own gotcha says its player
 * can be -1 is treated as one of these even if it is not named here.
 */
const PLAYER_MINUS_ONE_FIRE_SITES = [
  ['on_before_effect_applied', 'This fires for MONSTERS as well as players -- it sits in the '
    + 'engine\'s one "give this creature an effect" function, so most of its fires are monsters.'],
  ['world.on_projectile_hit', 'A monster archer or an arrow trap can have fired the shot.'],
  ['world.on_trap_triggered', 'Nobody fires a spike trap or a magic trap, and an arrow trap '
    + 'with no player in front of it has nobody to blame either.'],
  ['world.on_item_deployed', 'A monster can throw the gadget too.'],
];

const DEFAULT_ABSENT_REASON = 'This event also fires when no player was involved.';

/** An event whose own documentation says, in words, that its player can be -1. Deliberately
 *  narrow: it wants "player ... -1" in one clause, not any mention of -1 (several events
 *  document target_type as -1 for a non-creature, which says nothing about the player). */
const DOCUMENTS_MINUS_ONE = /\bplayer\b[^.;]{0,48}[^\w-]-1\b/i;

// The manifest scan goes FIRST so a hand-written reason below replaces its generic one for
// the events that appear in both (a Map keeps the last value for a repeated key).
const PLAYER_ABSENT_REASONS = new Map([
  ...SAM_EVENTS
    .filter((e) => (e.payload || []).some((f) => f.field === 'player'))
    .filter((e) => DOCUMENTS_MINUS_ONE.test(`${e.gotcha || ''} ${e.notes || ''}`))
    .map((e) => [e.name, DEFAULT_ABSENT_REASON]),
  ...PLAYER_MINUS_ONE_FIRE_SITES,
]);

export const PLAYER_MAY_BE_MISSING = new Set(PLAYER_ABSENT_REASONS.keys());

/** Does this trigger hand us a player, or do we have to assume the host? */
export function triggerHasPlayer(trigger) {
  return (trigger?.payload || []).some((f) => f.field === 'player');
}

/** Does this trigger's `player` need checking before it is used as one? */
export function triggerPlayerMayBeMissing(trigger) {
  return PLAYER_MAY_BE_MISSING.has(trigger?.id);
}

/** Why this trigger can hand you a -1, in a sentence, for the generated script's comment. */
export function playerAbsentReason(trigger) {
  return PLAYER_ABSENT_REASONS.get(trigger?.id) || DEFAULT_ABSENT_REASON;
}
/** Field names this trigger's event actually carries (for uid-taking actions). */
export function triggerFields(trigger) {
  return (trigger?.payload || []).map((f) => f.field);
}

const q = (s) => JSON.stringify(String(s ?? ''));

/** How an amount is read: a flat number, or a share of the max / the current value. */
export const MODES = ['flat', '% of max', '% of current'];
/** Whether an HP change is allowed to be the thing that kills you. */
export const KILL_MODES = ['can kill', 'cannot kill'];

/** Item categories a modder is likely to gate on (Barony's Category names). */
export const ITEM_CATEGORIES = ['WEAPON', 'ARMOR', 'AMULET', 'RING', 'POTION', 'SCROLL', 'SPELLBOOK', 'MAGICSTAFF', 'GEM', 'THROWN', 'TOOL', 'FOOD', 'BOOK'];

/**
 * How a change ENDS. Every one of these is a real question a modder asked out loud:
 *   "how to make an action temporal, aka the thing it changes is not infinite"   -> for a while
 *   "is it possible to set condition for REMOVING an action?"                    -> until
 *   "100 strength for 100 seconds, every second lost is 1 strength down"         -> fading away
 * Before this, only "change a stat" had any of it, and only the first one.
 */
export const DURATIONS = ['permanently', 'for a while', 'fading away', 'until'];
export const DURATION_LABELS = {
  permanently: 'permanently',
  'for a while': 'for a while, then snap back',
  'fading away': 'fading away gradually',
  until: 'until something happens',
};

export const POLL_TICKS = 10;       // 5 checks/sec -- an "until" that reacts within 0.2s
export const FADE_STEP_TICKS = 50;  // fades give a step back once a second

/**
 * Whether re-firing a timed change while one is still running adds another (solidius: "if
 * I punch an enemy to get strength, it checks if I already have that ability running, then
 * doesn't add more until it ends; and if disabled, it adds more each running on their own
 * timer"). Only meaningful for additive changes -- move speed is one slider, always one.
 */
export const STACKING = ['stack', 'one'];
export const STACKING_LABELS = {
  stack: 'each stacks separately',
  one: 'only one at a time',
};

/**
 * ONE timer id for every move-speed duration in a script, on purpose.
 *
 * Move speed is a single slider per player, not a stack. Two abilities cannot each own a
 * private copy of it, so the honest model is last-writer-wins with a refreshing timer --
 * exactly how Barony's own status effects behave when you re-apply them. Giving each
 * application a unique id (the way stat deltas correctly do) would schedule two reverts
 * to 1.0, and the FIRST one would cancel a buff the second application had just renewed.
 */
const SPEED_TIMER_ID = '"sam_move_speed"';
const NEUTRAL_SPEED = 1;

/**
 * Emit a change that can expire.
 *
 * Two shapes, because there are two kinds of change and conflating them is how you ship a
 * duration that quietly corrupts a save:
 *
 *   ADDITIVE (a stat delta) -- the revert is "subtract what we added", per application.
 *     Overlapping buffs each undo their own contribution, so they stack correctly.
 *
 *     It must subtract what LANDED, not what was asked for. sam_set_stat clamps attributes
 *     to MAX_PLAYER_STAT_VALUE (248, stat.hpp:550), so at STR 200 a "+100" only moves you
 *     48 -- and a revert of -100 leaves you at 148. That is 52 points of strength destroyed
 *     permanently, every time the ability fires. Measuring `applied` after the write is the
 *     whole fix, and it costs one extra sam_get_stat.
 *
 *   ABSOLUTE (move speed) -- there is one value. "Revert" means "put it back to neutral",
 *     and re-applying must REFRESH rather than queue a second revert. See SPEED_TIMER_ID.
 *
 * `until` polls on a repeating timer and cancels itself once it fires. Self-cancelling from
 * inside the callback is safe: tickTimers takes its own reference for the due list for
 * precisely this case (sam_lua_runtime.cpp:2500).
 */
function temporal({ p, apply, read, write, absolute, from, idPrefix, gen }) {
  const dur = p.duration || 'permanently';
  // `apply` takes the expression to build from: the live value when nothing needs to
  // remember it, or `_before` once we have to measure what the clamp let through.
  // Passing the wrong one is not a style question -- a permanent change that reads
  // `_before` reads a nil global and errors on every single fire.
  if (dur === 'permanently') return apply(read);

  const secs = Math.max(0.1, Number(p.seconds) || 1);
  const lines = [apply(absolute ? null : '_before')].flat();

  if (absolute) {
    // One value, one owner. No _tmp_seq: a fresh id per application is exactly the bug.
    const back = `${write(NEUTRAL_SPEED)}`;
    if (dur === 'for a while') {
      return [...lines,
        `sam_set_timer(${SPEED_TIMER_ID}, ${Math.max(1, Math.round(secs * TICKS_PER_SECOND))}, function()`,
        `  ${back}`,
        'end)'];
    }
    if (dur === 'until') {
      const cond = untilExpr(p);
      if (!cond) return lines;
      return [...lines,
        `sam_set_repeating_timer(${SPEED_TIMER_ID}, ${POLL_TICKS}, function()`,
        `  if ${cond} then`,
        `    ${back}`,
        `    sam_cancel_timer(${SPEED_TIMER_ID})`,
        '  end',
        'end)'];
    }
    // fading: glide from the applied value to neutral over `secs`, in 1-second steps.
    const steps = Math.max(1, Math.round(secs));
    return [...lines,
      `local _k = 0`,
      `sam_set_repeating_timer(${SPEED_TIMER_ID}, ${FADE_STEP_TICKS}, function()`,
      '  _k = _k + 1',
      `  if _k >= ${steps} then`,
      `    ${back}`,
      `    sam_cancel_timer(${SPEED_TIMER_ID})`,
      '  else',
      `    ${write(`${from} + (${NEUTRAL_SPEED} - ${from}) * _k / ${steps}`)}`,
      '  end',
      'end)'];
  }

  // ---- additive ------------------------------------------------------------------
  // "until" with no condition chosen yet is just a permanent change -- don't emit the
  // measure-and-revert scaffolding for a revert that will never run.
  if (dur === 'until' && !untilExpr(p)) return [apply(read)];

  // Stacking (solidius's ask): does re-firing while one is still running add another, or
  // is it "one at a time"?
  //   'stack' (default) -- each application owns a private timer id (_tmp_seq), so overlaps
  //     add up and each unwinds its own share. Punch twice quickly, get +10, unwind to +0.
  //   'one'             -- a file-scope lock (_active[key]) held for the whole duration.
  //     While it's up, re-firing is a no-op ("doesn't add more until it ends"). The key is
  //     unique per ability instance, so two different one-at-a-time buffs don't share a lock.
  const one = p.stacking === 'one';
  const key = `"${idPrefix}_once_${gen ? (gen.n += 1) : 0}"`;
  const idExpr = one ? key : `"${idPrefix}_" .. _tmp_seq`;

  // Measure what the clamp actually let through, and hand back exactly that.
  const measure = [
    `local _before = ${read}`,
    ...lines,
    `local _applied = ${read} - _before`,
  ];

  // The timer body, minus the outer lock. `clearOnEnd` is spliced in where the change is
  // fully undone, so the lock releases exactly when the buff is really gone.
  let inner;
  if (dur === 'for a while') {
    inner = [...measure,
      ...(one ? [] : ['_tmp_seq = _tmp_seq + 1']),
      ...(one ? [`_active[${key}] = true`] : []),
      `sam_set_timer(${idExpr}, ${Math.max(1, Math.round(secs * TICKS_PER_SECOND))}, function()`,
      `  ${write(`${read} - _applied`)}`,
      ...(one ? [`  _active[${key}] = false`] : []),
      'end)'];
  } else if (dur === 'until') {
    const cond = untilExpr(p);
    inner = [...measure,
      ...(one ? [] : ['_tmp_seq = _tmp_seq + 1']),
      ...(one ? [`_active[${key}] = true`] : [`local _id = ${idExpr}`]),
      `sam_set_repeating_timer(${one ? key : '_id'}, ${POLL_TICKS}, function()`,
      `  if ${cond} then`,
      `    ${write(`${read} - _applied`)}`,
      `    sam_cancel_timer(${one ? key : '_id'})`,
      ...(one ? [`    _active[${key}] = false`] : []),
      '  end',
      'end)'];
  } else {
    // fading: hand it back over `secs` seconds, whatever amount actually landed. _held
    // tracks what is still owed, so the total returned always equals _applied -- a buff
    // that clamped on the way up still fades to precisely the baseline.
    const steps = Math.max(1, Math.round(secs));
    inner = [...measure,
      ...(one ? [] : ['_tmp_seq = _tmp_seq + 1']),
      ...(one ? [`_active[${key}] = true`] : [`local _id = ${idExpr}`]),
      'local _held, _k = _applied, 0',
      `sam_set_repeating_timer(${one ? key : '_id'}, ${FADE_STEP_TICKS}, function()`,
      '  _k = _k + 1',
      `  local _want = _k >= ${steps} and 0 or math.floor(_applied * (${steps} - _k) / ${steps})`,
      '  if _held ~= _want then',
      `    ${write(`${read} - (_held - _want)`)}`,
      '    _held = _want',
      '  end',
      `  if _k >= ${steps} then sam_cancel_timer(${one ? key : '_id'})${one ? `; _active[${key}] = false` : ''} end`,
      'end)'];
  }

  // "one at a time" gates the whole thing behind the lock.
  if (!one) return inner;
  return [
    `if not _active[${key}] then`,
    ...inner.map((l) => `  ${l}`),
    'end'];
}

/** The condition chosen inside a "until…" duration, as a Lua expression. */
function untilExpr(p) {
  const def = findCondition(p.until_id);
  if (!def) return null;
  const expr = def.lua(p.until_params || {});
  // Parens are load-bearing: `not a == b` parses as `(not a) == b` in Lua.
  return p.until_negate ? `not (${expr})` : expr;
}

/**
 * Params every expiring action shares. One definition, so the wording can't drift.
 *
 * Only actions that change a LASTING VALUE get these. "give an item", "cast a spell" and
 * "show a message" are one-off events -- there is nothing to expire. "apply a status effect"
 * already takes its own duration in ticks, because the engine expires it for you.
 */
const durationParams = ({ additive = false } = {}) => [
  { name: 'duration', type: 'select', values: DURATIONS, labels: DURATION_LABELS, default: 'permanently', label: 'lasts' },
  {
    name: 'seconds', type: 'number', default: 5, min: 0.1, label: 'seconds',
    showIf: (p) => p.duration === 'for a while' || p.duration === 'fading away',
  },
  { name: 'until', type: 'condition', label: 'until', showIf: (p) => p.duration === 'until' },
  // Stacking only makes sense for an additive change with an end. Move speed is one slider
  // (always one-at-a-time), and a permanent change never ends so there's nothing to stack.
  ...(additive ? [{
    name: 'stacking', type: 'select', values: STACKING, labels: STACKING_LABELS, default: 'stack',
    label: 'when it fires again',
    showIf: (p) => p.duration && p.duration !== 'permanently',
  }] : []),
];

/**
 * Build a HP/MP change. Handles solidius's two asks:
 *   - percentages ("lose 50% hp every 5 seconds") instead of only flat amounts, and
 *   - a can-kill flag, which floors the result at 1 exactly like the engine's own
 *     buddhamode ("Buddhas never die!") does inside Entity::setHP.
 *
 * "% of current" decays -- halving 100 gives 50, 25, 12… it approaches death without a
 * flat guarantee. "% of max" is a constant bite. They feel very different, so the
 * builder makes you choose rather than guessing for you.
 *
 * math.floor is deliberate: on a LOSS it rounds away from you (loses the extra
 * fraction), so a percentage tick can always make progress instead of stalling at 0.
 */
function hpChange(stat, p) {
  const amt = Number(p.amount) || 0;
  const maxStat = stat === 'HP' ? 'MAXHP' : 'MAXMP';
  let delta;
  if (p.mode === '% of max') delta = `math.floor(sam_get_stat(player, ${q(maxStat)}) * ${amt} / 100)`;
  else if (p.mode === '% of current') delta = `math.floor(sam_get_stat(player, ${q(stat)}) * ${amt} / 100)`;
  else delta = `(${amt})`;
  const target = `sam_get_stat(player, ${q(stat)}) + ${delta}`;
  // sam_set_stat already clamps the top end to MAX, so only the floor needs handling.
  return p.can_kill === 'cannot kill'
    ? `sam_set_stat(player, ${q(stat)}, math.max(1, ${target}))`
    : `sam_set_stat(player, ${q(stat)}, ${target})`;
}

/**
 * Conditions -- guards placed before the actions. Each maps to a real API call.
 * `negatable` gives solidius's "having no effect" for free.
 */
export const CONDITIONS = [
  // ---- v1.11.0 -------------------------------------------------------------------
  {
    id: 'remembered_is', label: 'something remembered is a value', negatable: true,
    params: [
      { name: 'key', type: 'text', default: 'visited_hub', label: 'name for it' },
      { name: 'value', type: 'text', default: 'yes', label: 'equals' },
    ],
    lua: (p) => `sam_world_load(${q(p.key)}) == ${q(p.value)}`,
    phrase: (p) => `"${p.key}" is "${p.value}" for this character`,
    phraseNeg: (p) => `"${p.key}" is NOT "${p.value}" for this character`,
  },
  {
    id: 'has_remembered', label: 'something has been remembered', negatable: true,
    params: [{ name: 'key', type: 'text', default: 'visited_hub', label: 'name for it' }],
    lua: (p) => `sam_world_load(${q(p.key)}) ~= nil`,
    phrase: (p) => `this character has "${p.key}" remembered`,
    phraseNeg: (p) => `this character has never had "${p.key}" remembered`,
  },
  {
    id: 'has_effect', label: 'is under an effect', negatable: true,
    params: [{ name: 'effect', type: 'select', values: EFFECTS, default: 'POISONED' }],
    lua: (p) => `sam_has_effect(player, ${q(p.effect)})`,
    phrase: (p) => `the player has ${p.effect}`,
    phraseNeg: (p) => `the player does NOT have ${p.effect}`,
  },
  {
    id: 'is_defending', label: 'is blocking / guarding', negatable: true,
    params: [],
    lua: () => 'sam_is_defending(player)',
    phrase: () => 'the player is blocking',
    phraseNeg: () => 'the player is NOT blocking',
  },
  {
    id: 'equipped_is', label: 'has a specific item equipped', negatable: true,
    params: [
      { name: 'slot', type: 'select', values: SLOTS, default: 'SHIELD' },
      { name: 'item', type: 'text', default: 'IRON_SHIELD', label: 'item name or ns:item' },
    ],
    // A blank item name used to compile to `equipped == sam_item_id("")`, which is
    // `equipped == nil` -- i.e. it silently became "the slot is empty". Guard it: an
    // empty name never matches (use "has a slot empty" for that intent instead).
    lua: (p) => {
      const item = (p.item || '').trim();
      return item ? `sam_get_equipped_item_id(player, ${q(p.slot)}) == sam_item_id(${q(item)})` : 'false';
    },
    phrase: (p) => `${p.slot} is ${(p.item || '').trim() || '(no item set)'}`,
    phraseNeg: (p) => `${p.slot} is NOT ${(p.item || '').trim() || '(no item set)'}`,
    note: 'Fill in the item name. A blank name never matches: to check for an empty slot use "has a slot empty", and to match a whole kind use "has an item category equipped".',
  },
  {
    id: 'equipped_category_is', label: 'has an item category equipped', negatable: true,
    params: [
      { name: 'slot', type: 'select', values: SLOTS, default: 'SHIELD' },
      { name: 'category', type: 'select', values: ITEM_CATEGORIES, default: 'ARMOR' },
    ],
    // Reads the equipped item's id, then its category. An empty slot -> nil id ->
    // sam_get_item_category(nil) returns nil, so the comparison is safely false.
    lua: (p) => `sam_get_item_category(sam_get_equipped_item_id(player, ${q(p.slot)})) == ${q(p.category)}`,
    phrase: (p) => `${p.slot} is a ${p.category}`,
    phraseNeg: (p) => `${p.slot} is NOT a ${p.category}`,
  },
  {
    id: 'slot_empty', label: 'has a slot empty', negatable: true,
    params: [{ name: 'slot', type: 'select', values: SLOTS, default: 'WEAPON' }],
    lua: (p) => `sam_get_equipped_item_id(player, ${q(p.slot)}) == nil`,
    phrase: (p) => `${p.slot} is empty`,
    phraseNeg: (p) => `${p.slot} is NOT empty`,
  },
  {
    // solidius: abilities kept firing on a dead player (a per-second payout that ran on a
    // corpse). HP hits 0 on death, so gate on it. Reads host-side HP -- these ability
    // scripts run on the host -- so a dead OR absent player reads 0 and this is false.
    id: 'player_alive', label: 'the player is alive', negatable: true,
    lua: () => 'sam_get_stat(player, "HP") > 0',
    phrase: () => 'the player is alive',
    phraseNeg: () => 'the player is dead',
    note: 'Add this to stop an ability firing after the player dies (e.g. a per-second '
        + 'timer still paying out on a corpse). Leave it off for on-death / on-respawn '
        + 'abilities, which are meant to run when HP is 0.',
  },
  {
    id: 'stat_cmp', label: 'stat compares to a value', negatable: false,
    params: [
      { name: 'stat', type: 'select', values: STATS, default: 'HP' },
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '<' },
      { name: 'value', type: 'number', default: 10 },
      // Only HP and MP have a MAX to take a percentage of, so the unit picker is hidden
      // for every other stat (which can only be compared to a flat number).
      { name: 'unit', type: 'select', values: ['flat', '% of max'], default: 'flat',
        label: 'as', showIf: (p) => p.stat === 'HP' || p.stat === 'MP' },
    ],
    lua: (p) => {
      const v = Number(p.value) || 0;
      const maxOf = { HP: 'MAXHP', MP: 'MAXMP' };
      if (p.unit === '% of max' && maxOf[p.stat]) {
        // e.g. HP below 10% of max: sam_get_stat(HP) < sam_get_stat(MAXHP) * 0.1
        return `sam_get_stat(player, ${q(p.stat)}) ${p.op} (sam_get_stat(player, ${q(maxOf[p.stat])}) * ${v / 100})`;
      }
      return `sam_get_stat(player, ${q(p.stat)}) ${p.op} ${v}`;
    },
    phrase: (p) => {
      const pct = p.unit === '% of max' && (p.stat === 'HP' || p.stat === 'MP');
      return `${p.stat} ${p.op} ${Number(p.value) || 0}${pct ? '% of max' : ''}`;
    },
  },
  {
    // solidius: react to the gold in THIS pickup, not the running total. on_gold_collected
    // carries `amount` (this pickup) and `total_gold` (the counter) -- this reads `amount`.
    id: 'gold_amount_cmp', label: 'gold just picked up compares to', negatable: false,
    // Gate on `total_gold` (unique to the gold pickup) not `amount` -- plenty of events
    // carry an `amount` (xp, level-up), and "gold just picked up" has no meaning on those.
    needs: 'total_gold', pollable: false,
    params: [
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '>=' },
      { name: 'value', type: 'number', default: 10 },
    ],
    lua: (p) => `(event.amount or 0) ${p.op} ${Number(p.value) || 0}`,
    phrase: (p) => `the gold just picked up is ${p.op} ${Number(p.value) || 0}`,
  },
  {
    // solidius: "individual values for exp" -- the XP from THIS kill, not the lifetime
    // total that "stat compares to a value" reads. on_xp_gained carries `amount` (this
    // gain) and `new_total`; this reads `amount`. Gated on `new_total` (unique to XP).
    id: 'xp_amount_cmp', label: 'xp just gained compares to', negatable: false,
    // Gated by trigger id, not by a payload field. This used to say needs: 'new_total',
    // and NO event carries new_total -- so the condition was filtered out of every
    // trigger and never appeared in the builder at all. The obvious field to gate on
    // instead, source_type, is also on player.on_damage_taken, which would leak it.
    onlyOn: ['player.on_xp_gained'], pollable: false,
    params: [
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '>=' },
      { name: 'value', type: 'number', default: 10 },
    ],
    lua: (p) => `(event.amount or 0) ${p.op} ${Number(p.value) || 0}`,
    phrase: (p) => `the xp just gained is ${p.op} ${Number(p.value) || 0}`,
  },
  {
    // solidius: "individual values for hunger" -- the hunger value at THIS change, not a
    // running compare. on_hunger_change carries `hunger` (the new raw value, ~0 starving
    // to ~1500 full) and the tier it just crossed into.
    id: 'hunger_now_cmp', label: 'hunger is now compares to', negatable: false,
    needs: 'hunger', pollable: false,
    params: [
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '<=' },
      { name: 'value', type: 'number', default: 250 },
    ],
    lua: (p) => `(event.hunger or 0) ${p.op} ${Number(p.value) || 0}`,
    phrase: (p) => `hunger is now ${p.op} ${Number(p.value) || 0}`,
    note: 'The raw hunger value (roughly 0 = starving, 1500 = full), read the moment it '
        + 'crosses a tier edge: the event only fires on those edges.',
  },
  {
    // solidius: "reward the player for identifying [a specific item]". Works on any trigger
    // that carries an item_type (on_item_identified, on_item_dropped, on_item_broken).
    id: 'event_item_is', label: "the event's item is a specific item", negatable: true,
    needs: 'item_type', pollable: false,
    params: [{ name: 'item', type: 'text', default: 'GEM_DIAMOND', label: 'item name or ns:item' }],
    lua: (p) => `event.item_type == sam_item_id(${q(p.item)})`,
    phrase: (p) => `the item is ${p.item}`,
    phraseNeg: (p) => `the item is NOT ${p.item}`,
    note: 'Matches one exact item. Use "is a category" below to match a whole kind (any GEM, any POTION…).',
  },
  {
    // solidius: "reward the player for identifying GEMS" -- match a whole category, not one item.
    id: 'event_item_category_is', label: "the event's item is a category", negatable: true,
    needs: 'item_type', pollable: false,
    params: [{ name: 'category', type: 'select', values: ITEM_CATEGORIES, default: 'GEM' }],
    lua: (p) => `sam_get_item_category(event.item_type) == ${q(p.category)}`,
    phrase: (p) => `the item is a ${p.category}`,
    phraseNeg: (p) => `the item is NOT a ${p.category}`,
  },
  {
    // solidius: on a monster event (on_monster_damaged/died), ask about the MONSTER, not the player.
    id: 'monster_has_effect', label: 'the monster has an effect', negatable: true,
    needs: 'monster_uid', pollable: false,
    params: [{ name: 'effect', type: 'select', values: EFFECTS, default: 'POISONED' }],
    lua: (p) => `sam_monster_has_effect(event.monster_uid, ${q(p.effect)})`,
    phrase: (p) => `the monster has ${p.effect}`,
    phraseNeg: (p) => `the monster does NOT have ${p.effect}`,
  },
  {
    id: 'class_is', label: 'is playing a class', negatable: true,
    params: [{ name: 'name', type: 'text', default: 'mymod:my_class', label: 'class ("namespace:class", its display name, or a vanilla class like barbarian)' }],
    lua: (p) => `sam_is_class(player, ${q(p.name)})`,
    phrase: (p) => `the player is a ${p.name}`,
    phraseNeg: (p) => `the player is NOT a ${p.name}`,
    note: 'Class scripts get every event for every player, so this is how an ability stays yours.',
  },
  {
    // Eli: "things only trigger if requirements are met and you are the race". Race scripts get
    // every event for every player too, like class scripts.
    id: 'race_is', label: 'is playing a race', negatable: true,
    params: [{ name: 'race', type: 'text', default: 'mymod:my_race', label: 'race id ("namespace:race", or a vanilla race like human)' }],
    lua: (p) => `sam_get_race(player) == ${q(p.race)}`,
    phrase: (p) => `the player is a ${p.race}`,
    phraseNeg: (p) => `the player is NOT a ${p.race}`,
    note: 'Race scripts get every event for every player, so this keeps an ability to your race. Add more conditions to the same rule and it fires only when all of them hold.',
  },
  {
    id: 'form_is', label: 'is turned into a creature', negatable: true,
    params: [{ name: 'creature', type: 'select', values: PLAYER_FORMS, default: 'spider' }],
    lua: (p) => `sam_get_form(player) == ${q(p.creature)}`,
    phrase: (p) => `the player is turned into a ${p.creature}`,
    phraseNeg: (p) => `the player is NOT turned into a ${p.creature}`,
  },
  {
    id: 'floor_cmp', label: 'dungeon floor compares to', negatable: false,
    params: [
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '>=' },
      { name: 'value', type: 'number', default: 5 },
    ],
    lua: (p) => `sam_get_floor() ${p.op} ${Number(p.value) || 0}`,
    phrase: (p) => `the floor is ${p.op} ${Number(p.value) || 0}`,
  },
  {
    id: 'chance', label: 'random chance', negatable: false,
    // NOT offered as an "until" condition: an until-poll runs 5×/sec, so "until a 25%
    // roll" comes up in a fraction of a second -- the user means "25% per second", which
    // is a different thing. It is a fine IF-guard (rolled once when the ability fires).
    pollable: false,
    params: [{ name: 'percent', type: 'number', default: 25, min: 1, max: 100, label: '% of the time' }],
    lua: (p) => `math.random(100) <= ${Number(p.percent) || 0}`,
    phrase: (p) => `a ${Number(p.percent) || 0}% roll comes up`,
  },
  {
    id: 'move_speed_cmp', label: 'move speed compares to', negatable: false,
    params: [
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '>' },
      { name: 'value', type: 'number', default: 1, label: 'multiplier (1 = normal)' },
    ],
    lua: (p) => `sam_get_move_speed(player) ${p.op} ${Number(p.value) || 0}`,
    phrase: (p) => `move speed is ${p.op} ${Number(p.value) || 0}`,
  },
  {
    id: 'time_played_cmp', label: 'time in this run compares to', negatable: false,
    params: [
      { name: 'op', type: 'select', values: ['<', '<=', '>=', '>'], default: '>' },
      { name: 'seconds', type: 'number', default: 60, label: 'seconds' },
    ],
    // sam_get_time_played returns TICKS, not seconds -- convert so the input reads naturally.
    lua: (p) => `sam_get_time_played() ${p.op} ${Math.round((Number(p.seconds) || 0) * TICKS_PER_SECOND)}`,
    phrase: (p) => `time in the run is ${p.op} ${Number(p.seconds) || 0}s`,
    note: 'Measured from the start of the run. 50 ticks = 1 second.',
  },
  {
    id: 'effect_duration_cmp', label: 'effect time left compares to', negatable: false,
    params: [
      { name: 'effect', type: 'select', values: EFFECTS, default: 'SLOW' },
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '>' },
      { name: 'seconds', type: 'number', default: 3, label: 'seconds left' },
    ],
    // sam_get_effect_duration returns TICKS; enter seconds. 0 ticks means it is not active.
    lua: (p) => `sam_get_effect_duration(player, ${q(p.effect)}) ${p.op} ${Math.round((Number(p.seconds) || 0) * TICKS_PER_SECOND)}`,
    phrase: (p) => `${p.effect} time left is ${p.op} ${Number(p.seconds) || 0}s`,
    note: 'Lets a buff or debuff scale/decay by how long it has left. 0 seconds = the effect is not active.',
  },
  {
    id: 'effect_strength_cmp', label: 'effect strength compares to', negatable: false,
    params: [
      { name: 'effect', type: 'select', values: EFFECTS, default: 'POISONED' },
      { name: 'op', type: 'select', values: ['<', '<=', '==', '>=', '>'], default: '>=' },
      { name: 'value', type: 'number', default: 1, label: 'strength / tier' },
    ],
    lua: (p) => `sam_get_effect_strength(player, ${q(p.effect)}) ${p.op} ${Number(p.value) || 0}`,
    phrase: (p) => `${p.effect} strength is ${p.op} ${Number(p.value) || 0}`,
    note: 'For effects that carry a tier/magnitude. 0 means the effect is not active.',
  },
];

/**
 * Actions -- what happens. `needs` names an event field the action requires, so an
 * action that damages a target is only offered on triggers that actually carry one.
 * That is exactly the bug class where a script reads event.killer_uid on an event
 * that has no killer_uid and silently does nothing forever.
 */
export const ACTIONS = [
  // ---- v1.11.0 -------------------------------------------------------------------
  // These wrap the things that were script-only until now. Each one is written as an
  // OUTCOME rather than as one block per function, because a person using the Basic tab
  // is thinking "send them home", not "set skipLevelsOnLoad".
  {
    id: 'travel_to_floor', label: 'send the player to a floor', category: 'World',
    params: [
      { name: 'floor', type: 'number', default: 1, min: 1, max: 100, label: 'floor number' },
    ],
    lua: (p) => `sam_travel_to_level(${Math.max(1, Math.trunc(Number(p.floor) || 1))})`,
    note: 'Works in both directions -- this is the only way to go back UP, which the game '
        + 'itself never does, so it is what a hub or a home base is built on. It moves the '
        + 'whole party, not one player. Floor 0 and "the floor you are already on" are '
        + 'refused in multiplayer because a connected player would be left behind.',
  },
  {
    id: 'make_chest_stash', label: 'turn a nearby chest into a stash', category: 'World',
    params: [
      { name: 'radius', type: 'number', default: 4, min: 1, max: 20, label: 'search radius (tiles)' },
    ],
    lua: (p) => {
      const r = Math.max(1, Math.trunc(Number(p.radius) || 4));
      return [
        'do',
        '  local uid = sam_get_player_uid(player)',
        '  local px, py = nil, nil',
        '  if uid then px, py = sam_get_position(uid) end',
        '  if px then',
        `    local found = sam_find_entities(px, py, ${r}, "chest")`,
        '    if found and found[1] then sam_set_chest_stash(found[1], true) end',
        '  end',
        'end',
      ].join('\n');
    },
    note: 'Whatever the player leaves in that chest follows them down every floor and '
        + 'survives saving and loading. Every stash chest in a run shares one set of '
        + 'contents and the window holds 12 stacks, so it is a stash, not a bank. Prefer '
        + 'an empty chest: converting one that already holds loot hides that loot until '
        + 'you turn the stash back off.',
  },
  {
    id: 'remember_value', label: 'remember something (this character only)', category: 'Memory',
    params: [
      { name: 'key', type: 'text', default: 'visited_hub', label: 'name for it' },
      { name: 'value', type: 'text', default: 'yes', label: 'value to store' },
    ],
    lua: (p) => `sam_world_save(${q(p.key)}, ${q(p.value)})`,
    note: 'Stored INSIDE this character\u2019s savegame, so a brand new character never '
        + 'inherits it. That is the difference from the older saved data, which is shared '
        + 'by every character you ever roll. Use this for unlocks and quest progress; keep '
        + 'items in a stash chest instead.',
  },
  {
    id: 'forget_value', label: 'forget something remembered', category: 'Memory',
    params: [{ name: 'key', type: 'text', default: 'visited_hub', label: 'name for it' }],
    lua: (p) => `sam_world_clear(${q(p.key)})`,
    note: 'Only needed to reset something mid-run -- everything remembered is dropped '
        + 'automatically when the run ends.',
  },
  {
    id: 'fire_projectile', label: 'fire a projectile', category: 'Combat',
    params: [
      { name: 'damage', type: 'number', default: 5, min: 0, label: 'damage' },
      { name: 'speed', type: 'number', default: 6, min: 1, max: 20, label: 'speed' },
      { name: 'model', type: 'text', default: '166', label: 'model (a number, or ns:model)' },
      { name: 'range', type: 'number', default: 2, min: 0.2, max: 20, label: 'range (seconds)' },
    ],
    lua: (p) => {
      const dmg = Math.max(0, Math.trunc(Number(p.damage) || 0));
      const spd = Math.min(20, Math.max(1, Number(p.speed) || 6));
      const life = Math.round(Math.min(20, Math.max(0.2, Number(p.range) || 2)) * 50);
      return [
        'do',
        '  local uid = sam_get_player_uid(player)',
        '  local px, py = nil, nil',
        '  if uid then px, py = sam_get_position(uid) end',
        '  local yaw = sam_get_facing(player)',
        '  if px and yaw then',
        `    sam_spawn_projectile(px, py, yaw, ${spd}, ${dmg}, ${life}, ${q(p.model)}, player)`,
        '  end',
        'end',
      ].join('\n');
    },
    note: 'Fires from the player, in the direction they are looking. Leave the model blank '
        + 'and the shot is invisible, which is almost never what you want -- 166 is an '
        + 'arrow. Range is how long it flies before giving up. It stops on the first thing '
        + 'it hits and fires the "on_projectile_hit" trigger, so you can chain an explosion.',
  },
  {
    id: 'show_window', label: 'show a window with a message', category: 'Windows',
    params: [
      { name: 'title', type: 'text', default: 'Notice', label: 'title bar' },
      { name: 'text', type: 'text', default: 'Something happened.', label: 'message' },
      { name: 'button', type: 'text', default: 'OK', label: 'button text' },
    ],
    lua: (p) => [
      `sam_ui_open("blockwin", 340, 240, 600, 240, ${q(p.title)}, true)`,
      `sam_ui_label("blockwin", "msg", 20, 20, 560, ${q(p.text)})`,
      `sam_ui_button("blockwin", "ok", 20, 170, 160, 40, ${q(p.button)})`,
    ].join('\n'),
    note: 'A simple notice the player has to acknowledge. The button fires the '
        + '"ui.on_click" trigger, so pair this with a "close the window" action there. '
        + 'Coordinates are a fixed 1280x720 space, not your monitor\u2019s pixels. For a '
        + 'shop or a browser -- anything with lists and typing -- write a script; a single '
        + 'block cannot describe a whole interface.',
  },
  {
    id: 'close_window', label: 'close the window', category: 'Windows',
    params: [],
    lua: () => 'sam_ui_close("blockwin")',
    note: 'Closes the window the block above opened, and gives the player their mouse '
        + 'back. Put this on the "ui.on_click" trigger.',
  },
  {
    id: 'grant_item', label: 'give an item', category: 'Rewards',
    params: [
      { name: 'item', type: 'text', default: 'FOOD_BREAD', label: 'item name or ns:item' },
      {
        name: 'beatitude', type: 'select',
        values: ['0', '1', '2', '3', '-1', '-2', '-3'],
        labels: ['plain (uncursed)', 'blessed +1', 'blessed +2', 'blessed +3',
                 'cursed −1', 'cursed −2', 'cursed −3'],
        default: '0', label: 'blessing',
      },
      { name: 'count', type: 'number', default: 1, min: 1, label: 'how many' },
    ],
    lua: (p) => {
      const b = Math.trunc(Number(p.beatitude) || 0);
      const c = Math.max(1, Math.trunc(Number(p.count) || 1));
      const args = ['player', q(p.item)];
      // Only pass the trailing args we need: beatitude when blessed/cursed or a count is
      // set; status (4 = EXCELLENT) is only required as a positional filler before count.
      if (b !== 0 || c !== 1) { args.push(String(b)); }
      if (c !== 1) { args.push('4', String(c)); }
      return `sam_grant_item(${args.join(', ')})`;
    },
    note: 'Blessing makes it blessed (+) or cursed (−), exactly like a scroll of enchant '
        + 'would. Works on custom "namespace:item" gear too.',
  },
  {
    id: 'grant_gold', label: 'give gold', category: 'Rewards',
    params: [{ name: 'amount', type: 'number', default: 10 }],
    lua: (p) => `sam_grant_gold(player, ${Number(p.amount) || 0})`,
  },
  {
    id: 'heal', label: 'change HP (heal or hurt)', category: 'Player',
    params: [
      { name: 'amount', type: 'number', default: 5, label: 'amount (negative to hurt)' },
      { name: 'mode', type: 'select', values: MODES, default: 'flat' },
      { name: 'can_kill', type: 'select', values: KILL_MODES, default: 'can kill' },
    ],
    lua: (p) => hpChange('HP', p),
    note: 'Percent of CURRENT halves and halves (it decays); percent of MAX is a steady bite. '
        + '“cannot kill” floors you at 1 HP: the same thing the engine\'s own buddhamode does.',
  },
  {
    id: 'restore_mp', label: 'change mana', category: 'Player',
    params: [
      { name: 'amount', type: 'number', default: 5, label: 'amount (negative to drain)' },
      { name: 'mode', type: 'select', values: MODES, default: 'flat' },
    ],
    lua: (p) => hpChange('MP', { ...p, can_kill: 'can kill' }), // MP can't kill you
  },
  {
    id: 'set_stat', label: 'change a stat', category: 'Player',
    params: [
      { name: 'stat', type: 'select', values: STATS, default: 'STR' },
      // How the amount is worked out. "% of current" scales with the stat's live value;
      // the "higher/lower of" modes (solidius's ask) take a flat number AND a percent and
      // keep whichever is bigger / smaller, so e.g. "+1 STR, or +25% of current, whichever
      // is higher" gives at least 1 but scales up on a strong character.
      { name: 'mode', type: 'select', label: 'how much',
        values: ['flat', '% of current', 'higher of flat or %', 'lower of flat or %'], default: 'flat' },
      { name: 'amount', type: 'number', default: 1, label: 'flat amount',
        showIf: (p) => p.mode !== '% of current' },
      { name: 'percent', type: 'number', default: 25, label: '% of current',
        showIf: (p) => p.mode && p.mode !== 'flat' },
      ...durationParams({ additive: true }),
    ],
    // 'one at a time' keys off a file-scope _active table, not the _tmp_seq counter, so it
    // only needs the counter when it actually stacks.
    needsSeq: (p) => p.duration && p.duration !== 'permanently' && p.stacking !== 'one',
    needsActive: (p) => p.duration && p.duration !== 'permanently' && p.stacking === 'one',
    lua: (p, gen) => {
      const stat = q(p.stat);
      const amt = Number(p.amount) || 0;
      const pct = Number(p.percent) || 0;
      const read = `sam_get_stat(player, ${stat})`;
      // The delta is worked out from the base value at apply time (the live stat, or the
      // measured _before for a timed change), so a percentage scales off the real value.
      const deltaOf = (base) => {
        const pctDelta = `math.floor(${base} * ${pct} / 100)`;
        if (p.mode === '% of current') return pctDelta;
        if (p.mode === 'higher of flat or %') return `math.max(${amt}, ${pctDelta})`;
        if (p.mode === 'lower of flat or %') return `math.min(${amt}, ${pctDelta})`;
        return `${amt}`; // flat (also the default for older saved blocks with no mode)
      };
      return temporal({
        p,
        gen,
        read,
        write: (v) => `sam_set_stat(player, ${stat}, ${v})`,
        apply: (base) => `sam_set_stat(player, ${stat}, ${base} + (${deltaOf(base)}))`,
        idPrefix: `tmp_${p.stat}`,
      });
    },
    note: 'Set "how much" to a flat number, a % of the current value, or the higher/lower of '
        + 'both (e.g. "+1 or +25%, whichever is higher"). Each application reverts on its own '
        + 'timer, so overlapping buffs stack and unstack correctly, and it hands back what the '
        + 'game ACTUALLY gave you (attributes cap at 248, so a huge + adds and refunds less).',
    // The engine writes HP/MP/GOLD/EXP/HUNGER on its own. A timed revert of one fights it:
    // it subtracts what it added against a number that has since moved for other reasons.
    warn: (p) => (p.duration && p.duration !== 'permanently' && ENGINE_WRITTEN_STATS.includes(p.stat)
      ? `${p.stat} changes on its own as you play (damage, regen, spending). A timed change `
        + `to it will fight the game over the same number: use a plain "change HP / change `
        + `mana" for those, and keep timed changes to STR/DEX/CON/INT/PER/CHR.`
      : null),
  },
  {
    id: 'apply_effect', label: 'apply a status effect', category: 'Player',
    params: [
      { name: 'effect', type: 'select', values: EFFECTS, default: 'FAST' },
      { name: 'ticks', type: 'number', default: 100, label: 'ticks (50 = 1 second)' },
      { name: 'strength', type: 'number', default: 0, min: 0, label: 'strength/tier (0 = default)' },
    ],
    lua: (p) => {
      const s = Math.max(0, Math.trunc(Number(p.strength) || 0));
      // Only pass the 4th arg when set, so the plain 3-arg call stays unchanged.
      return s > 0
        ? `sam_apply_effect(player, ${q(p.effect)}, ${Number(p.ticks) || 0}, ${s})`
        : `sam_apply_effect(player, ${q(p.effect)}, ${Number(p.ticks) || 0})`;
    },
    note: 'Strength sets the tier for effects that have one (leave 0 for the normal effect).',
  },
  {
    id: 'remove_effect', label: 'remove a status effect', category: 'Player',
    params: [{ name: 'effect', type: 'select', values: EFFECTS, default: 'POISONED' }],
    lua: (p) => `sam_remove_effect(player, ${q(p.effect)})`,
  },
  {
    id: 'cast_spell', label: 'cast a spell', category: 'Magic',
    params: [{ name: 'spell', type: 'select', values: SPELLS, default: 'SPELL_FORCEBOLT' }],
    lua: (p) => `sam_cast_spell(player, ${q(p.spell)})`,
    note: 'Casts free and ignores the blocking guard, so it works while your shield is up.',
  },
  {
    // KBorg: basic mode could cast a spell but not teach one. Text, not the vanilla list, so a mod's own spell fits.
    id: 'grant_spell', label: 'teach a spell', category: 'Magic',
    params: [{ name: 'spell', type: 'text', default: 'SPELL_FORCEBOLT', label: 'spell (SPELL_ name, or yourmod:spell)' }],
    lua: (p) => `sam_grant_spell(player, ${q(p.spell)})`,
    note: 'The player learns it for good. A spell they already know is not taught twice (the game tells them they know it), so use a trigger that fires once, such as game.on_game_start.',
  },
  {
    id: 'move_speed', label: 'set move speed', category: 'Player',
    params: [
      { name: 'mult', type: 'number', default: 1.5, min: 0.1, max: 3, label: 'multiplier (0.1-3)' },
      ...durationParams(),
    ],
    lua: (p) => {
      const mult = Number(p.mult) || 1;
      return temporal({
        p,
        absolute: true,
        from: mult,
        write: (v) => `sam_set_move_speed(player, ${v})`,
        apply: () => `sam_set_move_speed(player, ${mult})`,
      });
    },
    note: 'Move speed is one slider per player, not a stack, so unlike a stat, re-applying '
        + 'REFRESHES the timer instead of queuing a second revert, and two speed abilities '
        + 'will override each other (the most recent wins). 3 is the engine cap; it clamps.',
  },
  {
    id: 'add_move_speed', label: 'add to move speed', category: 'Player',
    params: [
      { name: 'delta', type: 'number', default: 0.1, min: -3, max: 3, label: 'add this much (can be negative)' },
    ],
    lua: (p) => `sam_add_move_speed(player, ${Number(p.delta) || 0})`,
    note: 'Unlike "set move speed", this ADDS onto whatever the multiplier already is, so '
        + 'stacking abilities build up: if one sets it to 2.0, this adds on top (e.g. +0.1 → '
        + '2.1). The result is clamped to 0.1–3. There is no auto-revert: it stays until '
        + 'you set or add again.',
  },
  {
    id: 'transform', label: 'turn the player into a creature', category: 'Player',
    params: [
      { name: 'creature', type: 'select', values: PLAYER_FORMS, default: 'spider' },
      { name: 'seconds', type: 'number', default: 30, min: 0, max: 3600, label: 'seconds (0 = until turned back)' },
    ],
    lua: (p) => {
      const ticks = Math.round((Number(p.seconds) || 0) * 50);
      return `sam_transform(player, ${q(p.creature)}${ticks > 0 ? `, ${ticks}` : ''})`;
    },
    note: 'Rat, spider, troll and imp play like that creature and wear no equipment. Every other one changes the body and keeps the equipment.',
  },
  {
    id: 'end_transform', label: 'turn the player back', category: 'Player',
    params: [],
    lua: () => 'sam_end_transform(player)',
  },
  {
    id: 'backpack_rows', label: 'set extra backpack rows', category: 'Player',
    params: [{ name: 'rows', type: 'number', default: 2, min: 0, max: 5, label: 'rows of 5 slots (0-5)' }],
    lua: (p) => `sam_set_backpack_rows(player, ${Math.min(5, Math.max(0, Math.trunc(Number(p.rows) || 0)))})`,
    note: 'Kept in the savegame. When rows go away, what lay in them falls to the floor.',
  },
  {
    id: 'extra_rings', label: 'set how many extra rings can be worn', category: 'Player',
    params: [{ name: 'count', type: 'number', default: 1, min: 0, max: 4, label: 'extra rings (0-4)' }],
    lua: (p) => `sam_set_extra_rings(player, ${Math.min(4, Math.max(0, Math.trunc(Number(p.count) || 0)))})`,
    note: 'Kept in the savegame. An extra ring stays in the backpack with the worn mark, and its power counts.',
  },
  {
    id: 'level_up', label: 'level the player up', category: 'Player',
    params: [
      { name: 'count', type: 'number', default: 1, min: 1, max: 255, label: 'how many levels' },
    ],
    lua: (p) => `sam_level_up(player, ${Math.max(1, Math.trunc(Number(p.count) || 1))})`,
    note: 'A REAL level-up: attribute rolls, HP/MP gain, the level-up screen and sound, full '
        + 'client sync: the actual benefits. (Bumping the LEVEL stat directly just changes the '
        + 'number and gives nothing.) Fires the "on level up" hook once per level.',
  },
  {
    id: 'damage_target', label: 'damage the target', category: 'Combat',
    needs: 'target_uid',
    params: [{ name: 'amount', type: 'number', default: 5 }],
    lua: (p) => `sam_deal_damage(event.target_uid, ${Number(p.amount) || 0})`,
  },
  {
    id: 'damage_monster', label: 'damage the monster', category: 'Combat',
    needs: 'monster_uid',
    params: [{ name: 'amount', type: 'number', default: 5 }],
    lua: (p) => `sam_deal_damage(event.monster_uid, ${Number(p.amount) || 0})`,
  },
  {
    id: 'kill_target', label: 'kill the target outright', category: 'Combat',
    needs: 'target_uid',
    params: [],
    lua: () => 'sam_kill_monster(event.target_uid)',
  },
  {
    id: 'block_damage', label: 'cancel the incoming damage', category: 'Combat',
    needs: 'damage',
    onlyOn: ['on_before_damage'],
    params: [{ name: 'to', type: 'number', default: 0, label: 'reduce the hit to' }],
    lua: (p) => `sam_modify_damage(player, ${Number(p.to) || 0})`,
    note: 'Only on_before_damage can be changed: it is the one cancellable hook.',
  },
  {
    id: 'message', label: 'show a message', category: 'Feedback',
    params: [{ name: 'text', type: 'text', default: 'Something happened!' }],
    lua: (p) => `sam_message(player, ${q(p.text)})`,
  },
  {
    // sam_play_sound(sound, volume) -- NO player argument: it plays for everyone
    // (lua_sam_play_sound, sam_lua_runtime.cpp). This block used to emit
    // sam_play_sound(player, N), which the engine reads as "sound #0 at volume N": the host's
    // index (0 = a leather footstep) played quietly, whatever sound you picked. The param keeps
    // its old name `id` so blocks saved before the fix still load with their sound.
    id: 'play_sound', label: 'play a sound', category: 'Feedback',
    params: [
      { name: 'id', type: 'sound', default: 28, label: 'sound' },
      { name: 'volume', type: 'number', default: 128, min: 0, max: 255, label: 'volume (0-255)' },
    ],
    lua: (p) => {
      const vol = playSoundVolume(p.volume);
      return `sam_play_sound(${playSoundArg(p.id)}${vol === null ? '' : `, ${vol}`})`;
    },
    note: 'A game sound by number, or one of YOUR sounds from the Sound Editor. Everyone hears it (host only). '
      + '128 is normal volume; a sound\'s own volume from the Sound Editor multiplies this.',
  },
];

/** sam_play_sound's first argument: a vanilla index, or a sound id string ("mymod:boom"). */
export function playSoundArg(v) {
  if (typeof v === 'number') return String(Number.isFinite(v) ? Math.max(0, Math.trunc(v)) : 0);
  const s = String(v ?? '').trim();
  if (/^\d+$/.test(s)) return String(Number(s));
  return s ? q(s) : '0';
}

/** The volume argument, or null to leave it at the engine's default of 128. It must be a
 *  whole number: the engine reads it with luaL_checkinteger, so 99.5 is a Lua error. */
export function playSoundVolume(v) {
  if (v === '' || v == null) return null;
  const n = Math.round(Number(v));
  if (!Number.isFinite(n)) return null;
  const c = Math.max(0, Math.min(255, n));
  return c === 128 ? null : String(c);
}

/*
 * User-defined bricks ("lego packs") are merged in at runtime. They live in these arrays
 * alongside the built-ins so every lookup, dropdown and the generator treat them
 * identically -- a custom brick is a first-class block, not a special case.
 *
 * Custom blocks carry no `needs`, so they're offered on every trigger. That's the one
 * guarantee they don't get: the builder can't know which event fields a hand-written
 * template reads. Their templates ARE linted against the real API before they can be
 * saved (see lib/customBlocks.js), so they can't call a function that doesn't exist.
 */
let CUSTOM_CONDITIONS = [];
let CUSTOM_ACTIONS = [];

/** Replace the registered custom blocks (called whenever the user's pack changes). */
export function registerCustom(entries) {
  CUSTOM_CONDITIONS = entries.filter((e) => e.kind === 'condition').map((e) => e.entry);
  CUSTOM_ACTIONS = entries.filter((e) => e.kind === 'action').map((e) => e.entry);
}

export const allConditions = () => [...CONDITIONS, ...CUSTOM_CONDITIONS];

/**
 * Conditions that are safe to use as a "lasts: until…" -- i.e. safe to POLL on a timer.
 *
 * Two exclusions, both by DERIVATION rather than a hand-kept list so they can't rot:
 *   - `pollable: false` marks a condition whose truth is momentary. "until a 25% roll"
 *     polled 5×/sec fires almost instantly, which is never what the user means.
 *   - A condition whose Lua mentions `event`. The poll runs inside a closure that captured
 *     the on_event `event` as an upvalue, so by the time it fires that event is long stale.
 *     No built-in reads event; a custom brick can, so we render it and check.
 */
export function untilCandidates() {
  return allConditions().filter((c) => {
    if (c.pollable === false) return false;
    let sample;
    try { sample = c.lua(defaultsFor(c)); } catch { return true; } // can't render -> don't exclude
    return !/\bevent\b/.test(String(sample));
  });
}

function defaultsFor(def) {
  const out = {};
  for (const p of def?.params || []) out[p.name] = p.default;
  return out;
}

/**
 * Stats the engine writes on its own every tick -- HP/MP from regen and damage, GOLD and
 * EXP as you play, HUNGER as it drains. A timer that "reverts" one of these is fighting the
 * engine over the same number: by the time it fires, `read - applied` subtracts against a
 * value that has moved for entirely unrelated reasons. The attributes (STR…CHR) and the
 * MAX/LEVEL ceilings don't drift, so a timed change to them is meaningful. This gates the
 * WARNING, not the feature -- someone who knows what they're doing can still ship it.
 */
export const ENGINE_WRITTEN_STATS = ['HP', 'MP', 'GOLD', 'EXP', 'HUNGER'];

/** Actions valid for a trigger: those needing an event field it doesn't carry are hidden. */
export function actionsFor(trigger) {
  const fields = triggerFields(trigger);
  return [...ACTIONS, ...CUSTOM_ACTIONS].filter((a) => {
    if (a.onlyOn && !a.onlyOn.includes(trigger?.id)) return false;
    if (a.needs && !fields.includes(a.needs)) return false;
    return true;
  });
}

/** Conditions valid for a trigger: an event-field condition (needs) is hidden unless the
 *  trigger carries that field. Conditions without `needs` show for every trigger, as before. */
export function conditionsFor(trigger) {
  const fields = triggerFields(trigger);
  return allConditions().filter((c) => {
    if (c.onlyOn && !c.onlyOn.includes(trigger?.id)) return false;
    if (c.needs && !fields.includes(c.needs)) return false;
    return true;
  });
}

export const findTrigger = (id) => TRIGGERS.find((t) => t.id === id);
export const findCondition = (id) => allConditions().find((c) => c.id === id);
export const findAction = (id) => [...ACTIONS, ...CUSTOM_ACTIONS].find((a) => a.id === id);

/**
 * "Only for this class / race": every script hears every player's events, so a new ability in a
 * class or race script starts with that check. `own` remembers what the editor filled in; while the
 * field still says the same, it follows the class or race when that is renamed.
 */
const OWN = { class: ['class_is', 'name'], race: ['race_is', 'race'] };
export const ownConditions = (self) => (self && OWN[self.kind]
  ? [{ id: OWN[self.kind][0], params: { [OWN[self.kind][1]]: self.id, own: self.id } }] : []);
export function followOwn(rules, self) {
  if (!self || !OWN[self.kind]) return rules;
  const [id, field] = OWN[self.kind];
  const stale = (c) => c.id === id && c.params?.own && c.params.own === c.params[field] && c.params.own !== self.id;
  if (!rules.some((r) => (r.conditions || []).some(stale))) return rules;
  return rules.map((r) => ({ ...r, conditions: (r.conditions || []).map((c) => (stale(c) ? { ...c, params: { ...c.params, [field]: self.id, own: self.id } } : c)) }));
}
