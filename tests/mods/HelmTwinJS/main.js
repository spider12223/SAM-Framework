// Companion to HelmTwinTest. Reads the body part HelmTwinTest asks about with the JavaScript
// sam_get_limb and fires the answer straight back, inside the same tick. sam_fire_hook carries
// whole numbers only (true arrives as 1, 1.57 as 1), so flags go as 1/0 and every real number
// goes times 10000, rounded.
function on_event(e) {
	if (e.name !== "helmtwin:ask_js") return;
	const l = sam_get_limb(e.uid, e.part);
	if (l === undefined) {
		sam_fire_hook("helmtwin:js_answer", { ok: 0, turn: e.turn, below: -1.9, whole: 3, yes: true });
		return;
	}
	const q = (v) => Math.floor(v * 10000 + 0.5);
	sam_fire_hook("helmtwin:js_answer", {
		ok: 1,
		sprite: l.sprite,
		model: l.model === undefined ? "" : l.model,
		visible: l.visible ? 1 : 0,
		roll: q(l.roll),
		focalx: q(l.focalx),
		focaly: q(l.focaly),
		focalz: q(l.focalz),
	});
}
