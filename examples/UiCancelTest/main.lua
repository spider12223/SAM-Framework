-- Ui Cancel Test: ui.on_cancel, unattended.
--
--   tools/run_mod_test.sh UiCancelTest --escape 300,400,500,600   ->  PASS, exit code 0
--
-- --escape stands in for the Escape key: it holds the key down on the listed game ticks, counted as this mod's
-- on_tick calls from game start (the first on_tick call is tick 1), before the engine's Escape check runs.
--
--   tick 250  modal panels "a" and "b" open;      press at 300: two events, "a" and "b", each with player 0 and this
--             mod; the handler closes "b" at once, and "a" is still open afterwards (S.A.M never closes a panel);
--   tick 350  "a" closed, non-modal "c" opened;   press at 400: no event;
--   tick 450  everything closed;                  press at 500: no event;
--   tick 550  modal "a" opened again;             press at 600: one event.
-- Each press is judged 50 ticks later, counting every event in between.

local pass, fail = 0, 0
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1 end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local events = {}   -- ui.on_cancel events since the last press was judged
local function seen()
	local out = {}
	for _, e in ipairs(events) do out[#out + 1] = tostring(e.panel) .. "/p" .. tostring(e.player) .. "/" .. tostring(e.mod) end
	return #events .. " [" .. table.concat(out, " ") .. "]"
end

local function openModal(id) return sam_ui_open(id, 100, 100, 300, 200, id, true) end

local function finish()
	sam_log(string.format("UI CANCEL RESULT: %d passed, %d FAILED", pass, fail))
	sam_test_done(pass, fail)
end

function on_event(e)
	if e.name ~= "ui.on_cancel" then return end
	events[#events + 1] = { panel = e.panel, player = e.player, mod = e.mod }
	if e.panel == "b" then sam_ui_close("b") end   -- a handler may close panels while S.A.M walks them
end

-- { tick, what to do }: the presses are at 300, 400, 500 and 600
local script = {
	[250] = function()
		check("modal panel a opens", openModal("a") == true)
		check("modal panel b opens", openModal("b") == true)
	end,
	[350] = function()
		local a, b = events[1], events[2]
		check("Escape over two modal panels fires two events", #events == 2, seen())
		check("the first is panel a, player 0, this mod", a and a.panel == "a" and a.player == 0 and a.mod == "ui_cancel_test", seen())
		check("the second is panel b, player 0, this mod", b and b.panel == "b" and b.player == 0 and b.mod == "ui_cancel_test", seen())
		check("the handler closed b", sam_ui_is_open("b") == false)
		check("S.A.M did not close a", sam_ui_is_open("a") == true)
		check("a is still drawable", sam_ui_label("a", "l", 10, 10, 100, "still here") == true)
		events = {}
		sam_ui_close("a")
		check("non-modal panel c opens", sam_ui_open("c", 500, 100, 200, 100, "c", false) == true)
	end,
	[450] = function()
		check("Escape over a non-modal panel fires nothing", #events == 0, seen())
		events = {}
		sam_ui_close()
		check("every panel is closed", not sam_ui_is_open("a") and not sam_ui_is_open("b") and not sam_ui_is_open("c"))
	end,
	[550] = function()
		check("Escape with no panel open fires nothing", #events == 0, seen())
		events = {}
		check("modal panel a opens again", openModal("a") == true)
	end,
	[650] = function()
		check("a later press over a modal panel fires one event", #events == 1 and events[1].panel == "a" and events[1].player == 0, seen())
		finish()
	end,
}

local ticks = 0
function on_tick()
	ticks = ticks + 1
	if ticks > 2000 then
		check("the test finished in time", false, "tick " .. ticks)
		finish()
		return
	end
	local f = script[ticks]
	if f then f() end
end
