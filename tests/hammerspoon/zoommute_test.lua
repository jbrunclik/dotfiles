-- Zoom mute feedback: the real init.lua under the fake hs in mock.lua, with
-- a fake Zoom whose menu (Meeting > Mute audio / Unmute audio) shows each
-- toggle 1.2 s late, as the real one does. Run from the repo root:
-- lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local LAG = 1.2

-- Zoom in a meeting, muted or not; `zoom.muted` is the real state, `shown`
-- what its menu says
local zoom
local function setup(muted)
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    local app = hs.window("Zoom Meeting", "us.zoom.xos", { x = 0, y = 25, w = 1512, h = 957 }):application()
    zoom = { muted = muted, shown = muted }
    function app:findMenuItem(path)
        if path[2] == "Unmute audio" then return zoom.shown or nil end
        if path[2] == "Mute audio" then return (not zoom.shown) or nil end
    end
    function app:selectMenuItem(path)
        if not self:findMenuItem(path) and path[2] == "Unmute audio" then return nil end
        zoom.muted = not zoom.muted
        local now = zoom.muted
        _G.hs.timer.doAfter(LAG, function() zoom.shown = now end)
        return true
    end
    hs.load(CONFIG)
    for i = #hs.alerts, 1, -1 do hs.alerts[i], hs.alertTimes[i] = nil, nil end  -- "Hammerspoon loaded"
end

-- `seconds` of fake time pass (the clock moves only when a timer fires)
local function wait(seconds)
    _G.hs.timer.doAfter(seconds, function() end)
    hs.advance(seconds)
end

-- Press Hyper+M at each of `times` (seconds from the first), then let
-- everything settle. Returns when the first press came.
local function pressAt(times)
    local t0 = hs.clock()
    for _, t in ipairs(times) do
        wait(t0 + t - hs.clock())
        hs.pressNow("m")
    end
    wait(10)
    return t0
end

test("Zoom mute: one press reports the new state once Zoom shows it", function()
    setup(false)
    pressAt({ 0 })
    assert(#hs.alerts == 1 and hs.alerts[1]:find("Muted"), "alerts: " .. table.concat(hs.alerts, ", "))
    assert(zoom.muted, "not muted")
end)

test("Zoom mute: a double press waits for Zoom to catch up before reporting", function()
    setup(false)
    local t0 = pressAt({ 0, 0.3 })
    assert(#hs.alerts == 1 and hs.alerts[1]:find("Unmuted"), "alerts: " .. table.concat(hs.alerts, ", "))
    assert(hs.alertTimes[1] - t0 >= 0.3 + LAG, string.format(
        "reported %.1f s in, before Zoom showed the second press", hs.alertTimes[1] - t0))
end)

test("Zoom mute: a burst started unmuted keeps that start when Zoom shows a press mid-burst", function()
    setup(false)
    local t0 = pressAt({ 0, 0.3, 1.3 })  -- the third comes after Zoom shows the first
    assert(zoom.muted, "three presses from unmuted should end muted")
    assert(#hs.alerts == 1 and hs.alerts[1]:find("Muted"), "alerts: " .. table.concat(hs.alerts, ", "))
    assert(hs.alertTimes[1] - t0 < 1.3 + LAG + 1, string.format(
        "reported only %.1f s in: waited for the wrong state until the timeout", hs.alertTimes[1] - t0))
end)
