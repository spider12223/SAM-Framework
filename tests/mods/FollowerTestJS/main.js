// Companion to FollowerTest. Calls the JavaScript sam_make_follower for the leader and monster
// FollowerTest names and fires the answer straight back, inside the same tick: 1 accepted,
// 0 refused, -1 the function does not exist in this build. (sam_fire_hook carries whole numbers
// only, so the answer is a number rather than a boolean.)
function on_event(e) {
	if (e.name !== "followertest:ask_js") return;
	let ok = -1;
	if (typeof sam_make_follower === "function") {
		ok = sam_make_follower(e.leader, e.uid) ? 1 : 0;
	}
	sam_fire_hook("followertest:js_answer", { ok: ok });
}
