// Companion to MoveTest. Calls the JavaScript twins and fires the answers straight back.
function on_event(e) {
	if (e.name === "movetest:ask_js_start") {
		const has = typeof sam_hold_input === "function" && typeof sam_set_facing === "function";
		let face = -1, badAction = -1, badFace = -1, hold = -1;
		if (has) {
			face = sam_set_facing(0, 2.0) ? Math.round(sam_get_facing(0) * 1000) : -2;
			badAction = sam_hold_input(0, "Pause Game") ? 1 : 0;
			badFace = sam_set_facing(0, NaN) ? 1 : 0;
			hold = sam_hold_input(0, "Turn Left", 1) ? 1 : 0;   // released when MoveTest asks
		}
		sam_fire_hook("movetest:js_started", { has: has ? 1 : 0, face: face, badAction: badAction, badFace: badFace, hold: hold });
	} else if (e.name === "movetest:ask_js_release") {
		const ok = (typeof sam_release_input === "function") ? (sam_release_input(0) ? 1 : 0) : -1;
		const none = (typeof sam_release_input === "function") ? (sam_release_input(0, undefined) ? 1 : 0) : -1;
		sam_fire_hook("movetest:js_released", { ok: ok, none: none });
	}
}
