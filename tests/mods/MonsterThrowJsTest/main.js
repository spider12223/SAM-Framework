// Monster Throw JS Test: the JavaScript twin of MonsterThrowTest.
//
//   tools/run_mod_test.sh MonsterThrowJsTest        ->  PASS, exit code 0
//
// Both languages call the same C++, so this checks what the JavaScript side does itself: reading the
// arguments, null and undefined as "nothing given", and the answer. See the Lua test for the effects.

var pass = 0, fail = 0;
function check(name, good, saw) {
	if (good) { pass++; } else { fail++; }
	sam_log((good ? "PASS  " : "FAIL  ") + name + "   (" + saw + ")");
}

var ash = 0, step = 0, waitFor = -1;

var steps = [
	function () {
		ash = sam_party_spawn(0, { name: "Ash", class: "warrior" });
		check("Ash spawns", !!ash, ash);
		return 50;
	},
	function () {
		var decoys = sam_add_item_to_container(ash, "TOOL_DECOY", 4, 4, 0);
		function left() {
			var it = sam_monster_get_inventory(ash).pockets.filter(function (i) { return i.uid === decoys; })[0];
			return it ? it.count : 0;
		}
		var got;
		got = sam_monster_throw_item(ash, decoys, 5);
		check("a number is no target", got.ok === false && got.reason === "bad_target", got.reason);
		got = sam_monster_throw_item(ash, decoys, { target: 1 });
		check("an unknown option", got.ok === false && got.reason === "bad_target", got.reason);
		got = sam_monster_throw_item(ash);
		check("no item: undefined", got === undefined, got);
		check("nothing was used up", left() === 4, left());
		got = sam_monster_throw_item(ash, decoys);
		check("straight ahead", got.ok === true && got.reason === "", got.reason);
		got = sam_monster_throw_item(ash, decoys, null);
		check("null is no target", got.ok === true, got.reason);
		got = sam_monster_throw_item(ash, decoys, { uid: undefined });
		check("an undefined option is not given", got.ok === true, got.reason);
		got = sam_monster_throw_item(ash, decoys, { uid: sam_get_player_uid(0), x: undefined });
		check("at a creature", got.ok === true || got.reason === "too_far", got.reason);
		check("one each", left() === (got.ok ? 0 : 1), left());
		sam_log("MONSTERTHROW JS RESULT: " + pass + " passed, " + fail + " FAILED");
		sam_test_done(pass, fail);
		return -1;
	}
];

function on_event(e) {
	if (e.name === "game.on_game_start" && e.player === 0 && waitFor < 0 && step === 0) { waitFor = 50; }
}

function on_tick() {
	if (waitFor < 0 || --waitFor > 0) { return; }
	waitFor = steps[step++]();
}
