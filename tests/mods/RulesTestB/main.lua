-- RulesTestB: the second mod.
--
-- Rules Test cannot prove that two mods stack by itself. Everything one mod does runs under that
-- mod's own name, so a test that played both parts would only ever be talking to itself, and a
-- rules table that ignored ownership entirely would pass it.
--
-- So this mod does nothing on its own. Rules Test fires the "rulestest:cmd" hook, which is
-- delivered to this script under THIS mod's namespace, and this answers through per-player data
-- before the hook call returns. That makes every cross-mod check synchronous: Rules Test issues a
-- command and reads the consequence on the next line.

function on_event(e)
	if e.name ~= "rulestest:cmd" then return end
	local p = e.player or 0
	local ack = "?"

	if e.op == "ping" then
		ack = "pong"
	elseif e.op == "add" then
		ack = tostring(sam_add_stat_modifier(p, e.stat, e.id, e.add or 0))
	elseif e.op == "remove" then
		ack = tostring(sam_remove_stat_modifier(p, e.id))
	elseif e.op == "clear" then
		ack = tostring(sam_clear_stat_modifiers(p))
	elseif e.op == "get" then
		local m = sam_get_stat_modifier(p, e.stat, e.id)
		ack = (m == nil) and "nil" or string.format("%g", m.add)
	elseif e.op == "immune" then
		ack = tostring(sam_set_immunity(p, e.effect, e.on == 1))
	elseif e.op == "clear_imm" then
		ack = tostring(sam_clear_immunities())
	elseif e.op == "species" then
		ack = tostring(sam_set_species_immunity(e.species, e.effect, e.on == 1))
	elseif e.op == "xp_set" then
		ack = tostring(sam_set_xp_curve(e.level, e.threshold))
	elseif e.op == "xp_clear" then
		ack = tostring(sam_clear_xp_curve())
	end

	sam_set_player_data(p, "rulestestb_ack", ack)
end
