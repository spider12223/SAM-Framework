// Batch4Test, the JavaScript half.
//
// Shorter than the Lua half on purpose. Its job is the part the Lua half cannot do:
//
//   1. prove the JS twin of each combat function exists and answers the SAME way, and
//   2. exercise the failures that only exist in JavaScript. QuickJS coerces anything to a
//      number and reports success, so a wrong argument that Lua raises on quietly becomes 0
//      here. Every argument below goes through the batch's shared checkers for that reason,
//      and this half is where a gap in them would show.
//
// It leaves what it found in per-player data; the Lua half reads those back in its second pass
// and compares, so the two runtimes are checked against each other and not only against
// themselves.

let pass = 0, fail = 0;
const failures = [];

function check(name, ok, saw) {
	if (ok) { pass++; sam_log("PASS  [js] " + name + "   (" + saw + ")"); }
	else { fail++; failures.push(name); sam_log("FAIL  [js] " + name + "   (" + saw + ")"); }
}

function isnum(v) { return typeof v === "number" && !isNaN(v); }

function clearTileNear(px, py, wanted) {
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
	sam_log("======== batch 4 combat checks: the JS half ========");

	const me = sam_get_player_uid(player);
	if (me == null || me === undefined) { sam_log("FAIL  [js] no player uid"); return; }
	const pos = sam_get_position(me);
	if (!pos) { sam_log("FAIL  [js] no player position"); return; }
	const px = pos[0] !== undefined ? pos[0] : pos.x;
	const py = pos[1] !== undefined ? pos[1] : pos.y;

	// ---- the readers, cross-checked against the reader that already existed ----------------
	const hpA = sam_get_hp(me);
	const hpB = sam_get_stat(player, "HP");
	check("CROSS-CHECK sam_get_hp agrees with sam_get_stat", hpA === hpB, hpA + " vs " + hpB);
	sam_set_player_data(player, "batch4_js_hp_agrees", hpA === hpB ? "yes" : "no");

	check("sam_get_max_hp answers a number", isnum(sam_get_max_hp(me)), String(sam_get_max_hp(me)));
	check("sam_get_attack answers a number", isnum(sam_get_attack(me)), String(sam_get_attack(me)));
	check("sam_get_ranged_attack answers a number", isnum(sam_get_ranged_attack(me)), String(sam_get_ranged_attack(me)));
	check("sam_get_thrown_attack answers a number", isnum(sam_get_thrown_attack(me)), String(sam_get_thrown_attack(me)));
	check("sam_get_magic_resist answers a number", isnum(sam_get_magic_resist(me)), String(sam_get_magic_resist(me)));
	check("sam_get_regen_interval answers a number", isnum(sam_get_regen_interval(me)), String(sam_get_regen_interval(me)));
	check("sam_get_healring answers a number", isnum(sam_get_healring(me)), String(sam_get_healring(me)));

	check("BOUNDARY sam_get_hp refuses a shared engine marker uid",
		sam_get_hp(0) == null, String(sam_get_hp(0)));

	// The JavaScript-only failure. JS_ToFloat64 turns "eleven" into NaN and, left to itself,
	// reports success -- so an un-checked argument would become uid 0, which resolves to a
	// shared engine marker rather than nothing. Lua raises on this input, so no Lua test could
	// ever see it.
	check("REGRESSION a non-numeric uid is refused rather than coerced to 0",
		sam_get_hp("eleven") == null, String(sam_get_hp("eleven")));

	// ---- test monsters ---------------------------------------------------------------------
	const spots = clearTileNear(px, py, 2);
	if (spots.length < 2) { sam_log("FAIL  [js] no clear tiles near the player"); return; }
	const rat = sam_spawn_monster(spots[0].x, spots[0].y, "rat");
	if (rat == null || rat === undefined) { sam_log("FAIL  [js] could not spawn a rat"); return; }

	const portal = sam_spawn_portal(spots[1].x, spots[1].y);
	if (portal != null && portal !== undefined) {
		const propNull = sam_get_hp(portal) == null && sam_get_attack(portal) == null;
		check("REGRESSION a prop answers null rather than 0 health", propNull, String(sam_get_hp(portal)));
		sam_set_player_data(player, "batch4_js_prop_null", propNull ? "yes" : "no");
		sam_remove_entity(portal);
	} else {
		sam_set_player_data(player, "batch4_js_prop_null", "no");
	}

	// ---- damage types ----------------------------------------------------------------------
	const badType = sam_get_damage_resist(rat, "fire") == null
		&& sam_deal_damage_typed(rat, 5, "holy") == null;
	check("BOUNDARY an unknown damage type is refused in both readers", badType, "fire / holy");
	sam_set_player_data(player, "batch4_js_badtype", badType ? "yes" : "no");

	check("sam_get_damage_resist answers a number for a real type",
		isnum(sam_get_damage_resist(rat, "sword")), String(sam_get_damage_resist(rat, "sword")));

	// ---- the parry window, round-tripped ---------------------------------------------------
	sam_set_parry(player, 60);
	const parryOn = sam_is_parrying(player) === true;
	sam_set_parry(player, 0);
	const parryOff = sam_is_parrying(player) === false;
	check("ROUND TRIP the parry window opens and closes", parryOn && parryOff,
		parryOn + " / " + parryOff);
	sam_set_player_data(player, "batch4_js_parry", (parryOn && parryOff) ? "yes" : "no");

	// ---- a contribution with no window must SAY so -----------------------------------------
	const noHook = sam_add_damage_multiplier(0.5) === false;
	check("REGRESSION sam_add_damage_multiplier refuses to vanish outside its hook", noHook, "refused");
	sam_set_player_data(player, "batch4_js_nohook", noHook ? "yes" : "no");

	// ---- heal and mana, the two verbs that had no relative form before ----------------------
	sam_deal_damage(rat, 3);
	const beforeHeal = sam_get_hp(rat);
	const healed = sam_heal(rat, 3);
	check("CONSEQUENCE sam_heal raised health and reported what landed",
		healed === sam_get_hp(rat) - beforeHeal && sam_get_hp(rat) > beforeHeal,
		beforeHeal + " -> " + sam_get_hp(rat));

	const mp0 = sam_get_stat(player, "MP");
	if (mp0 >= 2) {
		check("CONSEQUENCE sam_mod_mp took mana and reported the new total",
			sam_mod_mp(me, -2) === mp0 - 2, String(sam_get_stat(player, "MP")));
		sam_mod_mp(me, 2);
		check("CONSEQUENCE sam_consume_mp refuses what it cannot afford and takes nothing",
			sam_consume_mp(me, mp0 + 1000) === false && sam_get_stat(player, "MP") === mp0,
			String(sam_get_stat(player, "MP")));
	}

	// ---- the species override, which had NO JS coverage at all -----------------------------
	// The Lua half calls this the most important function in the batch and the JS twin was never
	// called once, so a broken twin would have produced a clean green run. Both directions, for
	// the same reason as the Lua half: downward alone is ambiguous against the engine's floor.
	const resistBefore = sam_get_damage_resist(rat, "sword");
	sam_set_species_damage_resist("rat", "sword", 0.25);
	const resistDown = sam_get_damage_resist(rat, "sword");
	sam_set_species_damage_resist("rat", "sword", 2.0);
	const resistUp = sam_get_damage_resist(rat, "sword");
	const removed = sam_clear_species_damage_resist("rat", "sword");
	const resistBack = sam_get_damage_resist(rat, "sword");
	const speciesOk = isnum(resistBefore) && resistDown < resistBefore && resistUp > resistBefore
		&& removed === 1 && Math.abs(resistBack - resistBefore) < 0.0001;
	check("REGRESSION the species override moves BOTH ways and undoes cleanly",
		speciesOk, resistBefore + " -> " + resistDown + " / " + resistUp + " -> " + resistBack);
	sam_set_player_data(player, "batch4_js_species", speciesOk ? "yes" : "no");
	check("BOUNDARY an unknown species is refused",
		sam_set_species_damage_resist("wyvern", "sword", 0.5) === false, "wyvern");
	sam_clear_species_damage_resist();

	// ---- the mana readers and the dangerous drain ------------------------------------------
	const mpNow = sam_get_mp(me);
	const manaReadOk = mpNow === sam_get_stat(player, "MP")
		&& sam_get_max_mp(me) === sam_get_stat(player, "MAXMP");
	check("CROSS-CHECK sam_get_mp and sam_get_max_mp agree with sam_get_stat",
		manaReadOk, mpNow + " / " + sam_get_max_mp(me));
	sam_set_player_data(player, "batch4_js_mana", manaReadOk ? "yes" : "no");
	if (isnum(mpNow) && mpNow >= 2) {
		const hpBeforeDrain = sam_get_hp(me);
		sam_drain_mp(me, 2, false);
		check("CONSEQUENCE an affordable sam_drain_mp takes mana and leaves health alone",
			sam_get_mp(me) === mpNow - 2 && sam_get_hp(me) === hpBeforeDrain,
			sam_get_mp(me) + " mp, " + sam_get_hp(me) + " hp");
		sam_mod_mp(me, 2);
	}

	// ---- aggro and the consequence verbs ---------------------------------------------------
	const rat2 = sam_spawn_monster(spots[1].x, spots[1].y, "rat");
	if (rat2 != null && rat2 !== undefined) {
		check("a rat can be pointed at another rat, and the uid reader agrees",
			sam_set_monster_target_uid(rat, rat2) === true && sam_get_monster_target_uid(rat) === rat2,
			String(sam_get_monster_target_uid(rat)));
		check("the player-index reader is still blind to a monster target, as documented",
			sam_get_monster_target(rat) === -1, String(sam_get_monster_target(rat)));
		check("BOUNDARY a monster cannot be told to hunt itself",
			sam_set_monster_target_uid(rat, rat) === false, "self");
		sam_remove_entity(rat2);
	}
	check("sam_gib throws a chunk off a real creature", sam_gib(rat) === true, "gibbed");
	check("BOUNDARY sam_break_armor answers false for a creature wearing nothing",
		sam_break_armor(rat) === false, "bare rat");
	check("BOUNDARY sam_revive_player refuses a player who is not dead",
		sam_revive_player(player) === false, "alive");

	sam_remove_entity(rat);
	sam_set_player_data(player, "batch4_js_ran", "yes");

	sam_log("BATCH 4 [js] RESULT: " + pass + " passed, " + fail + " FAILED");
	for (const n of failures) { sam_log("  [js] failed: " + n); }
	sam_set_player_data(player, "batch4_js_result", pass + "/" + fail);
}

let ranFloor = null;

function on_event(e) {
	if (e.name === "game.on_level_entered" && e.floor !== undefined && e.floor != null) {
		// Fired once per connected player by the engine, so this would otherwise run N times per
		// floor and the module-level counters would accumulate across floors too.
		if (ranFloor === e.floor) { return; }
		ranFloor = e.floor;
		pass = 0; fail = 0; failures.length = 0;
		run(e.player || 0);
	}
}
