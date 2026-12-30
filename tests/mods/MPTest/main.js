// MPTest, the JavaScript half: the same two machines, answered by the other runtime.
//
// Both runtimes load on both machines and both receive every packet, so this half needs no
// timers and no second copy of the test. The Lua half sends ONE packet tagged "mpjs_probe" to
// the joiner; this file answers it from the joiner's JavaScript runtime, judges the answer on
// the host's JavaScript runtime, and leaves a single "yes"/"no" that the Lua half folds into
// its totals as the PARITY check. If the two runtimes disagree about who the joiner is, or
// about what a client may read, that check fails.
//
// WHEN IT IS ASKED MATTERS. This used to be probed at the very start of the run and then
// checked that "both machines read the same move speed". At that moment both machines held the
// default 1.0, so |1.0 - 1.0| < 0.01 was true however broken move-speed replication was: the
// whole feature could have been deleted and this still passed. The Lua half now asks AFTER it
// has set a multiplier, and tells this half which number to expect (want_spd in the packet), so
// the check is "the joiner's own runtime reads the multiplier the host set" and there is no
// constant here that can drift away from the Lua half.
//
// It deliberately changes nothing in the game: the Lua half owns the grants, the panels and
// the entity, and two runtimes racing to grant the same item would make both results useless.

const SOUND = "mptest:ping";

function parse(payload) {
	const out = {};
	String(payload === undefined || payload === null ? "" : payload).split(";").forEach(function (kv) {
		const i = kv.indexOf("=");
		if (i > 0) { out[kv.slice(0, i)] = kv.slice(i + 1); }
	});
	return out;
}

// What THIS machine's JavaScript runtime can see about its own player. `want` is echoed back
// so the host can judge against the number the Lua half actually set.
function snapshot(want) {
	const me = sam_local_player();
	const sounds = sam_list_sounds();
	const fields = [
		"lp=" + me,
		"host=" + (sam_is_host() ? 1 : 0),
		"snd=" + (Array.isArray(sounds) && sounds.indexOf(SOUND) >= 0 ? 1 : 0),
		// A host function on a client: refused, so this must be false.
		"sndplay=" + (sam_play_sound(SOUND) === true ? 1 : 0),
		// A client may read only its own player. Player 0 is the host. The refusal is undefined,
		// never 0: 0 is a real max HP, and `undefined <= 0` is false in JavaScript where
		// `null <= 0` and `0 <= 0` are both true, so only undefined cannot be mistaken for an
		// answer. String(undefined) is "undefined", which is what crosses in this field.
		"other=" + sam_get_stat(0, "MAXHP"),
		// The refusal must be undefined (what Lua's nil is in JavaScript), not an empty array.
		"invother=" + (sam_get_inventory(0) === undefined ? "undefined" : typeof sam_get_inventory(0)),
		"spd=" + sam_get_move_speed(me),
		"want=" + want,
	];
	return fields.join(";");
}

// Runs on the HOST, on the joiner's answer.
function judge(from, r) {
	const want = Number(r.want);
	const spd = Number(r.spd);
	const hostSpd = sam_get_move_speed(Number(from));
	const checks = [
		// The joiner's JavaScript runtime knows which player it is, and that it is not the host.
		[Number(r.lp) === Number(from), "the joiner's sam_local_player() is the slot the packet came from"],
		[r.host === "0", "sam_is_host() is false on the joiner"],
		[r.snd === "1", "the joiner has the mod's sound under the same name"],
		[r.sndplay === "0", "sam_play_sound is refused on the joiner"],
		[r.other === "undefined", "a client reading another player's stat is refused with no value at all (undefined, never 0)"],
		[r.invother === "undefined", "a client reading another player's backpack is refused with undefined, not an empty array"],
		// The value the host SET, read back by the other runtime on the other machine. Not
		// "the two agree": agreeing on the untouched default proves nothing.
		[want > 0 && Math.abs(spd - want) < 0.01,
			"the joiner's JavaScript runtime reads the multiplier the host set (wanted " + want + ", read " + spd + ")"],
		[Math.abs(hostSpd - want) < 0.01,
			"the host's own JavaScript runtime reads it too (read " + hostSpd + ")"],
		// Host-side JavaScript shapes the Lua half cannot check from Lua.
		[sam_is_host() === true, "sam_is_host() is true here"],
		[sam_local_player() === 0, "sam_local_player() is 0 here"],
		[sam_play_sound("mptest:nope") === false, "an unknown sound is refused"],
		[sam_world_load("mptest_never_stored") === undefined, "an unset world key reads as undefined"],
	];
	const bad = checks.filter(function (c) { return !c[0]; }).map(function (c) { return c[1]; });
	const ok = bad.length === 0;
	const why = ok ? "all " + checks.length + " agree" : bad.join(" / ");
	sam_log((ok ? "PASS  " : "FAIL  ") + "[js] the joiner's JavaScript runtime answered the same packet the same way   ("
		+ why + ")");
	sam_set_player_data(0, "mptest_js_ok", ok ? "yes" : "no");
	sam_set_player_data(0, "mptest_js_why", why);
	sam_set_player_data(0, "mptest_js_ran", "yes");
}

function on_event(e) {
	if (e.name !== "on_packet") { return; }

	if (e.tag === "mpjs_probe" && !sam_is_host()) {
		const q = parse(e.payload);
		sam_log("mptest: [js] the host asked this joiner to report (expecting move speed " + q.want_spd + ")");
		sam_send_packet(0, "mpjs_report", snapshot(q.want_spd));
		return;
	}
	if (e.tag === "mpjs_report" && sam_is_host()) {
		judge(e.from, parse(e.payload));
	}
}
