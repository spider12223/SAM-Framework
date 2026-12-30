// Companion to AddonsTest. Calls the JavaScript twins and fires the answers straight back, inside the
// same tick. sam_fire_hook carries whole numbers and strings only, so the hotbar travels as one string.
function on_event(e) {
	if (e.name === "addonstest:ask_js_hotbar") {
		const bar = (typeof sam_get_hotbar === "function") ? sam_get_hotbar(0) : null;
		let s = "";
		let n = -1;
		if (bar) {
			n = bar.length;
			for (const b of bar) { s += b.slot + ":" + b.kind + ":" + b.name + ":" + b.type + ";"; }
		}
		sam_fire_hook("addonstest:js_answer_hotbar", { n: n, s: s });
	} else if (e.name === "addonstest:ask_js_traits") {
		const ub = sam_item_id("addonstest:ub_helm");
		const ctl = sam_item_id("addonstest:ctl_helm");
		sam_fire_hook("addonstest:js_answer_traits", {
			ub: sam_item_has_trait(ub, "UNBREAKABLE") ? 1 : 0,
			ctl: sam_item_has_trait(ctl, "UNBREAKABLE") ? 1 : 0,
		});
	}
}
