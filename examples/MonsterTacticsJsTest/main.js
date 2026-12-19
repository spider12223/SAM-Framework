// Monster Tactics JS Test: the JavaScript twin of MonsterTacticsTest.
//
//   tools/run_mod_test.sh MonsterTacticsJsTest --orders 100:wait,300:move,600:attack,760:follow
//
// Everything stands on one straight line of open floor, and the enemy is a paralysed rat with a lot
// of health, so only the creature under test moves. See the Lua test for the whole story.

var pass = 0, fail = 0;
function check(name, good, saw) {
	if (good) { pass++; } else { fail++; }
	sam_log((good ? "PASS  " : "FAIL  ") + name + "   (" + saw + ")");
}

// A missing function is a failed check, not a script error.
function tactics(uid, opts) {
	if (typeof sam_set_monster_tactics !== "function") { return "no such function"; }
	return sam_set_monster_tactics(uid, opts);
}

function pos(uid) {
	var p = sam_get_position(uid);
	if (!p) { return null; }
	return p.x !== undefined ? [p.x, p.y] : [p[0], p[1]];
}

var px = 0, py = 0, dx = 1, dy = 0, room = 0;
var clock = -1, waitFor = 0, step = 0, member = 0, rat = 0, walls = [];

function at(n) { return [px + dx * n, py + dy * n]; }
function put(uid, n) { sam_set_position(uid, at(n)[0], at(n)[1]); }
function dist(a, b) {
	var p = pos(a), q = pos(b);
	return p && q ? Math.sqrt(Math.pow(p[0] - q[0], 2) + Math.pow(p[1] - q[1], 2)) : -1;
}
function between(v, low, high) { return v >= low && v <= high; }
function info() { return sam_party_get_info(member) || {}; }

function enemy(n, still) {
	if (rat) { sam_remove_entity(rat); }
	rat = sam_spawn_monster(at(n)[0], at(n)[1], "rat");
	sam_set_monster_stat(rat, "MAXHP", 9000);
	sam_set_monster_stat(rat, "HP", 9000);
	if (still !== false) { sam_apply_monster_effect(rat, "PARALYZED", 3000); }
}
function noEnemy() { sam_remove_entity(rat); rat = 0; }

function fight(n) {
	put(member, n);
	sam_set_monster_target_uid(member, rat, false, true);
}

function openLine() {
	var p = pos(sam_get_player_uid(0));
	px = p[0]; py = p[1];
	[[1, 0], [-1, 0], [0, 1], [0, -1]].forEach(function (d) {
		var n = 0;
		while (n < 8 && sam_can_stand(member, px + d[0] * (n + 1), py + d[1] * (n + 1))) { n++; }
		if (n > room) { room = n; dx = d[0]; dy = d[1]; }
	});
}

// walls behind and beside tile n, open toward the enemy
function box(n) {
	[[n - 1, 0], [n - 1, 1], [n - 1, -1], [n, 1], [n, -1]].forEach(function (w) {
		var x = Math.floor(at(w[0])[0] + dy * w[1]), y = Math.floor(at(w[0])[1] + dx * w[1]);
		walls.push([x, y]);
		sam_set_tile(x, y, 1, 1);
	});
}
function unbox() {
	walls.forEach(function (w) { sam_set_tile(w[0], w[1], 1, 0); });
	walls = [];
}

// each step: the tick it runs on (0: as soon as the last one's wait is over), and what it does;
// it returns how many ticks to wait
var steps = [
	[0, function () {
		member = sam_party_spawn(0, { name: "Ash", "class": "warrior" });
		openLine();
		check("there is room for the test", room >= 6, room);
		return 5;
	}],
	[110, function () {
		check("the order can be read: wait", info().order === "wait", info().order);
		enemy(6);
		tactics(member, { keep_distance: 4 });
		fight(4);
		return 1;
	}],
	[290, function () {
		var d = dist(member, rat);
		check("told to wait, it does not step back", between(d, 0.5, 2.4), d);
		sam_clear_monster_target(member, true);
		noEnemy();
		return 1;
	}],
	[420, function () {
		check("the order can be read: move", info().order === "move", info().order);
		enemy(6);
		fight(4);
		return 1;
	}],
	[590, function () {
		var d = dist(member, rat);
		check("told to move, it may step back", d >= 3, d);
		check("nothing was ordered attacked yet", info().ordered_target === 0, info().ordered_target);
		return 1;
	}],
	[610, function () {
		check("the ordered target can be read", info().ordered_target === rat, info().ordered_target);
		noEnemy();
		return 1;
	}],
	[640, function () {
		check("a target that is gone is no longer told", info().ordered_target === 0, info().ordered_target);
		return 1;
	}],
	[770, function () {
		check("the order can be read: follow", info().order === "follow", info().order);
		enemy(6);
		check("tactics are taken", tactics(member, { keep_distance: 4 }) === true, "");
		fight(4);
		return 150;
	}],
	[0, function () {
		var d = dist(member, rat);
		check("it steps back from a close enemy", between(d, 3.2, 5), d);
		check("null is taken", tactics(member, null) === true, "");
		fight(4);
		return 100;
	}],
	[0, function () {
		var d = dist(member, rat);
		check("null puts it back to normal", d < 1.7, d);
		tactics(member, { keep_distance: 2, approach_to: 4 });
		fight(3);
		return 100;
	}],
	[0, function () {
		var d = dist(member, rat);
		check("it stays put in between", between(d, 2.6, 3.4), d);
		fight(1);
		return 150;
	}],
	[0, function () {
		var d = dist(member, rat);
		check("it walks closer from too far", between(d, 2, 4.4), d);
		enemy(5);
		box(4);
		tactics(member, { keep_distance: 4 });
		fight(4);
		return 250;
	}],
	[0, function () {
		var hp = sam_get_monster_stat(rat, "HP"), d = dist(member, rat);
		check("cornered, it fights", hp < 9000, hp);
		check("cornered, it stays where it stands", d < 1.7, d);
		unbox();
		tactics(member, { retreat_below: 0.5 });
		sam_set_monster_stat(member, "HP", Math.floor(sam_get_monster_stat(member, "MAXHP") * 0.4));
		fight(4);
		return 60;
	}],
	[0, function () {
		var d = dist(member, rat);
		check("a follower retreats when hurt", d > 1.4, d);
		sam_set_monster_stat(member, "HP", sam_get_monster_stat(member, "MAXHP"));
		fight(3);
		return 100;
	}],
	[0, function () {
		var d = dist(member, rat);
		check("healthy, it does not", d < 1.7, d);
		tactics(member, null);
		put(member, 7);
		enemy(2, false);
		check("an enemy can be given tactics", tactics(rat, { keep_distance: 4 }) === true, "");
		sam_apply_monster_effect(member, "PARALYZED", 3000);
		sam_set_monster_target_uid(rat, sam_get_player_uid(0), false, true);
		return 100;
	}],
	[0, function () {
		var d = dist(rat, sam_get_player_uid(0));
		check("an enemy steps back from the player too", d >= 3, d);
		enemy(2, false);
		sam_set_monster_target_uid(rat, sam_get_player_uid(0), false, true);
		return 10;
	}],
	[0, function () {
		check("attack_now answers true", sam_set_monster_target_uid(rat, member, false, true) === true, "");
		return 40;
	}],
	[0, function () {
		check("attack_now: it stays on that target", sam_get_monster_target_uid(rat) === member, sam_get_monster_target_uid(rat));
		check("without attack_now it still answers true", sam_set_monster_target_uid(rat, sam_get_player_uid(0)) === true, "");
		check("a negative distance is refused", tactics(member, { keep_distance: -1 }) === false, "");
		check("a distance over 20 is refused", tactics(member, { keep_distance: 21 }) === false, "");
		check("retreat_below over 1 is refused", tactics(member, { retreat_below: 2 }) === false, "");
		check("approach below keep is refused", tactics(member, { keep_distance: 4, approach_to: 3 }) === false, "");
		check("an unknown key is refused", tactics(member, { keep: 4 }) === false, "");
		check("a word for a number is refused", tactics(member, { keep_distance: "far" }) === false, "");
		check("uid 0 is refused", tactics(0, { keep_distance: 4 }) === false, "");
		check("a player is refused", tactics(sam_get_player_uid(0), { keep_distance: 4 }) === false, "");
		sam_remove_entity(rat);
		return 5;
	}],
	[0, function () {
		check("a creature that is gone is refused", tactics(rat, { keep_distance: 4 }) === false, "");
		sam_log("MONSTER TACTICS JS RESULT: " + pass + " passed, " + fail + " FAILED");
		sam_test_done(pass, fail);
		return 100000;
	}]
];

function on_event(e) {
	if (e.name === "game.on_game_start" && e.player === 0 && clock < 0) { clock = 0; waitFor = 50; }
}

function on_tick() {
	if (clock < 0) { return; }
	clock++; waitFor--;
	if (step >= steps.length || waitFor > 0 || clock < steps[step][0]) { return; }
	waitFor = steps[step++][1]();
}
