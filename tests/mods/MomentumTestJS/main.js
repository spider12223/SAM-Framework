// Companion to MomentumTest. Calls the JavaScript sam_stop_momentum and fires the answers straight back,
// inside the same tick: 1 true, 0 false, -1 the function does not exist in this build. (sam_fire_hook
// carries whole numbers only.)
function on_event(e) {
	if (e.name !== "momentumtest:ask_js") return;
	let hold = -1, refused = -1;
	if (typeof sam_stop_momentum === "function") {
		refused = sam_stop_momentum(3) ? 1 : 0;      // a player not on this machine
		hold = sam_stop_momentum(0, e.ticks) ? 1 : 0;
	}
	sam_fire_hook("momentumtest:js_answer", { hold: hold, refused: refused });
}
