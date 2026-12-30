-- The hotbar's slot box painted neon pink, the selected slot swapped for one of the game's own white squares.
-- What the game then draws is read by -samtestprobe=uitheme and judged by check_log.sh.

local pass, fail = 0, 0
local function check(name, ok)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name)
	if not ok then sam_log("  failed: " .. name) end
end

local HOTBAR = "images/ui/HUD/hotbar/"
check("a whole folder can be coloured", sam_set_ui_color(HOTBAR .. "*", 0x00FF00FF))
check("one picture in it can have its own colour", sam_set_ui_color(HOTBAR .. "HUD_Quickbar_Slot_Box_02.png", 0xFF33CCFF))
check("another can be swapped", sam_set_ui_image("*#" .. HOTBAR .. "HUD_Quickbar_Slot_HighlightBox_02.png", "game:images/system/white.png"))
check("a picture the game does not have is refused", not sam_set_ui_color("images/ui/HUD/hotbar/nope.png", 0xFF33CCFF))
check("so is a start nothing begins with", not sam_set_ui_color("images/ui/HUD/nothing_*", 0xFF33CCFF))
check("so is everything at once", not sam_set_ui_color("*", 0xFF33CCFF))
check("a mod picture that is not there is refused", not sam_set_ui_image(HOTBAR .. "HUD_Quickbar_Slot_Box_02.png", "nope.png"))

local tick = 0
function on_tick()
	tick = tick + 1
	if tick == 100 then sam_test_done(pass, fail) end
end
