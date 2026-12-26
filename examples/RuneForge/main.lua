-- Rune Forge: a button of the mod's own inside the game's inventory, and a weapon that shows what was done to it.
local PRICE, DAMAGE = 100, 3
local BLUE = 0x78C8FFFF

local function carve(player, uid)
    local item = sam_get_item(uid)   -- the answer took a moment: look again before changing anything
    if not item or sam_get_item_category(item.type) ~= "WEAPON" then return sam_message(player, "Runes only hold in a weapon.") end
    if sam_get_item_data(uid, "rune") then return sam_message(player, "It carries a rune already.") end
    if sam_get_stat(player, "GOLD") < PRICE then return sam_message(player, "A rune costs " .. PRICE .. " gold.") end
    if not sam_set_item_data(uid, "rune", true) then return end
    sam_grant_gold(player, -PRICE)
    sam_customize_item(uid, {
        name_color = BLUE, frame = BLUE, badge = "art/badge.png",
        rows = { { icon = "art/rune.png", text = "+" .. DAMAGE .. " damage" } },
        label = "Runed", label_color = BLUE,
    })
end

function on_event(e)
    if e.name == "game.on_game_start" then
        -- -1: on every player's screen, and on the screen of one who joins later
        sam_ui_open("forge", 0, 0, 26, 26, "", false, -1)
        sam_ui_button("forge", "carve", 0, 0, 26, 26, "", -1)
        sam_ui_button_style("forge", "carve", { image = "art/button.png", hover = "art/button_hover.png", pressed = "art/button_pressed.png", tip = "Carve a rune: " .. PRICE .. " gold" }, -1)
        sam_ui_attach("forge", "character", "bottomleft", 0, -16, -1)
        sam_set_item_action("WEAPON", "Carve a rune", -1)   -- the same thing for a controller

    elseif e.name == "ui.on_click" and e.mod == "runeforge" then
        sam_pick_item("carve", { text = "Carve a rune into which weapon?", items = "WEAPON", without_data = "rune" }, e.player)
    elseif e.name == "player.on_item_picked" and e.mod == "runeforge" and e.item_uid ~= 0 then carve(e.player, e.item_uid)
    elseif e.name == "ui.on_item_drop" and e.mod == "runeforge" then carve(e.player, e.item_uid)
    elseif e.name == "player.on_item_action" and e.action == "Carve a rune" then carve(e.player, e.item_uid)

    elseif e.name == "player.on_before_hit" then   -- makes the words in the box true
        for _, it in ipairs(sam_get_inventory(e.player) or {}) do
            if it.equipped and it.type == e.weapon_type and sam_get_item_data(it.uid, "rune") then e.damage = e.damage + DAMAGE end
        end
    end
end
