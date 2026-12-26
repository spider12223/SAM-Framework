-- Card Chooser: every level deals three cards and you keep one. The same card again makes it stronger.
-- To add a card, add a line. `each` is what one level of it gives; `stat` ones need nothing else.
local CARDS = {
    { id = "strength", name = "Strength", icon = "strengthbuff", each = 2, stat = "STR", text = "+%d strength" },
    { id = "dexterity", name = "Dexterity", icon = "dexbuff", each = 2, stat = "DEX", text = "+%d dexterity" },
    { id = "mind", name = "Bright Mind", icon = "inspiration", each = 2, stat = "INT", text = "+%d intelligence" },
    { id = "skin", name = "Thick Skin", icon = "defensebuff", each = 2, stat = "AC", text = "+%d armor" },
    { id = "feet", name = "Quick Feet", icon = "celerity", each = 6, stat = "SPEED", percent = true, text = "Walk %d%% faster" },
    { id = "hands", name = "Quick Hands", icon = "zeal", each = 10, text = "Attack %d%% faster" },
    { id = "vampire", name = "Vampire", icon = "bloodlust", each = 2, text = "+%d health\nfor every kill" },
    { id = "greed", name = "Greed", icon = "wealth", each = 8, text = "+%d gold\nfor every kill" },
    { id = "hunter", name = "Executioner", icon = "targeting", each = 25, text = "+%d%% damage to\nthe badly hurt" },
    { id = "rage", name = "Berserker", icon = "battle", each = 20, text = "+%d%% damage while\nbadly hurt" },
}
local W, H, GAP = 184, 264, 24
local SAFE_TICKS = 500   -- nobody dies while reading, and nobody hides behind the cards either

local hands = {}      -- [player] = { cards = { [id] = level }, owed = picks to make, taken = picks made, three = what lies on the table }
local before = nil    -- the game speed to go back to

local function hand(p)
    hands[p] = hands[p] or sam_world_load("p" .. p) or { cards = {}, owed = 0, taken = 0 }
    return hands[p]
end
local function level(p, id) return hand(p).cards[id] or 0 end
local function player_of(uid)
    for p = 0, 3 do if uid ~= 0 and sam_get_player_uid(p) == uid then return p end end
end
local function badly_hurt(uid) return (sam_get_hp(uid) or 1) * 2 < (sam_get_max_hp(uid) or 1) end

local function apply(p)
    for _, c in ipairs(CARDS) do
        local n = level(p, c.id) * c.each
        if c.stat and n > 0 then sam_add_stat_modifier(p, c.stat, "card", c.percent and 0 or n, c.percent and 1 + n / 100 or 1) end
    end
    if level(p, "hands") > 0 then sam_set_attack_speed(p, math.min(4, 1 + level(p, "hands") * 0.1)) end
end

local function put_away(p)
    sam_ui_close("table" .. p, p)
    sam_cancel_timer("safe" .. p)
    sam_cancel_timer("ready" .. p)
    if sam_get_player_uid(p) then sam_set_damage_immune(sam_get_player_uid(p), false) end
    if before then sam_set_game_speed(before); before = nil end
end

local function centered(tab, id, x, y, text, color, p)
    for line in text:gmatch("[^\n]+") do
        sam_ui_label(tab, id .. y, x + (W - (sam_ui_text_size(line) or W)) // 2, y, W, line, color, p)
        y = y + 20
    end
end

local function deal(p)
    local h, uid, tab, width = hand(p), sam_get_player_uid(p), "table" .. p, 3 * W + 2 * GAP + 48
    local function to_go() sam_ui_label(tab, "owed", width - 90, 14, 80, h.owed > 1 and h.owed .. " to go" or "", nil, p) end
    if h.owed < 1 or not uid or sam_get_stat(p, "HP") < 1 then return end
    if sam_ui_is_open(tab, p) then return to_go() end
    for q = 0, 3 do if sam_ui_is_open("table" .. q, p) then return end end   -- split screen shares one set of panels
    if not h.three then
        local left = {}
        h.three = {}
        for i = 1, #CARDS do left[i] = i end
        for i = 1, 3 do h.three[i] = CARDS[table.remove(left, sam_random("p" .. p .. "pick" .. h.taken, 1, #left))].id end
        sam_world_save("p" .. p, h)   -- leaving and coming back deals the same three
    end

    sam_ui_open(tab, (1280 - width) // 2, 190, width, H + 72, sam_player_count() > 1 and "Player " .. p + 1 .. ": choose a card" or "Choose a card", true, p)
    to_go()
    for i, id in ipairs(h.three) do
        local x, y, n = 24 + (i - 1) * (W + GAP), 48, level(p, id) + 1
        for _, c in ipairs(CARDS) do
            if c.id == id then
                sam_ui_image(tab, "card" .. i, x, y, W, H, "art/card.png", nil, p)
                sam_ui_image(tab, "icon" .. i, x + 60, y + 32, 64, 64, "game:images/ui/HUD/statusfx/" .. c.icon .. ".png", nil, p)
                centered(tab, "name" .. i, x, y + 116, c.name, 0xFFDC96FF, p)
                centered(tab, "text" .. i, x, y + 162, c.text:format(n * c.each), nil, p)
                centered(tab, "level" .. i, x, y + 226, n > 1 and "Level " .. (n - 1) .. " > " .. n or "New", n > 1 and 0x8CE68CFF or 0xAA9A8CFF, p)
            end
        end
    end
    sam_set_damage_immune(uid, true)
    sam_set_timer("safe" .. p, SAFE_TICKS, function() if sam_get_player_uid(p) then sam_set_damage_immune(sam_get_player_uid(p), false) end end)
    local speed = sam_get_game_speed()
    if sam_player_count() < 2 and not before and sam_set_game_speed(0.1) then before = speed end
    -- half a second before a card can be taken: you were swinging when this opened
    sam_set_timer("ready" .. p, before and 3 or 25, function()
        for i = 1, 3 do
            sam_ui_button(tab, "take" .. i, 24 + (i - 1) * (W + GAP), 48, W, H, "", p)
            sam_ui_button_style(tab, "take" .. i, { image = "art/clear.png", hover = "art/glow.png" }, p)
        end
    end)
end

local function take(p, i)
    local h = hand(p)
    local id = h.three and h.three[i]
    if not id then return end
    h.cards[id], h.owed, h.taken, h.three = level(p, id) + 1, h.owed - 1, h.taken + 1, nil
    sam_world_save("p" .. p, h)
    put_away(p)
    apply(p)
    for _, c in ipairs(CARDS) do
        if c.id == id then sam_message(p, c.name .. " " .. h.cards[id] .. ": " .. c.text:format(h.cards[id] * c.each):gsub("\n", " ")) end
    end
    for q = 0, 3 do deal(q) end
end

function on_event(e)
    if e.name == "player.on_level_up" then
        hand(e.player).owed = hand(e.player).owed + 1
        sam_world_save("p" .. e.player, hand(e.player))
        deal(e.player)
    elseif e.name == "ui.on_click" and e.mod == "cards" then take(tonumber(e.panel:sub(-1)), tonumber(e.widget:sub(-1)))

    elseif e.name == "on_monster_died" then
        local p = player_of(e.killer_uid)
        if p and level(p, "vampire") > 0 then sam_heal(e.killer_uid, level(p, "vampire") * 2) end
        if p and level(p, "greed") > 0 then sam_grant_gold(p, level(p, "greed") * 8) end
    elseif e.name == "on_damage_multiplier" then
        local p = player_of(e.attacker_uid)
        if p and level(p, "hunter") > 0 and badly_hurt(e.target_uid) then sam_add_damage_multiplier(level(p, "hunter") * 0.25) end
        if p and level(p, "rage") > 0 and badly_hurt(e.attacker_uid) then sam_add_damage_multiplier(level(p, "rage") * 0.2) end

    elseif e.name == "game.on_game_start" then   -- a new run, or one continued from a save
        hands[e.player] = nil
        put_away(e.player)
        apply(e.player)
    elseif e.name == "player.on_death" then put_away(e.player)
    end
    if e.name == "game.on_game_start" or e.name == "game.on_level_entered" or e.name == "player.on_player_revived" then
        sam_set_timer("deal" .. e.player, 50, function() deal(e.player) end)   -- a card still owed
    end
end
