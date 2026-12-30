// The JavaScript half of ScriptRulesTest: answers "ask" with what it sees, errors on demand.
let booms = 0;
function tell(what, n) { sam_fire_hook("scriptrules:js", { what: what, n: n }); }
function on_event(e) {
	if (e.name === "scriptrules:ask") {
		tell("id", String(sam_get_class(0)).startsWith("scriptrules:") ? 1 : 0);
		tell("is", sam_is_class(0, sam_get_class(0)) && !sam_is_class(0, "monk") ? 1 : 0);
		tell("booms", booms);
	}
	if (e.name === "scriptrules:boom_js") { booms++; nothing.x = 1; }
	// An event fired from inside this one carries a "damage" of its own.
	if (e.name === "on_before_monster_damage" && e.damage === 7) { sam_fire_hook("scriptrulesjs:inner", { damage: 99 }); }
}
