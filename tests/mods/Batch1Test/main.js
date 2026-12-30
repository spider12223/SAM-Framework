// Batch1Test, JavaScript half.
//
// The ship gate proves both runtimes register the same NAMES. It cannot prove they behave
// the same, and behaviour is where this project's parity bugs have always been. So this file
// does two jobs:
//
//   1. Checks the shapes that differ by language on purpose. Lua returns several values;
//      JS returns arrays and objects. If a JS binding returned a bare number where the Lua
//      one returns three, nothing else in the project would notice.
//   2. Stores what it saw in player data, so the Lua half can compare its own reading of the
//      same facts three seconds later. Two runtimes disagreeing about the map seed on one
//      machine is a defect no amount of name matching would catch.

let pass = 0;
let fail = 0;
const failures = [];

function check(name, ok, saw) {
  if (ok) {
    pass += 1;
    sam_log("PASS  [js] " + name + "   (" + saw + ")");
  } else {
    fail += 1;
    failures.push(name);
    sam_log("FAIL  [js] " + name + "   (" + saw + ")");
  }
}

function isArr(v, n) {
  return Array.isArray(v) && v.length === n && v.every(x => typeof x === "number");
}

function run(player) {
  pass = 0;
  fail = 0;
  failures.length = 0;
  sam_log("======== batch 1 checks: javascript ========");

  const uid = sam_get_player_uid(player);
  if (uid == null || uid === undefined) {
    sam_log("FAIL  [js] no player uid; skipping");
    return;
  }

  // ---- the shapes that are deliberately different from Lua --------------------
  const pos = sam_get_position_precise(uid);
  check("position_precise returns [x,y,z]", isArr(pos, 3), JSON.stringify(pos));

  const tile = sam_get_position(uid);
  check("position_precise agrees with position",
    Array.isArray(tile) && Math.floor(pos[0] / 16) === tile[0] && Math.floor(pos[1] / 16) === tile[1],
    JSON.stringify(pos) + " vs " + JSON.stringify(tile));

  check("get_scale returns [x,y,z]", isArr(sam_get_scale(uid), 3), JSON.stringify(sam_get_scale(uid)));
  check("get_velocity returns [x,y,z]", isArr(sam_get_velocity(uid), 3), JSON.stringify(sam_get_velocity(uid)));
  check("get_entity_size returns [w,h]", isArr(sam_get_entity_size(uid), 2), JSON.stringify(sam_get_entity_size(uid)));
  check("playable_bounds returns four numbers", isArr(sam_get_playable_bounds(), 4),
    JSON.stringify(sam_get_playable_bounds()));

  const flags = sam_get_map_flags();
  check("map_flags returns an object, not an array",
    flags != null && typeof flags === "object" && !Array.isArray(flags), JSON.stringify(flags));
  check("map_flags booleans are booleans", typeof flags.no_digging === "boolean", typeof flags.no_digging);
  check("map_flags.perimeter_gap is a number", typeof flags.perimeter_gap === "number", flags.perimeter_gap);

  const d = sam_get_date();
  check("get_date returns an object with named fields",
    d != null && typeof d === "object" && !Array.isArray(d) && typeof d.year === "number",
    JSON.stringify(d));

  // ---- identities, same as the Lua half --------------------------------------
  check("distance(self,self) === 0", sam_get_distance(uid, uid) === 0, sam_get_distance(uid, uid));
  check("entity_type of the player is 'player'", sam_get_entity_type(uid) === "player", sam_get_entity_type(uid));
  check("reads on a dead uid are null",
    sam_get_position_precise(999999999) == null && sam_get_scale(999999999) == null, "null");
  check("tick_rate is 50", sam_get_tick_rate() === 50, sam_get_tick_rate());
  check("world_bytes + free === 65536",
    sam_world_bytes() + sam_world_bytes_free() === 65536,
    sam_world_bytes() + " + " + sam_world_bytes_free());

  // ---- boundary, the crash the audit found -----------------------------------
  check("diggable(-1,-1) is false, not a crash", sam_is_tile_diggable(-1, -1) === false,
    String(sam_is_tile_diggable(-1, -1)));
  check("diggable(99999,99999) is false, not a crash", sam_is_tile_diggable(99999, 99999) === false,
    String(sam_is_tile_diggable(99999, 99999)));

  // ---- dice: the JS list is zero-indexed, so membership is the real test ------
  const list = ["alpha", "beta", "gamma"];
  const seen = {};
  let stray = 0;
  for (let i = 0; i < 300; i += 1) {
    const v = sam_random_from_list("Ljs", list);
    if (list.indexOf(v) < 0) { stray += 1; }
    seen[v] = true;
  }
  check("random_from_list only returns members (0-indexed array)", stray === 0, stray + " strays");
  check("random_from_list reaches every member", !!(seen.alpha && seen.beta && seen.gamma), "all three");

  let nulls = 0;
  const wseen = {};
  for (let i = 0; i < 500; i += 1) {
    const k = sam_random_weighted("Wjs", { a: 1, b: 2, c: 3 });
    if (k == null || k === undefined) { nulls += 1; } else { wseen[k] = true; }
  }
  check("random_weighted never returns null for a valid object", nulls === 0, nulls + "/500");
  check("random_weighted reaches every positive weight", !!(wseen.a && wseen.b && wseen.c), "a,b,c");

  let zeroHit = 0;
  for (let i = 0; i < 200; i += 1) {
    if (sam_random_weighted("Zjs", { keep: 1, never: 0 }) === "never") { zeroHit += 1; }
  }
  check("random_weighted never draws a zero weight", zeroHit === 0, zeroHit + "/200");

  let outOfRange = 0;
  for (let i = 0; i < 300; i += 1) {
    const f = sam_random_float("Fjs");
    if (f < 0 || f > 1) { outOfRange += 1; }
  }
  check("random_float stays within 0..1", outOfRange === 0, outOfRange + " out of range");

  // ---- hand the Lua half something to compare against ------------------------
  // Same machine, same moment, so these must match exactly. Any difference is a real
  // divergence between the two runtimes rather than a timing artefact.
  const bounds = sam_get_playable_bounds();
  sam_set_player_data(player, "batch1_js_seed", sam_get_map_seed());
  sam_set_player_data(player, "batch1_js_tickrate", sam_get_tick_rate());
  sam_set_player_data(player, "batch1_js_bounds", String(bounds[0]));

  sam_log("================================================");
  sam_log("BATCH 1 JAVASCRIPT RESULT: " + pass + " passed, " + fail + " FAILED");
  failures.forEach(n => sam_log("  failed: " + n));
  sam_set_player_data(player, "batch1_js_result", pass + "/" + fail);
  sam_log("================================================");
}

function on_event(e) {
  if (e.name === "game.on_level_entered" && e.floor != null && e.floor !== undefined) {
    run(e.player || 0);
  }
}
