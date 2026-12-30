// Each function KitTest checks in Lua, once, from JavaScript.
function on_event(e) {
	if (e.name !== "kittest:please") { return; }
	const bad = [];
	const check = (name, ok) => { if (!ok) { bad.push(name); } };
	check("attack speed", sam_set_attack_speed(0, 1.5) === true && sam_get_attack_speed(0) === 1.5 && sam_set_attack_speed(0, 99) === false && sam_set_attack_speed(0, 1) === true);
	check("worn weight", sam_set_worn_weight(0, 0.5) === true && sam_get_worn_weight(0) === 0.5 && sam_set_worn_weight(0, -1) === false && sam_set_worn_weight(0, 1) === true);
	check("body scale", sam_set_body_scale(e.foe, 2) === true && sam_get_body_scale(e.foe) === 2 && sam_set_body_scale(e.foe, 0) === false && sam_set_body_scale(e.foe, 1) === true);
	check("customize", sam_customize_item(e.uid, { name: "Tooth", tooltip: "sharp" }) === true && sam_get_item_name(e.uid) === "Tooth"
		&& sam_customize_item(e.uid, { color: 1 }) === false && sam_customize_item(e.uid, null) === true && sam_get_item_name(e.uid) !== "Tooth");
	check("item action", sam_set_item_action("GEM_ROCK", "Throw away") === true && sam_set_item_action("GEM_ROCK", null) === true && sam_set_item_action("NOPE", "x") === false);
	check("font", sam_hud_text("j", 20, 60, "js") === true && sam_hud_font("j", "fonts/pixelmix.ttf#16#2") === true && sam_hud_font("j", "nope.ttf") === false);
	check("panel font", sam_ui_open("jf", 10, 10, 200, 80, "") === true && sam_ui_font("jf", "", "nope.ttf") === false && sam_ui_font("jf", "", "fonts/pixelmix.ttf#16#2") === true && sam_ui_text_size("a", "nope.ttf") === undefined && sam_ui_close("jf") === true);
	const hp = sam_get_monster_stat(e.foe, "HP");
	check("damage", sam_deal_damage(e.foe, 1, 0) === true && sam_get_monster_stat(e.foe, "HP") === hp - 1 && sam_deal_damage(e.foe, 1, 9) === false);
	check("typed damage", sam_deal_damage_typed(e.foe, 0, "magic", 0) === 0 && sam_deal_damage_typed(e.foe, 1, "magic", 9) === undefined);
	sam_fire_hook("kittest:answer", { ok: bad.join(", ") });
}
