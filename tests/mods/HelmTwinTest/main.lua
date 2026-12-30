-- HelmTwinTest: an item's "worn_like", and sam_get_limb.
--
--   tools/run_mod_test.sh HelmTwinTest,HelmTwinJS
--
-- THE BUG. Barony places a hat or mask by matching its MODEL against its own models (the
-- per-body model_positions.json tables and hardcoded HAT_* checks), and picks the arm and leg
-- models for gloves and boots by matching the item TYPE against its own types. A mod item with
-- its own .vox matches none of them: a hat built on its side like the game's hats was worn
-- sideways (the More Classes plague hat), and custom gloves or boots drew nothing.
--
-- HOW IT IS TESTED. A human and a goblin are spawned beside the player and paralysed, so no
-- attack pose changes a limb between samples. Each item is put on with sam_monster_equip and
-- the part is read back with sam_get_limb: its model (sprite), its turn (roll), the point it is
-- drawn from (focal) and its scale. Every mod item must come out EXACTLY where its vanilla twin
-- does, on both bodies, while the control (the same model with no worn_like) must not. The
-- human and the goblin place the twin differently, so a fix that hardcoded one body's numbers
-- would fail on the other. Each sample is taken twice, three ticks apart, and must not move.
--
-- All the mod models are the same .vox under different paths, because the engine shares one
-- model index per path and a shared index would carry the fix to the control as well.
--
-- THE PLAYER. A script cannot put anything on the player, so after the unattended part the
-- test hands the player a set and waits 40 seconds for someone to wear them (longer once they
-- start). If nobody does, those checks are logged as skipped and the run still passes.
--
-- JS. The companion mod HelmTwinJS answers "helmtwin:ask_js" by reading the same limb with the
-- JavaScript sam_get_limb, so the two runtimes are compared on the same entity in the same tick.

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local EPS = 1e-4
local PI2 = math.pi / 2
local function near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < EPS end
local PLACE = { "roll", "focalx", "focaly", "focalz", "scalex", "scaley", "scalez" }
local function samePlace(a, b)
	if not a or not b then return false end
	for _, k in ipairs(PLACE) do if not near(a[k], b[k]) then return false end end
	return true
end
local function fmt(l)
	if not l then return "nil" end
	return string.format("sprite %d roll %.4f focal %.3f,%.3f,%.3f scale %.3f,%.3f,%.3f", l.sprite, l.roll,
		l.focalx, l.focaly, l.focalz, l.scalex, l.scaley, l.scalez)
end
local function vs(a, b) return fmt(a) .. "  vs  " .. fmt(b) end

local me, px, py
local spawned = {}
local usedTile = {}
local function spawnNear(name)
	for r = 2, 6 do
		for dx = -r, r do for dy = -r, r do
			local key = (px + dx) .. "," .. (py + dy)
			-- One creature per tile. sam_is_spawnable does not count creatures, so the first run
			-- put all three on the same tile.
			if (math.abs(dx) == r or math.abs(dy) == r) and not usedTile[key] and sam_is_spawnable(px + dx, py + dy) then
				usedTile[key] = true
				local uid = sam_spawn_monster(px + dx, py + dy, name)
				if uid then spawned[#spawned + 1] = uid; return uid end
			end
		end end
	end
	return nil
end

local PARTS = { "helmet", "mask", "right_arm", "right_leg" }
local function readAll(uid)
	local t = {}
	for _, p in ipairs(PARTS) do t[p] = sam_get_limb(uid, p) end
	return t
end
local function stable(a, b)
	for _, p in ipairs(PARTS) do
		local x, y = a[p], b[p]
		if (x == nil) ~= (y == nil) then return false end
		if x and (x.sprite ~= y.sprite or not samePlace(x, y)) then return false end
	end
	return true
end

-- R[body][key] = { helmet = limb, mask = limb, right_arm = limb, right_leg = limb }
local R = { human = {}, goblin = {} }
local uidOf = {}
local steps = {}
local function step(body, key, set) steps[#steps + 1] = { body = body, key = key, set = set } end
-- sam_monster_equip and sam_monster_unequip drop what was worn onto the floor, and a human
-- picks up and puts on a better piece lying beside it (the first run caught one swapping the
-- plain hat for the bounty hunter hat it had just dropped). So every dropped item is cleared.
local function clearFloor(uid)
	local x, y = sam_get_position(uid)
	if not x then return end
	for _, it in ipairs(sam_find_entities(x, y, 4, "item") or {}) do sam_remove_entity(it) end
end
local function wear(body, slot, item)
	return function(uid)
		if not sam_monster_equip(uid, slot, item) then
			check("sam_monster_equip " .. item .. " (" .. slot .. ") on the " .. body, false, "refused")
		end
		clearFloor(uid)
	end
end
local function strip(slots)
	return function(uid)
		for _, s in ipairs(slots) do sam_monster_unequip(uid, s) end
		clearFloor(uid)
	end
end

local HATS = { "HAT_BOUNTYHUNTER", "helmtwin:hat_borrowed", "helmtwin:hat_fixed", "helmtwin:hat_plain",
	"LEATHER_HELM", "HAT_WIZARD", "helmtwin:hat_wizlike" }
local MASKS = { "MASK_BANDIT", "helmtwin:mask_fixed", "helmtwin:mask_plain", "TOOL_BLINDFOLD",
	"TOOL_GLASSES", "helmtwin:mask_glasses" }
local PAIRS = {
	{ "HAT_BOUNTYHUNTER", "MASK_BANDIT" }, { "helmtwin:hat_fixed", "MASK_BANDIT" },
	{ "helmtwin:hat_plain", "MASK_BANDIT" }, { "HAT_BOUNTYHUNTER", "helmtwin:mask_fixed" },
}

local jsAnswer = nil
local function buildSteps()
	for _, body in ipairs({ "human", "goblin" }) do
		step(body, nil, strip({ "helmet", "mask" }))
		for _, h in ipairs(HATS) do step(body, "helm:" .. h, wear(body, "helmet", h)) end
		-- A hat whose only model of its own is its CURSED look (it borrows LEATHER_HELM otherwise).
		for _, b in ipairs({ { "cursed", -1 }, { "plain", 0 } }) do
			step(body, "helm:states_" .. b[1], function(uid)
				if not sam_monster_equip(uid, "helmet", "helmtwin:hat_states", b[2]) then
					check("sam_monster_equip helmtwin:hat_states (" .. b[1] .. ") on the " .. body, false, "refused")
				end
				clearFloor(uid)
			end)
		end
		step(body, nil, strip({ "helmet" }))
		for _, m in ipairs(MASKS) do step(body, "mask:" .. m, wear(body, "mask", m)) end
		for _, pr in ipairs(PAIRS) do
			step(body, "pair:" .. pr[1] .. "+" .. pr[2], function(uid)
				wear(body, "helmet", pr[1])(uid); wear(body, "mask", pr[2])(uid)
			end)
		end
		step(body, nil, strip({ "helmet", "mask" }))
		-- Boots on both bodies. GAUNTLETS / IRON_BOOTS are worn again just before each default
		-- item, so a custom pair that drew nothing would be caught still wearing them.
		for i, b in ipairs({ "IRON_BOOTS", "helmtwin:boots_fixed", "LEATHER_BOOTS", "IRON_BOOTS",
			"helmtwin:boots_default" }) do
			step(body, "boots" .. i .. ":" .. b, wear(body, "shoes", b))
		end
	end
	-- Gloves: only the human body draws them (the goblin's arms never ask for a glove model).
	for i, g in ipairs({ "GAUNTLETS", "helmtwin:gloves_fixed", "GLOVES", "GAUNTLETS", "helmtwin:gloves_default" }) do
		step("human", "gloves" .. i .. ":" .. g, wear("human", "gloves", g))
	end
	-- JS reads the human's twin-placed hat in the same tick as Lua does.
	step("human", "js", function(uid)
		wear("human", "helmet", "helmtwin:hat_fixed")(uid)
	end)
end

local function evaluate()
	local function L(body, key, part) local r = R[body][key]; return r and r[part] end
	for _, body in ipairs({ "human", "goblin" }) do
		local twin = L(body, "helm:HAT_BOUNTYHUNTER", "helmet")
		local leather = L(body, "helm:LEATHER_HELM", "helmet")
		local borrowed = L(body, "helm:helmtwin:hat_borrowed", "helmet")
		local fixed = L(body, "helm:helmtwin:hat_fixed", "helmet")
		local plain = L(body, "helm:helmtwin:hat_plain", "helmet")
		local wizard = L(body, "helm:HAT_WIZARD", "helmet")
		local wizlike = L(body, "helm:helmtwin:hat_wizlike", "helmet")
		local B = "[" .. body .. "] "
		check(B .. "READER: the vanilla bounty hunter hat is turned upright (roll pi/2)", twin and near(twin.roll, PI2), fmt(twin))
		check(B .. "READER: a leather helm is not turned (roll 0)", leather and near(leather.roll, 0), fmt(leather))
		check(B .. "READER: and sits elsewhere than the hat", twin and leather and not samePlace(twin, leather), vs(twin, leather))
		check(B .. "model_from_item, the path that already worked, sits exactly like its twin", samePlace(borrowed, twin)
			and borrowed.sprite == twin.sprite, vs(borrowed, twin))
		check(B .. "WORN_LIKE: a mod hat with its own model sits exactly like HAT_BOUNTYHUNTER", samePlace(fixed, twin), vs(fixed, twin))
		check(B .. "and still draws its OWN model", fixed and twin and fixed.sprite ~= twin.sprite
			and fixed.model == "models/helmtwin/hat_a.vox", fixed and (tostring(fixed.sprite) .. " " .. tostring(fixed.model)) or "nil")
		check(B .. "CONTROL: the same model without worn_like is not turned (the sideways bug)", plain and near(plain.roll, 0)
			and not samePlace(plain, twin), vs(plain, twin))
		check(B .. "CONTROL: it sits where a leather helm sits, as before", samePlace(plain, leather), vs(plain, leather))
		check(B .. "WORN_LIKE HAT_WIZARD follows the hardcoded wizard-hat rules too", samePlace(wizlike, wizard)
			and not samePlace(wizard, twin), vs(wizlike, wizard))
		local sCursed = L(body, "helm:states_cursed", "helmet")
		local sPlain = L(body, "helm:states_plain", "helmet")
		check(B .. "MODEL_STATES: a hat whose only own model is its cursed look sits like its twin when cursed",
			samePlace(sCursed, twin) and sCursed.model == "models/helmtwin/hat_d.vox", vs(sCursed, twin))
		check(B .. "MODEL_STATES: and uncursed it wears the borrowed leather helm, placed as one", samePlace(sPlain, leather)
			and sPlain.sprite == leather.sprite, vs(sPlain, leather))

		local bandit = L(body, "mask:MASK_BANDIT", "mask")
		local mfixed = L(body, "mask:helmtwin:mask_fixed", "mask")
		local mplain = L(body, "mask:helmtwin:mask_plain", "mask")
		local blind = L(body, "mask:TOOL_BLINDFOLD", "mask")
		local glasses = L(body, "mask:TOOL_GLASSES", "mask")
		local mglasses = L(body, "mask:helmtwin:mask_glasses", "mask")
		check(B .. "WORN_LIKE: a mod mask sits exactly like MASK_BANDIT", samePlace(mfixed, bandit), vs(mfixed, bandit))
		check(B .. "CONTROL: a mod mask without it sits like a blindfold, not like the bandit mask",
			samePlace(mplain, blind) and not samePlace(mplain, bandit), vs(mplain, bandit))
		check(B .. "WORN_LIKE TOOL_GLASSES places it like worn glasses", samePlace(mglasses, glasses), vs(mglasses, glasses))
		check(B .. "but it draws its own model, not the glasses", mglasses and glasses and mglasses.sprite ~= glasses.sprite
			and mglasses.model == "models/helmtwin/mask_c.vox", mglasses and (tostring(mglasses.sprite) .. " " .. tostring(mglasses.model)) or "nil")

		local function pair(h, m, part) return L(body, "pair:" .. h .. "+" .. m, part) end
		local vh, vm = pair("HAT_BOUNTYHUNTER", "MASK_BANDIT", "helmet"), pair("HAT_BOUNTYHUNTER", "MASK_BANDIT", "mask")
		check(B .. "WITH A MASK: the mod hat fits the bandit mask exactly like the vanilla hat does",
			samePlace(pair("helmtwin:hat_fixed", "MASK_BANDIT", "helmet"), vh)
			and samePlace(pair("helmtwin:hat_fixed", "MASK_BANDIT", "mask"), vm),
			vs(pair("helmtwin:hat_fixed", "MASK_BANDIT", "helmet"), vh))
		if body == "human" then
			-- Only the human's bandit mask (its first variant) is an oversize mask that refits a hat;
			-- the goblin's is not, so there the pair checks above compare against an unfitted hat.
			check(B .. "WITH A MASK: the vanilla hat is fitted to it (not the same as without one)", vh and twin and not samePlace(vh, twin), vs(vh, twin))
		end
		check(B .. "WITH A MASK, CONTROL: the plain mod hat is not fitted like the vanilla one",
			not samePlace(pair("helmtwin:hat_plain", "MASK_BANDIT", "helmet"), vh), vs(pair("helmtwin:hat_plain", "MASK_BANDIT", "helmet"), vh))
		check(B .. "WITH A MASK: the mod mask under the vanilla hat sits like the bandit mask",
			samePlace(pair("HAT_BOUNTYHUNTER", "helmtwin:mask_fixed", "mask"), vm)
			and samePlace(pair("HAT_BOUNTYHUNTER", "helmtwin:mask_fixed", "helmet"), vh),
			vs(pair("HAT_BOUNTYHUNTER", "helmtwin:mask_fixed", "mask"), vm))

		local function leg(i, b) local l = L(body, "boots" .. i .. ":" .. b, "right_leg"); return l and l.sprite end
		check(B .. "BOOTS: worn_like IRON_BOOTS draws the iron boots' leg", leg(2, "helmtwin:boots_fixed") ~= nil
			and leg(2, "helmtwin:boots_fixed") == leg(1, "IRON_BOOTS"), tostring(leg(2, "helmtwin:boots_fixed")) .. " vs " .. tostring(leg(1, "IRON_BOOTS")))
		check(B .. "BOOTS: without it a mod pair draws leather boots, not the iron ones it replaced",
			leg(5, "helmtwin:boots_default") == leg(3, "LEATHER_BOOTS") and leg(5, "helmtwin:boots_default") ~= leg(4, "IRON_BOOTS"),
			tostring(leg(5, "helmtwin:boots_default")) .. " vs leather " .. tostring(leg(3, "LEATHER_BOOTS")) .. ", iron " .. tostring(leg(4, "IRON_BOOTS")))
	end

	-- The two bodies place the same vanilla hat differently, so the hat cannot be passing on
	-- numbers that only fit one of them.
	check("the human and the goblin place HAT_BOUNTYHUNTER differently (so each body was checked on its own numbers)",
		not samePlace(L("human", "helm:HAT_BOUNTYHUNTER", "helmet"), L("goblin", "helm:HAT_BOUNTYHUNTER", "helmet")),
		vs(L("human", "helm:HAT_BOUNTYHUNTER", "helmet"), L("goblin", "helm:HAT_BOUNTYHUNTER", "helmet")))

	local function arm(i, g) local l = L("human", "gloves" .. i .. ":" .. g, "right_arm"); return l and l.sprite end
	check("GLOVES: worn_like GAUNTLETS draws the gauntlet arm", arm(2, "helmtwin:gloves_fixed") ~= nil
		and arm(2, "helmtwin:gloves_fixed") == arm(1, "GAUNTLETS"), tostring(arm(2, "helmtwin:gloves_fixed")) .. " vs " .. tostring(arm(1, "GAUNTLETS")))
	check("GLOVES: without it a mod pair draws plain gloves, not the gauntlets it replaced",
		arm(5, "helmtwin:gloves_default") == arm(3, "GLOVES") and arm(5, "helmtwin:gloves_default") ~= arm(4, "GAUNTLETS"),
		tostring(arm(5, "helmtwin:gloves_default")) .. " vs gloves " .. tostring(arm(3, "GLOVES")) .. ", gauntlets " .. tostring(arm(4, "GAUNTLETS")))
end

-- ---------------------------------------------------------------------------------------
local phase = nil
local wait = 0
local idx = 0
local sampleA = nil
local playerWatch = nil

local function finish()
	for _, uid in ipairs(spawned) do sam_remove_entity(uid) end
	sam_log(string.format("HELMTWIN RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

-- The player, attended: grant a set and watch what gets worn.
local PLAYER_SET = { "HAT_BOUNTYHUNTER", "helmtwin:hat_fixed", "MASK_BANDIT", "helmtwin:mask_fixed",
	"GAUNTLETS", "helmtwin:gloves_fixed" }
local seen = { HELM = {}, MASK = {}, GLOVES = {} }
local function idName(id)
	for _, n in ipairs(PLAYER_SET) do if sam_item_id(n) == id then return n end end
	return nil
end
local function startPlayer()
	for _, n in ipairs(PLAYER_SET) do sam_grant_item(0, n) end
	sam_log("Wear them now: the bounty hunter hat and the twin hat, the bandit mask and the twin mask, the gauntlets "
		.. "and the twin gloves, one after the other (40 seconds to start, then 2 minutes).")
	playerWatch = { left = 2000, started = false, last = {}, settle = {} }
	phase = "player"
end
local function playerTick()
	local w = playerWatch
	w.left = w.left - 1
	for _, slot in ipairs({ "HELM", "MASK", "GLOVES" }) do
		local id = sam_get_equipped_item_id(0, slot)
		if id ~= w.last[slot] then
			w.last[slot] = id; w.settle[slot] = 6
			if idName(id) and not w.started then w.started = true; w.left = 6000 end
		elseif w.settle[slot] then
			w.settle[slot] = w.settle[slot] - 1
			if w.settle[slot] == 0 then
				w.settle[slot] = nil
				local n = idName(id)
				local part = (slot == "HELM" and "helmet") or (slot == "MASK" and "mask") or "right_arm"
				if n then seen[slot][n] = sam_get_limb(me, part); sam_log("  player wearing " .. n .. ": " .. fmt(seen[slot][n])) end
			end
		end
	end
	local function done(slot, a, b) return seen[slot][a] and seen[slot][b] end
	if w.left <= 0 or (done("HELM", PLAYER_SET[1], PLAYER_SET[2]) and done("MASK", PLAYER_SET[3], PLAYER_SET[4])
		and done("GLOVES", PLAYER_SET[5], PLAYER_SET[6])) then
		local pairsToCheck = {
			{ "HELM", PLAYER_SET[1], PLAYER_SET[2], "PLAYER: the twin hat on your own head sits exactly like the bounty hunter hat" },
			{ "MASK", PLAYER_SET[3], PLAYER_SET[4], "PLAYER: the twin mask sits exactly like the bandit mask" },
		}
		for _, c in ipairs(pairsToCheck) do
			if done(c[1], c[2], c[3]) then check(c[4], samePlace(seen[c[1]][c[3]], seen[c[1]][c[2]]), vs(seen[c[1]][c[3]], seen[c[1]][c[2]]))
			else sam_log("SKIP  " .. c[4] .. ": not both worn.") end
		end
		if done("GLOVES", PLAYER_SET[5], PLAYER_SET[6]) then
			check("PLAYER: the twin gloves draw the gauntlet arm", seen.GLOVES[PLAYER_SET[6]].sprite == seen.GLOVES[PLAYER_SET[5]].sprite,
				tostring(seen.GLOVES[PLAYER_SET[6]].sprite) .. " vs " .. tostring(seen.GLOVES[PLAYER_SET[5]].sprite))
		else
			sam_log("SKIP  PLAYER gloves: not both worn.")
		end
		phase = nil
		finish()
	end
end

local function startChecks()
	me = sam_get_player_uid(0)
	px, py = sam_get_position(me)

	-- sam_get_limb on the player (the child list is numbered one lower than a creature's).
	local torso, phelm = sam_get_limb(me, "torso"), sam_get_limb(me, "helm")
	check("sam_get_limb reads the player's torso", torso ~= nil and type(torso.sprite) == "number", fmt(torso))
	check("and the player's helmet ('helm' is accepted for 'helmet')", phelm ~= nil and type(phelm.roll) == "number", fmt(phelm))
	check("an unknown part is nil", sam_get_limb(me, "elbow") == nil, "elbow")
	check("so is an unknown uid", sam_get_limb(999999, "helmet") == nil, "uid 999999")

	-- A rat has no head or hands to dress, so sam_get_limb answers nil for it. It is checked and
	-- removed in the same tick: in the first run it was left loose and killed the paralysed human.
	local rat = spawnNear("rat")
	check("a rat has no humanoid parts: nil", rat ~= nil and sam_get_limb(rat, "helmet") == nil, tostring(rat))
	if rat then sam_remove_entity(rat) end

	local human, goblin = spawnNear("human"), spawnNear("goblin")
	check("a human and a goblin to dress", human ~= nil and goblin ~= nil, tostring(human) .. " " .. tostring(goblin))
	if not (human and goblin) then finish(); return end
	uidOf.human, uidOf.goblin = human, goblin
	for _, u in ipairs({ human, goblin }) do sam_apply_monster_effect(u, "PARALYZED", 100000) end
	-- The player is a barbarian in a leather helm, on a human body: the same numbers as a
	-- human creature in one, which checks the player's numbering against the creature's.
	R.playerHelm = phelm
	buildSteps()
	idx = 0
	phase = "settle"; wait = 15
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then phase = "start"; wait = 50 end
	if e.name == "helmtwin:js_answer" then jsAnswer = e end
end

local function nextStep()
	idx = idx + 1
	local s = steps[idx]
	if not s then
		evaluate()
		-- player vs creature numbering
		check("the player's leather helm sits like a human creature's (the player's parts are found at the right index)",
			samePlace(R.playerHelm, R.human["helm:LEATHER_HELM"] and R.human["helm:LEATHER_HELM"].helmet),
			vs(R.playerHelm, R.human["helm:LEATHER_HELM"] and R.human["helm:LEATHER_HELM"].helmet))
		check("the human lived through the whole run (nothing attacked it)", sam_get_position(uidOf.human) ~= nil, tostring(uidOf.human))
		startPlayer()
		return
	end
	s.set(uidOf[s.body])
	phase = "sample"; wait = 5; sampleA = nil
end

function on_tick(e)
	if not phase or phase == "player" then
		if phase == "player" then playerTick() end
		return
	end
	wait = wait - 1
	if wait > 0 then return end
	if phase == "start" then startChecks(); return end
	if phase == "settle" then nextStep(); return end
	if phase == "sample" then
		local s = steps[idx]
		if not s.key then nextStep(); return end
		local uid = uidOf[s.body]
		if not sampleA then sampleA = readAll(uid); wait = 3; return end
		local b = readAll(uid)
		if not stable(sampleA, b) then
			check("[" .. s.body .. "] " .. s.key .. " holds still between two samples", false, fmt(sampleA.helmet) .. " / arm "
				.. tostring(sampleA.right_arm and sampleA.right_arm.sprite) .. " -> " .. tostring(b.right_arm and b.right_arm.sprite))
		end
		R[s.body][s.key] = b
		if s.key == "js" then
			jsAnswer = nil
			sam_fire_hook("helmtwin:ask_js", { uid = uid, part = "helmet" })
			local l = b.helmet
			-- The companion sends 1/0 and every real number times 10000, rounded: up to 3.17.0
			-- sam_fire_hook dropped the decimals.
			local function q(v) return math.floor(v * 10000 + 0.5) end
			check("JS: sam_get_limb answered", jsAnswer ~= nil and jsAnswer.ok == 1, tostring(jsAnswer and jsAnswer.ok))
			if jsAnswer and l then
				check("JS: the same model, turn and focal as Lua", jsAnswer.sprite == l.sprite and jsAnswer.roll == q(l.roll)
					and jsAnswer.focalx == q(l.focalx) and jsAnswer.focaly == q(l.focaly) and jsAnswer.focalz == q(l.focalz)
					and jsAnswer.model == l.model and jsAnswer.visible == (l.visible and 1 or 0),
					string.format("js sprite %s roll %s focal %s,%s,%s model %s / lua %s", tostring(jsAnswer.sprite), tostring(jsAnswer.roll),
						tostring(jsAnswer.focalx), tostring(jsAnswer.focaly), tostring(jsAnswer.focalz), tostring(jsAnswer.model), fmt(l)))
			end
			jsAnswer = nil
			sam_fire_hook("helmtwin:ask_js", { uid = uid, part = "elbow", turn = 1.57 })
			check("JS: an unknown part is undefined", jsAnswer ~= nil and jsAnswer.ok == 0, tostring(jsAnswer and jsAnswer.ok))
			check("a custom event keeps its decimals, there and back", jsAnswer and jsAnswer.turn == 1.57 and jsAnswer.below == -1.9, jsAnswer and tostring(jsAnswer.turn) .. " " .. tostring(jsAnswer.below))
			check("and its whole numbers stay whole", jsAnswer and math.type(jsAnswer.whole) == "integer" and jsAnswer.whole == 3 and jsAnswer.yes == 1, jsAnswer and tostring(jsAnswer.whole) .. " " .. tostring(jsAnswer.yes))
		end
		nextStep()
	end
end
