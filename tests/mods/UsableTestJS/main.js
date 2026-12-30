// The Lua half asks; sam_set_usable has to work from JavaScript, and the use has to arrive here too.
let uses = 0;
function on_event(e) {
	if (e.name === "usabletest:please") {
		sam_save_data("set", sam_set_usable(e.uid, "Ring the bell") === true && sam_set_usable(999999999, "x") === false ? 1 : 0);
	} else if (e.name === "player.on_use_entity" && e.target === "usable") {
		uses++;
		sam_fire_hook("usabletest:heard", { uid: e.uid, set: sam_load_data("set"), uses: uses });
	}
}
