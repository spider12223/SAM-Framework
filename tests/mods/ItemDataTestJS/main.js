// Lua wrote kills = 7 as "itemdata:kills"; this mod's own "kills" is another key on the same item.
function on_event(e) {
	if (e.name !== "itemdata:please") { return; }
	const other = sam_get_item_data(e.uid, "itemdata:kills");
	const mine = sam_get_item_data(e.uid, "kills");
	const ok = sam_set_item_data(e.uid, "kills", { by: "js", list: [1, 2] });
	const back = sam_get_item_data(e.uid, "kills");
	const gone = sam_set_item_data(e.uid, "temp", 1) && sam_set_item_data(e.uid, "temp", null) && sam_get_item_data(e.uid, "temp") === undefined;
	sam_fire_hook("itemdata:answer", {
		other: other, empty: mine === undefined ? 1 : 0, set: ok === true ? 1 : 0,
		back: back && back.by === "js" && back.list.length === 2 && back.list[1] === 2 ? 1 : 0, gone: gone ? 1 : 0,
		refused: sam_set_item_data(987654, "x", 1) === false ? 1 : 0
	});
}
