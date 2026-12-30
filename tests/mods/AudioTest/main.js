// AudioTest, the JavaScript half: the same registry, answered the same way.
// Runs a second after the floor is entered and leaves one "yes"/"no" for the Lua half.

function run() {
	const sounds = sam_list_sounds();
	const music = sam_list_music();
	const checks = [
		Array.isArray(sounds) && sounds.indexOf("audiotest:beep") >= 0 && sounds.indexOf("audiotest:chime") >= 0,
		Array.isArray(music) && music.indexOf("audiotest:boss") >= 0 && music.indexOf("audiotest:floorsong") >= 0,
		sam_play_sound("beep") === true,
		sam_play_sound("audiotest:nope") === false,
		sam_stop_sound("nope") === 0,
		sam_play_music("nope") === false,
		(function () { const m = sam_get_music(); return m === null || typeof m === "string"; })(),
	];
	const ok = checks.every(Boolean);
	sam_log((ok ? "PASS  " : "FAIL  ") + "[js] the sound and music registry answers the same way from JavaScript   (" + checks.join(" / ") + ")");
	sam_set_player_data(0, "audiotest_js_ok", ok ? "yes" : "no");
	sam_set_player_data(0, "audiotest_js_ran", "yes");
}

function on_event(e) {
	if (e.name === "game.on_level_entered" && e.floor !== undefined && e.floor !== null) {
		const key = "audiotest_js_ran_" + e.floor;
		if (sam_get_player_data(0, key) === "1") { return; }
		sam_set_player_data(0, key, "1");
		sam_set_timer("audiotest_js_run", 50, function () { run(); });
	}
}
