// Every function of FlatViewTest once from JavaScript: what it takes, what it answers, what it refuses.
let ticks = 0, pass = 0, fail = 0, middle, east;
function check(name, ok, seen) { ok ? pass++ : fail++; sam_log((ok ? "PASS  " : "FAIL  ") + name + (seen === undefined ? "" : "   [" + JSON.stringify(seen) + "]")); }
const near = (a, b, by) => typeof a === "number" && Math.abs(a - b) <= by;
const me = () => sam_get_player_uid(0);
const at = () => { const [x, y] = sam_get_position_precise(me()); return [x / 16, y / 16]; };
function on_tick() {
	ticks++;
	if (ticks === 40) {
		check("a flat view", sam_set_camera_flat(0, { tiles: 16, tilt: 0.5, walls: 0x202020FF }) === true);
		check("a bad tilt is refused", sam_set_camera_flat(0, { tilt: 9 }) === false);
		check("no table is refused", sam_set_camera_flat(0, "flat") === false);
		check("big pixels", sam_set_pixel_size(0, 4) === true && sam_set_pixel_size(0, 99) === false);
		check("controls", sam_set_controls(0, { move: "screen", aim: "pointer", reach: 4 }) === true && sam_set_controls(0, { aim: 3 }) === false);
		check("a field of view", sam_set_camera_fov(0, 40) === true && sam_set_camera_fov(0, 1000) === false && sam_set_camera_fov(0) === true);
		check("the least light", sam_set_ambient_light(0, 0xFFFFFFFF) === true && sam_set_ambient_light(0) === true);
		check("block and give back", sam_block_input(0, "Defend") === true && sam_block_input(0, "Defend", false) === true && sam_block_input(0, "Jump") === false);
		check("HUD parts", sam_set_hud_visible("hotbar", false) === true && sam_set_hud_visible("hotbar", true) === true && sam_set_hud_visible("nose", false) === false);
	}
	if (ticks === 50) {
		const [x, y] = at();
		middle = sam_world_to_screen(0, x, y); east = sam_world_to_screen(0, x + 1, y);
		check("places on the screen", near(middle.x, 640, 4) && middle.y > 355 && near((east.x - middle.x) / (middle.y * 2 / 9), 1, 0.22) && middle.on_screen === true, [middle, east]);
		const p = sam_get_pointer(0);
		check("the camera says it is flat", sam_get_camera(0).mode === "flat", sam_get_camera(0).mode);
		check("the pointer", typeof p.x === "number" && typeof p.y === "number" && p.angle >= 0 && typeof p.screen_x === "number", p);
		check("a picture in the world", sam_world_image("spot", "shape:circle", x, y, { radius: 1.5, color: 0xFF0000FF, fill: 1, life: 5 }) === true);
		check("a misspelt option is refused", sam_world_image("spot2", "shape:circle", x, y, { raduis: 1.5 }) === false);
		check("for the only player by number and for everyone", sam_world_image("s3", "shape:line", x, y, {}, 0) === true && sam_world_image("s4", "shape:line", x, y, null, -1) === true);
		check("cleared one by one and all together", sam_world_image_clear("spot") === 1 && sam_world_image_clear() === 2 && sam_world_image_clear() === 0);
		const r = sam_get_room(x, y);
		check("the room", r.x1 <= x && r.x2 + 1 >= x && r.tiles > 3 && Array.isArray(r.doors) && Array.isArray(r.gaps) && r.floor.some((t) => t.x === Math.floor(x) && t.y === Math.floor(y)), [r.tiles, r.doors.length, r.gaps.length, r.closed]);
		check("no room in a wall", sam_get_room(0, 0) === null || sam_get_room(0, 0) === undefined);
		check("yes or no is yes or no", sam_set_camera_flat(0, { sight: "maybe" }) === false && sam_world_image("s5", "shape:line", x, y, { seen: "maybe" }) === false && sam_world_image("s5", "shape:line", x, y, { seen: true, once: true }) === true && sam_world_image_clear("s5") === 1);
		check("a swing that hurts nobody", sam_show_attack(me(), "stab") === true && sam_show_attack(me(), "dance") === false && sam_show_attack(4000000) === false);
		check("a way that is barred or not", sam_tiles_connected(Math.floor(x), Math.floor(y), Math.floor(x), Math.floor(y), false, true) === true && sam_tiles_connected(Math.floor(x), Math.floor(y), 0, 0, false, true) === false);
		check("iron doors are a kind of their own", Array.isArray(sam_find_entities(Math.floor(x), Math.floor(y), 60, "iron_door")));
		check("players who are not there", sam_set_camera_flat(9, true) === false && !sam_get_pointer(9) && !sam_world_to_screen(9, 1, 1));
		sam_test_done(pass, fail);
	}
}
