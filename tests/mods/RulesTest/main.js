// RulesTest, the JavaScript half.
//
// Shorter than the Lua half on purpose. Its job is the part the Lua half cannot do:
//
//   1. prove the JS twin of each rules function reaches the SAME shared tables and the same
//      engine seams, read back through the engine's own functions, and
//   2. exercise the failures that only exist in JavaScript. QuickJS will turn "eleven" into a
//      number and report success; Lua raises on the same call. A writer that accepted it would
//      store a +0 modifier and say yes.
//
// It runs fifty ticks after the floor is entered, between the Lua half's pass 1 and pass 2, so
// the two never touch the tables at the same moment. It leaves one "yes" or "no" per group of
// checks in per-player data, and the Lua half reads them back in pass 2. It also answers the Lua
// half's requests to veto or rewrite one effect, so the gate is checked from this side too.

let pass = 0, fail = 0;
const failures = [];

function check(name, ok, saw) {
	if (ok) { pass++; sam_log("PASS  [js] " + name + "   (" + saw + ")"); }
	else { fail++; failures.push(name); sam_log("FAIL  [js] " + name + "   (" + saw + ")"); }
}

function flag(key, ok) { sam_set_player_data(0, key, ok ? "yes" : "no"); }

function tilesAround(px, py, wanted) {
	const found = [];
	for (let r = 1; r <= 6; r++) {
		for (let dx = -r; dx <= r; dx++) {
			for (let dy = -r; dy <= r; dy++) {
				if (Math.abs(dx) !== r && Math.abs(dy) !== r) { continue; }
				if (sam_is_spawnable(px + dx, py + dy)) {
					found.push({ x: px + dx, y: py + dy });
					if (found.length >= wanted) { return found; }
				}
			}
		}
	}
	return found;
}

function run(player) {
	sam_log("======== rules checks: the JS half ========");
	const me = sam_get_player_uid(player);
	if (me == null || me === undefined) { sam_log("FAIL  [js] no player uid"); return; }

	// ---- a modifier, read back through the engine -----------------------------------------
	const s0 = sam_get_effective_stat(me, "STR");
	const added = sam_add_stat_modifier(player, "STR", "js_a", 2) === true;
	const s1 = sam_get_effective_stat(me, "STR");
	const m = sam_get_stat_modifier(player, "STR", "js_a");
	const removed = sam_remove_stat_modifier(player, "js_a");
	const s2 = sam_get_effective_stat(me, "STR");
	const modOk = added && s1 === s0 + 2 && removed === 1 && s2 === s0;
	check("ROUND TRIP add, read through the engine, remove", modOk, s0 + " -> " + s1 + " -> " + s2);
	flag("rulestest_js_mod", modOk);

	const readOk = m != null && typeof m === "object" && m.add === 2 && m.multiply === 1
		&& sam_get_stat_modifier(player, "STR", "js_never") == null;
	check("READBACK an object for a present id, null for a missing one", readOk, JSON.stringify(m));
	flag("rulestest_js_readback", readOk);

	// ---- the JavaScript-only failure --------------------------------------------------------
	const c1 = sam_add_stat_modifier(player, "STR", "js_x", "eleven") === false;
	const c2 = sam_add_stat_modifier(player, "STR", "js_x", 0, "twice") === false;
	const c3 = sam_add_stat_modifier("zero", "STR", "js_x", 1) === false;
	const c4 = sam_get_stat_modifier(player, "STR", "js_x") == null && sam_get_effective_stat(me, "STR") === s0;
	const coerceOk = c1 && c2 && c3 && c4;
	check("REGRESSION a non-numeric amount, multiplier or slot is refused rather than coerced",
		coerceOk, [c1, c2, c3, c4].join(" / "));
	flag("rulestest_js_coerce", coerceOk);

	// ---- integers, the other JavaScript-only failure -----------------------------------------
	// (int32_t) turned 5e9 into INT_MIN, 2.5 into 2, and a boolean player into "every player".
	// Lua raises on all of these; this side has to refuse them rather than guess.
	sam_add_stat_modifier(player, "STR", "js_keep", 1);
	const n1 = sam_clear_stat_modifiers(true) == null
		&& sam_clear_stat_modifiers("zero") == null
		&& sam_get_stat_modifier(player, "STR", "js_keep") != null;
	sam_remove_stat_modifier(player, "js_keep");
	const exp0 = sam_get_stat(player, "EXP");
	const n2 = sam_grant_xp(player, 5e9) == null && sam_get_stat(player, "EXP") === exp0;
	const n3 = sam_set_xp_curve(-1, 5e9) === false && sam_get_xp_threshold(0) === 100;
	const n4 = sam_add_stat_modifier(2.5, "STR", "js_x", 1) === false;
	const intsOk = n1 && n2 && n3 && n4;
	check("REGRESSION a boolean, a fraction or a number past 32 bits is refused, never wrapped",
		intsOk, [n1, n2, n3, n4].join(" / "));
	flag("rulestest_js_ints", intsOk);

	// ---- an immunity, on and off -------------------------------------------------------------
	const i1 = sam_set_immunity(player, "SLOW") === true;
	const i2 = sam_is_immune(me, "SLOW") === true;
	const i3 = sam_set_immunity(player, "SLOW", false) === true;
	const i4 = sam_is_immune(me, "SLOW") === false;
	const immOk = i1 && i2 && i3 && i4;
	check("ROUND TRIP an immunity on and off", immOk, [i1, i2, i3, i4].join(" / "));
	flag("rulestest_js_imm", immOk);

	// ---- the XP curve -----------------------------------------------------------------------
	const lvl = sam_get_stat(player, "LVL");
	const x1 = sam_get_xp_threshold(lvl) === 100;
	const x2 = sam_set_xp_curve(-1, 60) === true && sam_get_xp_threshold(lvl) === 60;
	const x3 = sam_set_xp_curve(lvl, 0) === false && sam_get_xp_threshold(lvl) === 60;
	const x4 = sam_clear_xp_curve() === 1 && sam_get_xp_threshold(lvl) === 100;
	const xpOk = x1 && x2 && x3 && x4;
	check("the XP curve sets, reads, refuses a 0 and clears", xpOk, [x1, x2, x3, x4].join(" / "));
	flag("rulestest_js_xp", xpOk);

	// ---- a player is not a monster ----------------------------------------------------------
	const r1 = sam_add_monster_stat_modifier(me, "STR", "js_x", 1) === false;
	const r2 = sam_set_monster_immunity(me, "CONFUSED") === false;
	const refuseOk = r1 && r2 && sam_get_effective_stat(me, "STR") === s0;
	check("BOUNDARY both monster writers refuse a player's uid", refuseOk, r1 + " / " + r2);
	flag("rulestest_js_refuse", refuseOk);

	// ---- a monster's AC, which AC() reaches through a stat block alone ---------------------
	let monsterOk = false;
	const pos = sam_get_position(me);
	const px = pos ? (pos[0] !== undefined ? pos[0] : pos.x) : undefined;
	const py = pos ? (pos[1] !== undefined ? pos[1] : pos.y) : undefined;
	const spots = (px !== undefined) ? tilesAround(px, py, 1) : [];
	const rat = spots.length ? sam_spawn_monster(spots[0].x, spots[0].y, "rat") : null;
	if (rat != null && rat !== undefined) {
		const ac0 = sam_get_ac(rat);
		const took = sam_add_monster_stat_modifier(rat, "AC", "js_ac", 4) === true;
		const ac1 = sam_get_ac(rat);
		const back = sam_remove_monster_stat_modifier(rat, "js_ac") === 1;
		const ac2 = sam_get_ac(rat);
		monsterOk = took && ac1 === ac0 + 4 && back && ac2 === ac0;
		check("REGRESSION a monster's AC modifier reaches the engine's AC", monsterOk, ac0 + " -> " + ac1 + " -> " + ac2);
		sam_remove_entity(rat);
	} else {
		check("a rat could be spawned for the monster check", false, "no room or no rat");
	}
	flag("rulestest_js_monster", monsterOk);

	sam_set_player_data(0, "rulestest_js_ran", "yes");
	sam_log("RULES [js] RESULT: " + pass + " passed, " + fail + " FAILED");
	for (const n of failures) { sam_log("  [js] failed: " + n); }
	sam_set_player_data(0, "rulestest_js_result", pass + "/" + fail);
}

function on_event(e) {
	// The Lua half asks, through per-player data, for this side to veto or rewrite one effect on
	// one creature. Everything else passes straight through.
	if (e.name === "on_before_effect_applied") {
		const mode = sam_get_player_data(0, "rulestest_js_mode");
		if (!mode || mode === "off") { return; }
		if (e.uid !== Number(sam_get_player_data(0, "rulestest_js_uid"))) { return; }
		if (String(e.effect_name).toUpperCase() !== "CONFUSED") { return; }
		if (mode === "veto") { return false; }
		if (mode === "dur") { e.duration_ticks = 77; }
		return;
	}

	if (e.name === "game.on_level_entered" && e.floor !== undefined && e.floor != null) {
		// Once per floor per run: the engine fires this once per connected player, and per-player
		// data is wiped on a new run, so the next character's floor 1 runs again.
		const key = "rulestest_js_ran_" + e.floor;
		if (sam_get_player_data(0, key) === "1") { return; }
		sam_set_player_data(0, key, "1");
		pass = 0; fail = 0; failures.length = 0;
		const p = e.player || 0;
		sam_set_timer("rulestest_js_run", 50, function () { run(p); });
	}
}
