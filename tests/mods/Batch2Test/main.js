// Batch2Test, the JavaScript half.
//
// Shorter than the Lua half on purpose. Its job is the part the Lua half cannot do:
//
//   1. prove the JS twin of each batch-2 function exists and answers the same way, and
//   2. exercise the failures that only exist in JavaScript. QuickJS coerces anything to a
//      number and reports success, so sam_set_item_count(uid, "two") used to become a count
//      of zero, which is the DESTROY branch. Lua raises on that input, so no Lua test can
//      ever see this class of bug.
//
// It leaves what it read in per-player data; the Lua half reads those back and compares, so
// the two runtimes are checked against each other and not only against themselves.

let pass = 0, fail = 0;
const failures = [];

function check(name, ok, saw) {
	if (ok) { pass++; sam_log("PASS  [js] " + name + "   (" + saw + ")"); }
	else { fail++; failures.push(name); sam_log("FAIL  [js] " + name + "   (" + saw + ")"); }
}

function inventoryUids(player) {
	const seen = {};
	const inv = sam_get_inventory(player);
	if (Array.isArray(inv)) { for (const e of inv) { seen[e.uid] = true; } }
	return seen;
}

function grantAndFind(player, name) {
	const before = inventoryUids(player);
	if (!sam_grant_item(player, name)) { return null; }
	const inv = sam_get_inventory(player);
	if (!Array.isArray(inv)) { return null; }
	for (const e of inv) { if (!before[e.uid]) { return e.uid; } }
	return null;
}

function field(uid, k) {
	const t = sam_get_item(uid);
	return (t && typeof t === "object") ? t[k] : null;
}

function run(player) {
	sam_log("======== batch 2 checks: the JavaScript half ========");

	const all = sam_list_items();
	if (!Array.isArray(all) || all.length === 0) {
		sam_log("FAIL  [js] list_items returned nothing; the rest cannot run");
		return;
	}
	const vanilla = all.filter(e => e && e.name && !e.custom);
	const pick = p => vanilla.find(p) || null;

	const eWeapon = pick(e => e.category === "WEAPON" && e.name.includes("DAGGER"))
		|| pick(e => e.category === "WEAPON");
	const eFood = pick(e => e.category === "FOOD");
	const eBook = pick(e => e.category === "SPELLBOOK");

	const w = eWeapon ? grantAndFind(player, eWeapon.name) : null;
	const food = eFood ? grantAndFind(player, eFood.name) : null;
	const book = eBook ? grantAndFind(player, eBook.name) : null;

	check("grant_item created a readable item", w != null && sam_get_item(w) != null, String(w));
	if (w == null) { return; }

	// -------------------------------------------------- what only JavaScript can get wrong
	//
	// Every one of these used to be accepted, because JS_ToInt32 turns the argument into a
	// number and tells the caller it succeeded. The count case is the dangerous one: zero is
	// the destroy branch, so sam_set_item_count(uid, "two") deleted the item.
	const countBefore = field(w, "count");
	check("REGRESSION set_item_count with the string \"two\" is refused, not read as 0",
		sam_set_item_count(w, "two") === false, "\"two\"");
	check("...and the item still exists", sam_get_item(w) != null, "alive");
	check("REGRESSION set_item_count with NaN is refused", sam_set_item_count(w, NaN) === false, "NaN");
	check("REGRESSION set_item_count with an object is refused", sam_set_item_count(w, {}) === false, "{}");
	check("REGRESSION set_item_count with no argument at all is refused",
		sam_set_item_count(w) === false, "no argument");
	check("...and none of those changed the count", field(w, "count") === countBefore, String(countBefore));
	// The numeric STRING is accepted on purpose: Lua's own coercion accepts it, and parity
	// matters more here than strictness.
	check("a numeric string IS accepted, matching Lua's coercion",
		sam_set_item_count(w, "1") === true && field(w, "count") === 1, String(field(w, "count")));
	sam_set_player_data(player, "batch2_js_strcount", "refused");

	const beatBefore = field(w, "beatitude");
	check("REGRESSION set_item_beatitude with a garbage value is refused",
		sam_set_item_beatitude(w, "blessed") === false, "\"blessed\"");
	check("...and the blessing was not stripped", field(w, "beatitude") === beatBefore, String(beatBefore));

	// A bad uid must not resolve to item 0.
	check("REGRESSION a non-numeric uid does not resolve to some other item",
		sam_get_item("sword") == null, String(sam_get_item("sword")));
	check("a missing uid resolves to nothing", sam_get_item() == null, String(sam_get_item()));

	// -------------------------------------------------- the same answers as the Lua half
	const statusBefore = field(w, "status");
	check("REGRESSION a negative status is refused here too", sam_set_item_status(w, -3) === false, "-3");
	check("an out of range status is refused", sam_set_item_status(w, 99) === false, "99");
	check("...and neither changed the status", field(w, "status") === statusBefore, String(statusBefore));
	check("a status number round-trips",
		sam_set_item_status(w, 2) === true && field(w, "status") === 2, String(field(w, "status")));
	check("a status name round-trips",
		sam_set_item_status(w, "EXCELLENT") === true && field(w, "status") === 4, String(field(w, "status")));
	check("REGRESSION the string \"2\" is read as a name and refused, matching Lua",
		sam_set_item_status(w, "2") === false, "\"2\"");
	sam_set_player_data(player, "batch2_js_negstatus", "refused");

	check("REGRESSION set_item_droppable with the flag left out is refused",
		sam_set_item_droppable(w) === false, "no second argument");
	check("set_item_droppable(false) round-trips",
		sam_set_item_droppable(w, false) === true && field(w, "droppable") === false, String(field(w, "droppable")));
	sam_set_item_droppable(w, true);
	sam_set_player_data(player, "batch2_js_nodroparg", "refused");

	// REGRESSION: null, not 0. In Lua 0 is truthy and in JavaScript it is falsy, so the
	// same `if (owner)` used to take opposite branches in the two runtimes.
	// A granted item HAS an owner; the null case is proven by clearing it. See the Lua twin.
	check("item_owner of a granted item is a number", typeof sam_get_item_owner(w) === "number",
		String(sam_get_item_owner(w)));
	sam_set_item_owner(w, 0);
	check("REGRESSION clearing the owner gives null, not 0", sam_get_item_owner(w) == null,
		String(sam_get_item_owner(w)));
	sam_set_player_data(player, "batch2_js_owner", sam_get_item_owner(w) == null ? "null" : "zero");

	// REGRESSION: a spellbook's spell, which used to come back as 0 for every spellbook.
	if (book != null) {
		const spell = sam_get_tome_spell(book);
		check("REGRESSION get_tome_spell on a SPELLBOOK is a real spell, not 0",
			typeof spell === "number" && spell > 0, String(spell));
		// A spellbook's spell is in its TYPE, so its appearance is decoration. See the Lua twin.
		check("appearance on a SPELLBOOK is allowed", sam_set_item_appearance(book, 3) === true, "");
		check("...and the book still teaches the same spell", sam_get_tome_spell(book) === spell, String(spell));
	}
	check("get_tome_spell on a weapon is null", sam_get_tome_spell(w) == null, String(sam_get_tome_spell(w)));

	// REGRESSION: the two short-circuits that said yes to anything.
	check("is_better_weapon of a weapon on its own is true", sam_is_better_weapon(w) === true, "");
	check("REGRESSION is_better_armor of a weapon on its own is false", sam_is_better_armor(w) === false, "");
	if (food != null) {
		check("REGRESSION is_better_weapon of a food on its own is false",
			sam_is_better_weapon(food) === false, "");
		check("REGRESSION is_better_armor of a food on its own is false",
			sam_is_better_armor(food) === false, "");

		// REGRESSION: getGoldValue is per unit; the binding multiplies by the stack.
		const cap = sam_get_max_stack(player, food);
		if (typeof cap === "number" && cap >= 3) {
			sam_set_item_count(food, 1);
			const v1 = sam_get_item_value(food);
			sam_set_item_count(food, 3);
			const v3 = sam_get_item_value(food);
			check("REGRESSION item_value counts the whole stack", v3 === v1 * 3, v1 + " -> " + v3);
		}
		check("REGRESSION can_items_stack of an item with itself is false",
			sam_can_items_stack(player, food, food) === false, "same uid twice");
	}

	check("the granted weapon is not equipped", sam_is_item_equipped(player, w) === false, "");
	check("can_unequip answers a boolean", typeof sam_can_unequip(player, w) === "boolean", "");
	check("inventory_has_space answers a boolean", typeof sam_inventory_has_space(player) === "boolean", "");
	check("is_melee_weapon and is_ranged_weapon disagree about a dagger",
		sam_is_melee_weapon(w) === true && sam_is_ranged_weapon(field(w, "type")) === false,
		sam_is_melee_weapon(w) + "/" + sam_is_ranged_weapon(field(w, "type")));
	check("get_item_slot of a weapon says WEAPON", sam_get_item_slot(field(w, "type")) === "WEAPON",
		String(sam_get_item_slot(field(w, "type"))));
	check("item_has_trait rejects an unknown trait", sam_item_has_trait(field(w, "type"), "SPARKLY") === false, "");
	check("food_satiation of a weapon type is 0", sam_get_food_satiation(field(w, "type")) === 0,
		String(sam_get_food_satiation(field(w, "type"))));

	// The breadcrumb the Lua half compares against.
	sam_set_player_data(player, "batch2_js_name", sam_get_item_name(w));

	// The deferred destroy, from this side too.
	check("set_item_count(0) is accepted", sam_set_item_count(w, 0) === true, "");
	check("REGRESSION the destroy is deferred: still readable this frame", sam_get_item(w) != null, "alive");
	const doomed = w;
	sam_set_timer("batch2_js_phase2", 100, function () {
		check("REGRESSION the queued destroy happened by the next pass", sam_get_item(doomed) == null,
			String(sam_get_item(doomed)));
		sam_log("BATCH 2 [js] RESULT: " + pass + " passed, " + fail + " FAILED");
		for (const n of failures) { sam_log("  [js] failed: " + n); }
		sam_set_player_data(player, "batch2_js_result", pass + "/" + fail);
	});

	sam_log("---- [js] pass 1: " + pass + " passed, " + fail + " failed ----");
}

function on_event(e) {
	if (e.name === "game.on_level_entered" && e.floor !== undefined && e.floor != null) {
		run(e.player || 0);
	}
}
