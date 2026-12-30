// Companion to ChargeTest: passes on what the JavaScript player.on_hit carries for the swing,
// so ChargeTest can compare it with what Lua saw for the same swing.
function on_event(e) {
	if (e.name !== "player.on_hit") return;
	sam_fire_hook("chargetest:js_hit", {
		charge: e.charge === undefined ? -1 : e.charge,
		max_charge: e.max_charge === undefined ? -1 : e.max_charge,
		fully_charged: e.fully_charged === undefined ? -1 : e.fully_charged,
		damage: e.damage,
	});
}
