function on_event(e)
	if e.name == "scriptrules:loop" then
		sam_fire_hook("scriptrules:looping", {})
		coroutine.wrap(function() while true do end end)()   -- a loop in a coroutine counts too
	end
end
