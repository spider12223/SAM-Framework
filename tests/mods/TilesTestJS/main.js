// sam_tile_id from JavaScript, and what a game without any new tiles says.
let ticks = 0;
function on_tick() {
	if (++ticks !== 40) return;
	const checks = {
		"a tile of the game by name": sam_tile_id("GrayBrick") === 12,
		"one nobody has": sam_tile_id("atilesjs:nothing") === undefined && sam_tile_id("nothing") === undefined && sam_tile_id() === undefined,
		"the Mines are the game's own": sam_get_tile(0, 0).wall < 456 && sam_set_tile(0, 0, 1, 456) === false,
	};
	let fail = 0;
	for (const [name, ok] of Object.entries(checks)) { sam_log((ok ? "PASS  " : "FAIL  ") + name); if (!ok) fail++; }
	sam_test_done(3 - fail, fail);
}
