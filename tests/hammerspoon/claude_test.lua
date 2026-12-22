-- Hyper+9, the Claude sessions in Ghostty: the real claude.lua and picker.lua
-- under the fake hs in mock.lua, with project-picker's output made up. Run
-- from the repo root: lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local PAGE = "picker-panel.html"
local OUT = "T1\tidle\tnotes\tPlan the week\t/r/notes\nT2\tbusy\tsite\tFix the footer\t/r/site\nT3\twaiting\tapi\t-\t/r/api\n"

local function setup()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    hs.window("Ghostty", "com.mitchellh.ghostty", { x = 0, y = 25, w = 1512, h = 957 })
    hs.load(CONFIG)
    hs.pageAnswer = { w = 720, h = 400 }
end
-- The project-picker runs so far, as "--sessions" or "--go T1"
local function runs()
    local out = {}
    for _, t in ipairs(hs.tasks) do
        if t.path:find("project%-picker$") then table.insert(out, t) end
    end
    return out
end
local function last() local r = runs() return r[#r] end
local function alert() return hs.alerts[#hs.alerts] end

test("Claude sessions: Hyper+9 lists them once they're known; Return goes to the tab", function()
    setup()
    hs.pressNow("9")
    hs.pageLoaded(PAGE)
    assert(picker.state() and not picker.state().shown, "an empty list was shown")
    assert(last().started and last().args[1] == "--sessions", "didn't ask project-picker")
    last().callback(0, OUT, "")
    assert(picker.state().shown, "not shown once they came")
    assert(table.concat(picker.state().rows, " ") == "notes site api", table.concat(picker.state().rows, " "))
    hs.typeKey("down")
    hs.typeKey("enter")
    assert(last().args[1] == "--go" and last().args[2] == "T2", "didn't go to the second session's tab")
    assert(not picker.state(), "left open")
end)

test("Claude sessions: keys pressed before the list is there count", function()
    setup()
    hs.pressNow("9")
    for c in ("foot"):gmatch(".") do hs.typeKey(c, nil, 0.05) end
    hs.typeKey("enter", nil, 0.05)
    assert(#runs() == 1, "went somewhere without a list")
    last().callback(0, OUT, "")
    assert(last().args[2] == "T2", "typing and Return ahead didn't pick the match")
end)

test("Claude sessions: none, a failure, or no answer says so and gives the keys back", function()
    for _, case in ipairs({ { 0, "No Claude sessions in Ghostty" }, { 1, "Couldn't list the Claude sessions" } }) do
        setup()
        hs.pressNow("9")
        last().callback(case[1], "", "")
        assert(not picker.state(), "keys still swallowed")
        assert(alert() == case[2], "said " .. tostring(alert()))
    end
    setup()
    hs.pressNow("9")
    hs.advance(4)
    assert(not picker.state(), "keys still swallowed after 3 s without an answer")
    assert(alert() == "Claude sessions: no answer yet", "said " .. tostring(alert()))
    last().callback(0, OUT, "")
    assert(not picker.state(), "opened by itself when the answer came late")
end)

test("Claude sessions: Hyper+9 again closes the list, and replaces Hyper+G's", function()
    setup()
    hs.pressNow("g")
    hs.pressNow("9")
    hs.pageLoaded(PAGE)
    last().callback(0, OUT, "")
    assert(picker.state().rows[1] == "notes", "the windows stayed")
    hs.pressNow("9")
    assert(not picker.state(), "the second press left it open")
end)
