// The same functions from JavaScript: tools/run_mod_test.sh TownTestJS --floor 1 --timeout 60
let pass = 0, fail = 0, phase = null, tick = 0;
function check(name, ok, saw) {
	if (ok) pass++; else fail++;
	sam_log((ok ? "PASS  " : "FAIL  ") + name + "   (" + saw + ")");
	if (!ok) sam_log("  failed: " + name);
}

function on_event(e) {
	if (e.name !== "game.on_level_entered") return;
	if (phase === null && e.floor === 1) { phase = "floor1"; tick = 0; }
	else if (phase === "leaving") { phase = "town"; tick = 0; }
}

function on_tick() {
	if (phase === null) return;
	tick++;
	if (phase === "floor1" && tick === 40) {
		const me = sam_get_player_uid(0), [px, py] = sam_get_position(me);
		check("a map nobody has is refused", sam_travel_to_map("no_such_map") === false);
		check("no name at all is refused", sam_travel_to_map() === false);
		check("an exit inside a wall is refused", sam_spawn_exit(0, 0) === null);
		check("an exit without a place is refused", sam_spawn_exit() === null);
		let uid = null;
		for (const d of [[1, 0], [0, 1], [-1, 0], [0, -1]]) {
			if (uid === null && sam_can_stand(me, px + d[0], py + d[1])) uid = sam_spawn_exit(Math.floor(px) + d[0], Math.floor(py) + d[1], { look: "gold_portal", label: "Out", secret: false });
		}
		check("an exit can be made", typeof uid === "number" && uid > 0, uid);
		check("a rule can be set and reads back", sam_set_map_flag("no_teleport") === true && sam_get_map_flags().no_teleport === true);
		check("and turned off", sam_set_map_flag("no_teleport", false) === true && sam_get_map_flags().no_teleport === false);
		check("a rule nobody has is refused", sam_set_map_flag("no_fun") === false);
		check("a picture the game has can be coloured", sam_set_ui_color("images/ui/HUD/hotbar/*", 0xFF33CCFF) === true);
		check("and given back", sam_set_ui_color("images/ui/HUD/hotbar/*", null) === true);
		check("a picture nobody has is refused", sam_set_ui_image("images/none.png", null) === false);
		let goblin = null;
		for (const d of [[2, 0], [0, 2], [-2, 0], [0, -2]]) goblin = goblin || sam_spawn_monster(Math.floor(px) + d[0], Math.floor(py) + d[1], "goblin");
		check("a creature can be made peaceful", goblin && sam_set_monster_allegiance(goblin, "peaceful") === true && sam_is_enemy(goblin, me) === false, goblin);
		check("the trip is accepted", sam_travel_to_map("minetown", { floor: 2, secret: false }) === true);
		phase = "leaving"; tick = 0;
	} else if (phase === "town" && tick === 40) {
		const l = sam_get_level_info();
		check("the town, as floor 2", l.map === "minetown" && l.floor === 2, l.map + " " + l.floor);
		sam_log(`TOWN JS RESULT: ${pass} passed, ${fail} FAILED`);
		sam_test_done(pass, fail);
	}
}
