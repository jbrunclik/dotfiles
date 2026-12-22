-- The notices (notice.lua) under the fake hs in mock.lua, and the icons
-- init.lua asks for. Run from the repo root:
-- lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"

test("Notices: a new one replaces the last, but never a warning", function()
    hs.reset()
    local notice = dofile(CONFIG:match("^(.*)/") .. "/notice.lua")
    notice("mic", "Unmuted")
    notice("mic_off", "Muted")
    assert(#hs.alertsClosed == 1 and hs.alertsClosed[1] == 1, "Muted didn't replace Unmuted")
    notice("warning", "Not in a meeting")
    notice("mic", "Unmuted")
    assert(#hs.alertsClosed == 2, "the warning was cut short")
end)

-- An icon's name is only looked up when its alert shows, often in an error
-- path no test reaches
test("Notices: every icon the config names exists", function()
    hs.reset()
    local dir = CONFIG:match("^(.*)/")
    local notice = dofile(dir .. "/notice.lua")
    local source, count = "", 0
    for path in io.popen('ls "' .. dir .. '"/*.lua'):lines() do
        local f = assert(io.open(path))
        source = source .. f:read("a")
        f:close()
    end
    for args in source:gmatch("%f[%w]notice(%b())") do
        for name in args:match("^%(([^,]*)"):gmatch('"([%w_]+)"') do notice(name, "x") count = count + 1 end
    end
    for name in source:gmatch(', icon = "([%w_]+)"') do notice(name, "x") count = count + 1 end
    assert(count > 15, "found only " .. count .. " icon names")
end)
