-- PartyFixTest: fixes made while taking in the party and ally-items work (3.14.0).
--
--   bash tools/run_mod_test.sh PartyFixTest --probe allygive --timeout 240 --keep-log /tmp/pf.log
--   bash tests/PartyFixTest/check_log.sh /tmp/pf.log
--
-- 1. A Lua uid above 32 bits is no uid. sam_party_is_member, sam_party_get_info and sam_party_set_options
--    used to cut it to its low 32 bits and answer for (and change) the member with that uid.
-- 2. carry_on: when the last player falls while a carry_on member stands, the run has not ended, so
--    game.on_game_end must not fire (it fired at once, won 0, and never again). It fires once, won 0,
--    naming that player, when the member falls too and the run really ends.
-- The probe line (sam_test.cpp, --probe allygive) is read by check_log.sh, not here.
--
-- The run ends the way a real one does, so the game deletes this run's own save (a test run always
-- plays in save slot 0).

local pass, fail = 0, 0
local failures = {}
local function check(name, ok, saw)
	if ok then pass = pass + 1 else fail = fail + 1; failures[#failures + 1] = name end
	sam_log((ok and "PASS  " or "FAIL  ") .. name .. "   (" .. tostring(saw) .. ")")
end

local ends = {}   -- every game.on_game_end, in order

local function finish()
	sam_log(string.format("PARTYFIX RESULT: %d passed, %d FAILED", pass, fail))
	for _, n in ipairs(failures) do sam_log("  failed: " .. n) end
	sam_test_done(pass, fail)
end

-- The member by name: crossing a floor gives it a new uid.
local function rowan()
	for _, m in ipairs(sam_party_list() or {}) do
		if m.mod == "partyfixtest" and m.name == "Rowan" then return m end
	end
	return nil
end

local function afterMemberFalls()
	check("game.on_game_end fired once the carry_on member fell", #ends == 1, #ends)
	local e = ends[1]
	check("won 0, naming player 0, the last player down", e ~= nil and e.won == 0 and e.player == 0,
		e and ("won " .. tostring(e.won) .. ", player " .. tostring(e.player)) or "none")
	finish()
end

local function afterPlayerFalls()
	check("no game.on_game_end while the member carries the run on", #ends == 0, #ends)
	local m = rowan()
	check("the carry_on member still stands", m ~= nil and m.hp > 0, m and m.hp)
	if not m then finish() return end
	check("killing it is accepted", sam_deal_damage(m.uid, 99999) == true)
	sam_set_timer("partyfix_end", 150, afterMemberFalls)
end

local function run()
	local me = sam_get_player_uid(0)
	check("a player body exists", me ~= nil, me)
	local uid = sam_party_spawn(0, { name = "Rowan", class = "warrior", carry_on = true, wait_at_exit = false, respawn = false })
	check("a carry_on member spawns", uid ~= nil, uid)
	if not me or not uid then finish() return end

	local big = uid + 4294967296   -- the same low 32 bits
	check("is_member refuses a uid above 32 bits", sam_party_is_member(big) == false, sam_party_is_member(big))
	check("get_info refuses it", sam_party_get_info(big) == nil, sam_party_get_info(big))
	check("set_options refuses it", sam_party_set_options(big, { tag = "changed" }) == false)
	local info = sam_party_get_info(uid)
	check("and the member it would have reached is unchanged", info ~= nil and info.tag ~= "changed", info and info.tag)
	check("its own uid still answers", sam_party_is_member(uid) == true)

	check("the player can be struck down", sam_deal_damage(me, 99999) == true)
	sam_set_timer("partyfix_after", 100, afterPlayerFalls)
end

function on_event(e)
	if e.name == "game.on_game_start" and e.player == 0 then sam_set_timer("partyfix_run", 75, run) end
	if e.name == "game.on_game_end" then ends[#ends + 1] = { won = e.won, player = e.player } end
end
