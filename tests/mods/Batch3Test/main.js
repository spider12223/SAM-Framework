// Batch3Test, the JavaScript half.
//
// Shorter than the Lua half on purpose. Its job is the part the Lua half cannot do:
//
//   1. prove the JS twin of each batch-3 function exists and answers the same way, and
//   2. exercise the failures that only exist in JavaScript. QuickJS coerces anything to a
//      number and reports success, so sam_set_entity_size(uid, "big") used to become a size
//      of 0, which is the "nothing collides with this" branch. Lua raises on that input, so
//      no Lua test can ever see this class of bug.
//
// It leaves what it found in per-player data; the Lua half reads those back in its second
// pass and compares, so the two runtimes are checked against each other and not only against
// themselves.

let pass = 0, fail = 0;
const failures = [];

function check(name, ok, saw) {
	if (ok) { pass++; sam_log("PASS  [js] " + name + "   (" + saw + ")"); }
	else { fail++; failures.push(name); sam_log("FAIL  [js] " + name + "   (" + saw + ")"); }
}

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
	sam_log("======== batch 3 checks: the JavaScript half ========");
	sam_set_player_data(player, "batch3_js_ran", "yes");

	const me = sam_get_player_uid(player);
	if (me == null || me === undefined) { sam_log("FAIL  [js] no player uid"); return; }
	const pos = sam_get_position(me);
	if (!Array.isArray(pos)) { sam_log("FAIL  [js] no player position"); return; }
	const px = pos[0], py = pos[1];

	// -------------------------------------------------- sam_can_stand
	check("REGRESSION can_stand is false off the map, where checkObstacle answers CLEAR",
		sam_can_stand(me, -1, -1) === false, "(-1,-1)");
	sam_set_player_data(player, "batch3_js_offmap", sam_can_stand(me, -1, -1) === false ? "false" : "true");
	check("IDENTITY you can stand where you are already standing",
		sam_can_stand(me, px, py) === true, px + "," + py);

	// -------------------------------------------------- props of our own to write to
	const spots = clearTileNear(px, py, 2);
	if (spots.length < 2) { sam_log("FAIL  [js] no clear tiles nearby"); return; }
	const portal = sam_spawn_portal(spots[0].x, spots[0].y);
	const rat = sam_spawn_monster(spots[1].x, spots[1].y, "rat");
	check("a portal and a monster were spawned to test on",
		portal != null && rat != null, portal + " / " + rat);
	if (portal == null || rat == null) { return; }

	// -------------------------------------------------- what only JavaScript can get wrong
	//
	// Every one of these used to be accepted, because JS_ToInt32 turns the argument into a
	// number and tells the caller it succeeded. The size case is the dangerous one: 0 is
	// "nothing collides with this", so sam_set_entity_size(uid, "big") made the thing
	// intangible and said it had worked.
	const sizeBefore = sam_get_entity_size(portal);
	check("REGRESSION set_entity_size with the string \"big\" is refused, not read as 0",
		sam_set_entity_size(portal, "big") === false, "\"big\"");
	check("REGRESSION set_entity_size with NaN is refused", sam_set_entity_size(portal, NaN) === false, "NaN");
	check("REGRESSION set_entity_size with no size at all is refused",
		sam_set_entity_size(portal) === false, "no second argument");
	check("...and none of those changed the size",
		JSON.stringify(sam_get_entity_size(portal)) === JSON.stringify(sizeBefore),
		JSON.stringify(sam_get_entity_size(portal)));
	check("REGRESSION set_elevation with a garbage z is refused, not read as 0",
		sam_set_elevation(portal, "up") === false, "\"up\"");
	check("REGRESSION apply_force with a garbage angle is refused",
		sam_apply_force(rat, 1.0, "east") === false, "\"east\"");

	// -------------------------------------------------- the same answers as the Lua half
	check("ROUND-TRIP set_entity_size reads back through get_entity_size",
		sam_set_entity_size(portal, 6) === true && sam_get_entity_size(portal)[0] === 6, "6");
	sam_set_entity_size(portal, 200);
	const clamped = sam_get_entity_size(portal)[0];
	check("REGRESSION a size past 127 is clamped, not wrapped negative on the wire",
		clamped === 127, String(clamped));
	sam_set_player_data(player, "batch3_js_sizeclamp", String(clamped));
	sam_set_entity_size(portal, 4);

	check("REGRESSION set_elevation refuses a monster, whose height is rewritten every frame",
		sam_set_elevation(rat, -8) === false, "monster");
	sam_set_elevation(portal, -8);
	const pz = sam_get_position_precise(portal);
	check("ROUND-TRIP set_elevation on a prop reads back",
		Array.isArray(pz) && Math.abs(pz[2] + 8) < 0.001, Array.isArray(pz) ? String(pz[2]) : "null");
	sam_set_elevation(portal, 0);

	check("ROUND-TRIP a flag written is a flag read back",
		sam_set_entity_flag(portal, "PASSABLE", true) === true
			&& sam_get_entity_flag(portal, "PASSABLE") === true, "PASSABLE on");
	// REGRESSION: null, not false. In JavaScript `if (flag)` on a false and on a null take the
	// same branch, so this one is only visible with a strict comparison, which is exactly why
	// it needs a test rather than a glance.
	const bad = sam_get_entity_flag(portal, "SPARKLY");
	check("REGRESSION an unknown flag name reads null, never false", bad == null, String(bad));
	sam_set_player_data(player, "batch3_js_badflag", bad == null ? "null" : String(bad));
	check("a flag with its own function is refused here",
		sam_set_entity_flag(portal, "INVISIBLE", true) === false, "INVISIBLE");
	check("a missing on/off value is refused, not guessed",
		sam_set_entity_flag(portal, "PASSABLE") === false, "no third argument");

	// The FIRE checks live in the second pass, and the first run of this test is why: a
	// monster's species init is what sets BURNABLE and it runs on the monster's FIRST tick,
	// not at spawn. A rat spawned two lines ago is not burnable yet, and sam_set_on_fire was
	// right to refuse it. Nothing that touches a monster's initialised state can run in the
	// frame that spawned it.

	const before = sam_get_position_precise(portal);
	const moved = sam_move_entity(portal, 0.5, 0);
	const after = sam_get_position_precise(portal);
	check("IDENTITY the distance move_entity reports is the distance it actually went",
		typeof moved === "number" && Array.isArray(before) && Array.isArray(after)
			&& Math.abs(moved * 16.0 - (after[0] - before[0])) < 0.01,
		moved + " tiles");
	check("REGRESSION a shared engine marker uid is refused, not resolved to a gib",
		sam_move_entity(0, 1, 1) == null, "uid 0");

	// The KNOCKBACK effect is the binding's precondition, not its result -- it is set before any
	// velocity is written, so asserting it proves nothing. Read the velocity back, off-axis, so a
	// swapped cos/sin or a negated angle is caught too.
	const ang = 0.5;
	const shoved = sam_apply_force(rat, 1.2, ang);
	const vel = sam_get_velocity(rat);
	check("CONSEQUENCE shoving a monster knocks it back AND moves it that exact way",
		shoved === true && sam_monster_has_effect(rat, "KNOCKBACK") === true
			&& Array.isArray(vel)
			&& Math.abs(vel[0] - Math.cos(ang) * 1.2) < 0.01
			&& Math.abs(vel[1] - Math.sin(ang) * 1.2) < 0.01,
		Array.isArray(vel) ? vel[0] + "," + vel[1] : String(vel));
	check("REGRESSION apply_force refuses an entity nothing can push (a decorative portal)",
		sam_apply_force(portal, 1.0, 0.0) === false, "portal");

	// -------------------------------------------------- damage immunity, the strongest check
	const hp0 = sam_get_monster_stat(rat, "HP");
	sam_deal_damage(rat, 1);
	const hp1 = sam_get_monster_stat(rat, "HP");
	check("BASELINE damage to an ordinary monster reduces its health", hp1 < hp0, hp0 + " -> " + hp1);
	sam_set_damage_immune(rat, true);
	check("immunity reads back", sam_is_damage_immune(rat) === true, "on");
	sam_deal_damage(rat, 1);
	const hp2 = sam_get_monster_stat(rat, "HP");
	check("CONSEQUENCE an immune monster takes the hit and loses no health", hp2 === hp1, hp1 + " -> " + hp2);
	sam_set_player_data(player, "batch3_js_immune", hp2 === hp1 ? "held" : "leaked");
	sam_set_damage_immune(rat, false);
	sam_deal_damage(rat, 1);
	check("CONSEQUENCE turning it off lets damage through again",
		sam_get_monster_stat(rat, "HP") < hp2, hp2 + " -> " + sam_get_monster_stat(rat, "HP"));

	// -------------------------------------------------- the repairs to shipped functions
	check("REGRESSION set_scale refuses a shared engine marker uid",
		sam_set_scale(0, 1.5) === false, "uid 0");
	// REGRESSION: a scale of 0 used to become 1.0 -- FULL SIZE -- silently, with a true return.
	check("REGRESSION a scale of 0 is refused, not quietly turned into full size",
		sam_set_scale(portal, 0) === false, "0");
	check("REGRESSION set_damage_immune refuses a prop: modHP does not govern its health",
		sam_set_damage_immune(portal, true) === false, "portal");
	check("REGRESSION set_position with only a uid is refused, not read as tile (0,0)",
		sam_set_position(portal) === false, "no tile");
	check("REGRESSION set_visible with the flag left out is refused",
		sam_set_visible(portal) === false, "no second argument");
	sam_set_player_data(player, "batch3_js_novisarg",
		sam_set_visible(portal) === false ? "refused" : "accepted");
	check("REGRESSION reading a position from uid 0 gives null, not a gib's position",
		sam_get_position(0) == null, String(sam_get_position(0)));

	// -------------------------------------------------- the deferred removal
	const doomed = portal;
	check("remove_entity accepts the portal", sam_remove_entity(doomed) === true, "queued");
	check("REGRESSION the removal is deferred: still readable this frame",
		sam_get_entity_type(doomed) != null, String(sam_get_entity_type(doomed)));

	sam_set_timer("batch3_js_phase2", 100, function () {
		check("REGRESSION the queued removal really happened by the next pass",
			sam_get_entity_type(doomed) == null, String(sam_get_entity_type(doomed)));

		// Fire, now that the rat has had a frame to run its own setup.
		check("a spawned monster IS burnable once it has had one frame to set itself up",
			sam_get_entity_flag(rat, "BURNABLE") === true,
			String(sam_get_entity_flag(rat, "BURNABLE")));
		check("CONSEQUENCE setting a monster on fire really sets the BURNING flag",
			sam_set_on_fire(rat) === true && sam_get_entity_flag(rat, "BURNING") === true, "lit");
		check("REGRESSION lighting something already alight answers true, not the engine's false",
			sam_set_on_fire(rat) === true, "second call");
		sam_set_on_fire(rat, false);
		check("CONSEQUENCE putting it out really clears the flag",
			sam_get_entity_flag(rat, "BURNING") === false, "out");

		sam_remove_entity(rat);
		sam_log("BATCH 3 [js] RESULT: " + pass + " passed, " + fail + " FAILED");
		for (const n of failures) { sam_log("  [js] failed: " + n); }
		sam_set_player_data(player, "batch3_js_result", pass + "/" + fail);
	});

	sam_log("---- [js] pass 1: " + pass + " passed, " + fail + " failed ----");
}

let ranFloor = null;

function on_event(e) {
	if (e.name === "game.on_level_entered" && e.floor !== undefined && e.floor != null) {
		// Fired once per connected player by the engine, so this used to run N times per floor
		// and the module-level counters accumulated across floors too.
		if (ranFloor === e.floor) { return; }
		ranFloor = e.floor;
		pass = 0; fail = 0; failures.length = 0;
		run(e.player || 0);
	}
}
