-- Tiles Test: a mod's own walls, floors, liquids and sky, and which maps are painted with them.
local pass, fail, phase, tick = 0, 0, nil, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
	if not ok then sam_log("  failed: " .. name) end
end
local id = sam_tile_id
local function count(field, tile)
	local l, n = sam_get_level_info(), 0
	for x = 0, l.width - 1 do for y = 0, l.height - 1 do if sam_get_tile(x, y)[field] == tile then n = n + 1 end end end
	return n
end

local function numbers()
	local vanilla = 456
	check("the game's tiles go by their file names", id("GrayBrick") == 12 and id("graybrick") == 12, id("GrayBrick"))
	check("in the order of their ids, whatever the order in mod.json", id("tilestest:floor") == vanilla and id("tilestest:hot") == vanilla + 1
		and id("tilestest:missing") == vanilla + 2 and id("tilestest:pool") == vanilla + 3 and id("tilestest:red") == vanilla + 6 and id("tilestest:wall") == vanilla + 7,
		id("tilestest:floor") .. " to " .. id("tilestest:wall"))
	check("a tile nobody has is nil", id("tilestest:nothing") == nil and id("nothing") == nil)
	check("a tile in another mod's name is refused", id("other:stolen") == nil, id("other:stolen"))
end

local function mines()
	check("the Mines are painted, rooms and all", count("wall", id("tilestest:wall")) > 20, count("wall", id("tilestest:wall")))
	check("and none of the old wall is left", count("wall", id("CobblestoneMineWall")) == 0, count("wall", id("CobblestoneMineWall")))
	check("what is not named stays", count("floor", id("DirtTwo")) > 20, count("floor", id("DirtTwo")))
end

local function painted()
	local w, f, p, b = sam_get_tile(0, 0), sam_get_tile(7, 7), sam_get_tile(3, 3), sam_get_tile(6, 3)
	check("a wall is painted and still solid", w.wall == id("tilestest:wall") and w.solid, w.wall)
	check("a ceiling is painted", f.ceiling == id("tilestest:wall"), f.ceiling)
	check("a floor is painted and can be walked on", f.floor == id("tilestest:floor") and f.walkable and not f.water, f.floor)
	check("a pool made with any frame of the water becomes the first frame of ours", p.floor == id("tilestest:pool") and p.water and not p.lava, p.floor)
	check("a tile that is not named stays", b.floor == id("Wood"), b.floor)
	check("a script can put one down", sam_set_tile(8, 8, 0, id("tilestest:hot")) and sam_get_tile(8, 8).lava, sam_get_tile(8, 8).floor)
	check("\"liquid\": \"none\" beats a file called lava", sam_set_tile(9, 8, 0, id("tilestest:red")) and not sam_get_tile(9, 8).lava and sam_get_tile(9, 8).walkable)
	check("past the last one is refused", sam_set_tile(9, 9, 0, id("tilestest:wall") + 1) == false)
	sam_set_tile(8, 8, 0, id("Dirt"))
end

function on_event(e)
	if e.name ~= "game.on_level_entered" or e.player ~= 0 then return end
	tick = 0
	phase = ({ [""] = "mines", tiletest = "painted", tiletestodd = "odd", minetown = "town" })[sam_get_level_info().map]
end

function on_tick()
	tick = tick + 1
	if tick ~= 25 then return end
	if phase == "mines" then numbers(); mines(); sam_travel_to_map("tiletest")
	elseif phase == "painted" then painted(); sam_travel_to_map("tiletestodd")
	elseif phase == "odd" then
		check("a map that only starts with the same name is not painted", sam_get_tile(0, 0).wall == 12, sam_get_tile(0, 0).wall)
		sam_travel_to_map("minetown")
	elseif phase == "town" then
		check("nor one of the game's", count("wall", id("CobblestoneMineWall")) > 100, count("wall", id("CobblestoneMineWall")))
		sam_test_done(pass, fail)
	end
end
