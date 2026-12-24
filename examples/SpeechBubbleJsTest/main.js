// Speech Bubble JS Test: the JavaScript twin of SpeechBubbleTest.
//
//   tools/run_mod_test.sh SpeechBubbleJsTest      ->  PASS, exit code 0

var pass = 0, fail = 0;
function check(name, got, want) {
	if (got === want) { pass++; } else { fail++; }
	sam_log((got === want ? "PASS  " : "FAIL  ") + name + "   (" + got + ")");
}

// A missing function is a failed check, not a script error.
function show(player, uid, text) {
	if (typeof sam_show_speech_bubble !== "function") { return "no such function"; }
	return sam_show_speech_bubble(player, uid, text);
}

function spawnNear(name) {
	var pos = sam_get_position(sam_get_player_uid(0));
	var px = pos.x !== undefined ? pos.x : pos[0], py = pos.y !== undefined ? pos.y : pos[1];
	var around = [[2, 0], [-2, 0], [0, 2], [0, -2], [1, 1], [-1, -1]];
	for (var i = 0; i < around.length; i++) {
		var uid = sam_spawn_monster(px + around[i][0], py + around[i][1], name);
		if (uid) { return uid; }
	}
	return 0;
}

var ticksLeft = -1, step = 0, human = 0, gone = 0;

var steps = [
	function () {
		human = spawnNear("human");
		gone = spawnNear("rat");
		if (gone) { sam_remove_entity(gone); }
		return 10;
	},
	function () {
		check("a bubble is shown", show(0, human, "Good day."), true);
		check("it can be shown again at once", show(0, human, "Excuse me."), true);
		check("a %s in the text is harmless", show(0, human, "100% %s %n %d"), true);
		check("a long text is shown", show(0, human, "word ".repeat(400)), true);
		check("a creature that is gone is refused", show(0, gone, "Good day."), false);
		check("uid 0 is refused", show(0, 0, "Good day."), false);
		check("an empty text is refused", show(0, human, ""), false);
		check("a missing text is refused", show(0, human), false);
		check("a null text is refused", show(0, human, null), false);
		check("an empty player slot is refused", show(3, human, "Good day."), false);
		check("a player that cannot exist is refused", show(9, human, "Good day."), false);
		check("a negative player is refused", show(-1, human, "Good day."), false);
		return 100;   // the bubbles are drawn meanwhile: a crash there fails the run
	},
	function () {
		sam_log("SPEECH BUBBLE JS RESULT: " + pass + " passed, " + fail + " FAILED");
		sam_test_done(pass, fail);
		return 100000;
	}
];

function on_event(e) {
	if (e.name === "game.on_game_start" && e.player === 0 && ticksLeft < 0) { ticksLeft = 50; }
}

function on_tick() {
	if (ticksLeft < 0) { return; }
	if (--ticksLeft > 0) { return; }
	if (step < steps.length) { ticksLeft = steps[step++](); }
}
