-- Fails on purpose: --seed says how. 1 = a check, 2 = a script error, 3 = the player dies, 4 = never finishes.
local n = 0
function on_tick(e)
    n = n + 1
    if n ~= 60 then return end
    local way = sam_get_seed()
    sam_log("WHYTEST way " .. tostring(way))
    if way == 1 then sam_log("FAIL  two and two make 4, not 5"); sam_test_done(0, 1) end
    if way == 2 then local nothing = nil; nothing.field = 1 end
    if way == 3 then sam_deal_damage(sam_get_player_uid(0), 5000) end
end
