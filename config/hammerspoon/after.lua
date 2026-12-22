-- after(sec, fn): run fn once, sec seconds from now. For timers nobody stops.
-- A bare hs.timer.doAfter whose result isn't kept is deleted, unfired, if
-- Lua's garbage collection comes first; this keeps it until it has run.

local pending = {}

return function(sec, fn)
    local key = {}
    pending[key] = hs.timer.doAfter(sec, function()
        pending[key] = nil
        fn()
    end)
end
