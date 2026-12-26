-- Endless Mode: the game is as it always was until you win. Then you may finish, or go deeper for as long as you last.
-- Below floor 35 the game has no more floors of its own, so this gives it the same ones again, from the mines down.
local LAST, DEEPEST = 35, 250   -- S.A.M takes floor numbers up to 250
local HARDER = 0.05             -- health and damage, for every floor below the last
local MAPS = {}                 -- what the game's own maps/levels.txt says for floors 1 to 35; "gen:" is a set of rooms
for _, part in ipairs({ { "gen:mine", 4 }, { "minetoswamp", 1 }, { "gen:swamp", 4 }, { "swamptolabyrinth", 1 }, { "gen:labyrinth", 4 },
    { "labyrinthtoruins", 1 }, { "gen:ruins", 4 }, { "boss", 1 }, { "gen:hell", 3 }, { "hellboss", 1 }, { "hamlet", 1 },
    { "gen:caves", 4 }, { "cavestocitadel", 1 }, { "gen:citadel", 4 }, { "sanctum", 1 } }) do
    for _ = 1, part[2] do MAPS[#MAPS + 1] = part[1] end
end

local finish = false   -- somebody chose to finish: the next press of the portal is the game's own

local function go_deeper()
    local floor = math.min(sam_get_floor() + 1, DEEPEST)
    if floor <= LAST then return sam_travel_to_level(floor) end
    local map = MAPS[(floor - 1) % LAST + 1]
    sam_travel_to_map((map:gsub("^gen:", "")), { floor = floor })
end

local function ask(player)
    sam_ui_open("end", 440, 260, 400, 150, "You made it out. Is that enough?", true, player)
    sam_ui_button("end", "deeper", 30, 80, 160, 36, "Go deeper", player)
    sam_ui_button("end", "finish", 210, 80, 160, 36, "Finish the run", player)
end

local strong = {}      -- uid -> the floor it was made stronger on, so nobody gets it twice

local function is_foe(uid)
    if sam_get_follower_leader(uid) then return false end
    for p = 0, 3 do
        local player = sam_get_player_uid(p)
        if player then return sam_is_enemy(uid, player) end
    end
    return false
end

local function stronger(uid)
    local floor = sam_get_floor()
    if strong[uid] == floor or not is_foe(uid) then return end
    strong[uid] = floor
    local by = 1 + (floor - LAST) * HARDER
    local health = math.min(32767, math.floor(sam_get_monster_stat(uid, "MAXHP") * by))
    sam_set_monster_stat(uid, "MAXHP", health)
    sam_set_monster_stat(uid, "HP", health)
    sam_add_monster_stat_modifier(uid, "ATTACK", "endless", 0, by)
end

local function arrived()
    local here = sam_get_level_info()
    if here.floor <= LAST then return end
    for _, uid in ipairs(sam_find_entities(here.width / 2, here.height / 2, here.width + here.height, "monster")) do stronger(uid) end
    local best = sam_load_data("deepest") or LAST
    if here.floor > best then sam_save_data("deepest", here.floor) end
    for p = 0, 3 do
        if sam_get_player_uid(p) then
            sam_message(p, "Endless: floor " .. here.floor .. ". Monsters are " .. math.floor((here.floor - LAST) * HARDER * 100 + 0.5) .. "% stronger. "
                .. (here.floor > best and "Your deepest yet!" or "Your deepest is " .. best .. "."))
        end
    end
end

function on_event(e)
    if e.name == "player.on_before_exit" and e.kind ~= "mod" then
        if e.kind == "victory" then
            if finish then return end
            e.message = ""
            if not sam_ui_is_open("end", e.player) then ask(e.player) end
            return false
        elseif e.floor >= LAST then
            e.message = ""
            go_deeper()
            return false
        end

    elseif e.name == "ui.on_click" and e.mod == "endless" then
        sam_ui_close("end", e.player)
        if e.widget == "deeper" then return go_deeper() end
        finish = true
        sam_message(e.player, "Step into the portal once more to finish.")
    elseif e.name == "ui.on_cancel" and e.mod == "endless" then sam_ui_close("end", e.player)

    -- half a second, so the floor is full. A run continued from a save starts here too.
    elseif (e.name == "game.on_level_entered" or e.name == "game.on_game_start") and e.player == 0 then
        finish = false
        sam_ui_close("end", -1)
        sam_set_timer("arrived", 25, arrived)
    elseif e.name == "world.on_monster_spawned" and e.floor > LAST then
        stronger(e.monster_uid)
    end
end
