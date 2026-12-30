// Monster Moves JS Test: the JavaScript twin of MonsterMovesTest.
//
//   tools/run_mod_test.sh MonsterMovesJsTest        ->  PASS, exit code 0
//
// Both languages call the same C++, so this checks what the JavaScript side does itself: reading the
// arguments, null and undefined as "nothing given", and the answers. See the Lua test for the effects.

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
		var bolt = "spell_forcebolt", got;
		got = sam_monster_cast_spell(ash, bolt);
		check("the plain cast answers a uid", typeof got === "number", got);
		got = sam_monster_cast_spell(ash, bolt, null);
		check("null is no target", typeof got === "number", got);
		got = sam_monster_cast_spell(ash, bolt, { uid: undefined });
		check("an undefined option is not given", typeof got === "number", got);
		got = sam_monster_cast_spell(ash, bolt, { uid: sam_get_player_uid(0) });
		check("an aimed bolt answers a uid", typeof got === "number", got);
		got = sam_monster_cast_spell(ash, "spell_foci_light_purity", { charge: 8 });
		check("a focus answers true", got === true, got);
		got = sam_monster_cast_spell(ash, bolt, { target: 1 });
		check("an unknown option is refused", got === false, got);
		got = sam_monster_cast_spell(ash, bolt, 5);
		check("a number is no target", got === false, got);

		check("sneaking on", sam_set_monster_sneaking(ash, true) === true, "");
		check("sneaking off", sam_set_monster_sneaking(ash, false) === true, "");
		check("nobody cannot sneak", sam_set_monster_sneaking(999999, true) === false, "");
		check("Ash takes a shield", sam_monster_equip(ash, "shield", "STEEL_SHIELD") === true, "");
		return 25;
	},
	function () {
		check("the focus left its effect", sam_monster_has_effect(ash, "FOCI_LIGHT_PURITY") === true, "");
		check("shield up", sam_monster_defend(ash, 50) === true, "");
		check("shield down", sam_monster_defend(ash, 0) === true, "");
		check("501 ticks are refused", sam_monster_defend(ash, 501) === false, "");
		sam_log("MONSTERMOVES JS RESULT: " + pass + " passed, " + fail + " FAILED");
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
