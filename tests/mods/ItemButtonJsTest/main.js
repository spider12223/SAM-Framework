// Item Button JS Test: the JavaScript twin of ItemButtonTest (core checks only).
//
//   tools/run_mod_test.sh ItemButtonJsTest   ->  PASS, exit code 0
//
// How it looks and real clicks are checked by hand: an unattended run cannot see the screen.

var pass = 0, fail = 0;
function check(name, ok, saw) {
	if (ok) { pass++; } else { fail++; }
	sam_log((ok ? "PASS  " : "FAIL  ") + name + "   (" + saw + ")");
}

function rowOf(name) {
	var want = sam_item_id(name);
	var rows = sam_get_inventory(0) || [];
	for (var i = 0; i < rows.length; i++) { if (rows[i].type === want) { return rows[i]; } }
	return null;
}

var started = false, done = false, ticks = 0, wait = 50;

function run() {
	check("a potion granted", sam_grant_item(0, "POTION_BOOZE") === true, "");
	check("a quiver of 3 granted", sam_grant_item(0, "QUIVER_SILVER", 0, 4, 3) === true, "");
	var potion = rowOf("POTION_BOOZE"), arrowRow = rowOf("QUIVER_SILVER");
	check("both in the backpack", potion !== null && arrowRow !== null, "");
	var uid = potion ? potion.uid : 0;
	check("panel opens", sam_ui_open("p", 100, 100, 300, 120, "Items", true) === true, "");
	check("an item button from a uid", sam_ui_item_button("p", "a", 10, 10, 40, 40, uid) === true, "");
	check("an item button from a row", sam_ui_item_button("p", "b", 60, 10, 40, 40, arrowRow) === true, "");
	check("a uid that names nothing draws an empty slot", sam_ui_item_button("p", "c", 110, 10, 40, 40, 999999999) === true, "");
	check("an empty object is an empty slot", sam_ui_item_button("p", "d", 160, 10, 40, 40, {}) === true, "");
	check("null is an empty slot", sam_ui_item_button("p", "e", 210, 10, 40, 40, null) === true, "");
	check("a panel that is not open", sam_ui_item_button("nope", "a", 0, 0, 40, 40, uid) === false, "");
	check("style: outline and corner image", sam_ui_item_button_style("p", "a", 0x3B6EA5FF, "lock.png") === true, "");
	check("style cleared", sam_ui_item_button_style("p", "a", null, null) === true, "");
	check("style on a widget that is not an item button", sam_ui_item_button_style("p", "zzz", 0xFFFFFFFF, null) === false, "");
	sam_ui_button("p", "plain", 160, 60, 60, 20, "plain");
	check("style on a plain button is refused", sam_ui_item_button_style("p", "plain", 0xFFFFFFFF, null) === false, "");
	sam_log("ITEM BUTTON JS RESULT: " + pass + " passed, " + fail + " FAILED");
	sam_test_done(pass, fail);
}

function on_event(e) {
	if (e.name === "game.on_game_start" && e.player === 0) { started = true; }
}

function on_tick() {
	if (!started || done) { return; }
	if (--wait > 0) { return; }
	done = true;
	run();
}
