// Each function WindowTest checks in Lua, once, from JavaScript.
function on_event(e) {
	if (e.name !== "windowtest:please") { return; }
	const bad = [];
	const check = (name, ok) => { if (!ok) { bad.push(name); } };
	check("panel", sam_ui_open("j", 0, 0, 40, 20, "", false) === true && sam_ui_button("j", "b", 0, 0, 40, 20, "J") === true);
	check("style", sam_ui_button_style("j", "b", { color: 0x336699FF, text_color: 0xFFFFFFFF, tip: "js" }) === true && sam_ui_button_style("j", "b", { nope: 1 }) === false && sam_ui_button_style("j", "b", null) === true);
	check("attach", sam_ui_attach("j", "backpack", "topright", 4, 0) === true && sam_ui_attach("j", "nope") === false && sam_ui_attach("j", null) === true && sam_ui_close("j") === true);
	check("window", sam_is_window_open("inventory") === false && sam_is_window_open("hotbar", 0) === true && sam_open_window("shop") === false && sam_open_window(null) === true);
	check("pick", sam_pick_item("j", { items: ["WEAPON", "iron_sword"], text: "js" }) === true && sam_pick_item("j", { items: "NOPE" }) === false && sam_pick_item("j", null) === true && sam_pick_item("j") === false);
	sam_open_window(null);
	check("customize", sam_customize_item(e.uid, { rows: ["a", { text: "b", color: 0xFF0000FF }], label: "js", actions: ["x"] }) === true && sam_customize_item(e.uid, { rows: [1] }) === false && sam_customize_item(e.uid, null) === true);
	check("customize a kind", sam_customize_item("GEM_ROCK", { label: "js" }) === true && sam_customize_item("GEM_ROCK", null) === true && sam_customize_item("NOPE", {}) === false);
	check("item action", sam_set_item_action("AMULET", ["a", "b"]) === true && sam_set_item_action("AMULET", null) === true && sam_set_item_action("AMULET", [1]) === false);
	sam_fire_hook("windowtest:answer", { ok: bad.join(", ") });
}
