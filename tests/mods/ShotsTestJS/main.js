// The shot functions ShotsTest checks in Lua, once, from JavaScript.
let shot = 0;
const hits = [];
function on_event(e) {
	if (e.name === "on_projectile_hit" && e.projectile === shot) { hits.push(e.flies_on); return; }
	if (e.name === "shotstest:please") {
		const bad = [];
		const check = (name, ok) => { if (!ok) { bad.push(name); } };
		shot = sam_spawn_projectile(e.x, e.y, 0, 8, 0, 400, "1787", 0, { bounces: 1 });
		check("a shot with options", shot > 0);
		check("a bad table", !sam_spawn_projectile(e.x, e.y, 0, 8, 0, 400, "1787", 0, { bounces: "two" }));
		check("a shot can be turned", sam_set_projectile(shot, { angle: Math.PI / 2 }) === true && Math.abs(sam_get_velocity(shot)[0]) < 0.01);
		check("a player is not a shot", sam_set_projectile(e.me, { speed: 1 }) === false);
		check("a glow", sam_set_glow(shot, { light: "magic_red", sparks: 3 }) === true && sam_set_glow(shot, { light: "nope" }) === false && sam_set_glow(shot, null) === true);
		sam_fire_hook("shotstest:answer", { ok: bad.join(", ") });
	} else if (e.name === "shotstest:hits") { sam_fire_hook("shotstest:answer", { ok: hits.join(",") }); }
}
