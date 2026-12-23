// Pocket JS Test: the JavaScript twin of PocketTest, for the calls themselves. What Barony's own creatures do
// with a kept item, the 200 random moves and the floor change are only in the Lua test: no script runs there.
//
//   tools/run_mod_test.sh PocketJsTest

var pass = 0, fail = 0, clock = -1, a = 0, b = 0;
function check(name, good, saw) {
	if (good) { pass++; } else { fail++; }
	sam_log((good ? "PASS  " : "FAIL  ") + name + "   (" + saw + ")");
}
function inv(uid) { return sam_monster_get_inventory(uid) || { pockets: [], worn: {} }; }
function pocket(uid, item) { return inv(uid).pockets.filter(function (it) { return it.uid === item; })[0]; }
function put(uid, name, count, status, beatitude) { return sam_add_item_to_container(uid, name, count || 1, status === undefined ? 4 : status, beatitude || 0); }
function spawnNear() {
	var p = sam_get_position(sam_get_player_uid(0));
	var px = p.x !== undefined ? p.x : p[0], py = p.y !== undefined ? p.y : p[1];
	for (var far = 2; far < 7; far++) {
		var at = [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1]];
		for (var i = 0; i < at.length; i++) {
			var uid = sam_spawn_monster(px + at[i][0] * far, py + at[i][1] * far, "human");
			if (uid) { return uid; }
		}
	}
}

function run() {
	[a, b].forEach(function (m) { inv(m).pockets.forEach(function (it) { sam_remove_item_from_container(m, it.type, it.count); }); });
	var plate = put(a, "STEEL_BREASTPIECE"), sword = put(a, "IRON_SWORD");
	check("ac is the engine's number", pocket(a, plate).ac === 4 && pocket(a, plate).attack === undefined, pocket(a, plate).ac);
	check("a sword has attack and no ac", pocket(a, sword).attack > 0 && pocket(a, sword).ac === undefined, pocket(a, sword).attack);
	check("a new item is not kept", pocket(a, sword).keep === false);
	check("keep on", sam_monster_keep_item(a, sword, true).ok === true && pocket(a, sword).keep === true);
	check("no flag: undefined, nothing changed", sam_monster_keep_item(a, sword) === undefined && pocket(a, sword).keep === true);
	check("not_in_pockets", sam_monster_keep_item(a, 987654, true).reason === "not_in_pockets");

	sam_monster_equip(a, "helmet", "IRON_HELM", 0, 1, 1);
	var scroll = put(a, "SCROLL_REPAIR", 3);
	check("a scroll without a slot: bad_slot", sam_monster_use_item(a, scroll).reason === "bad_slot");
	check("null is no slot either", sam_monster_use_item(a, scroll, null).reason === "bad_slot");
	check("it reads it", sam_monster_use_item(a, scroll, "helmet").ok === true && inv(a).worn.helmet.status === 3, inv(a).worn.helmet.status);
	check("two scrolls are left", pocket(a, scroll).count === 2);

	var moved = sam_move_ally_item(a, b, sword);
	check("the whole stack: same uid, still kept", moved.ok === true && moved.item_uid === sword && pocket(b, sword).keep === true && !pocket(a, sword), moved.reason);
	moved = sam_move_ally_item(a, b, scroll, 1);
	check("a part: a new uid", moved.ok === true && moved.item_uid !== scroll && pocket(b, moved.item_uid).count === 1 && pocket(a, scroll).count === 1);
	check("null is the whole stack", sam_move_ally_item(a, b, scroll, null).ok === true && !pocket(a, scroll));
	check("a count that is not a number: bad_count", sam_move_ally_item(a, b, plate, "two").reason === "bad_count");
	check("a negative count: bad_count", sam_move_ally_item(a, b, plate, -0.5).reason === "bad_count");
	check("same_ally", sam_move_ally_item(a, a, plate).reason === "same_ally");
}

function on_event(e) {
	if (e.name === "game.on_game_start" && e.player === 0 && clock < 0) { clock = 0; }
}
function on_tick() {
	if (clock < 0) { return; }
	clock++;
	if (clock === 50) {
		a = spawnNear(); b = spawnNear();
		check("two allies", a && b && sam_make_follower(0, a) && sam_make_follower(0, b), a + " " + b);
	}
	if (clock === 100) {
		try { run(); } catch (err) { check("the test ran", false, err); }
		sam_log("POCKET JS RESULT: " + pass + " passed, " + fail + " FAILED");
		sam_test_done(pass, fail);
	}
}
