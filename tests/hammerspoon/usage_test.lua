-- The usage log hyper-stats reads: the real init.lua under the fake hs in
-- mock.lua, keys pressed and the lines appended checked.
-- Run from the repo root: lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local LOG = ".local/state/hammerspoon/usage.tsv"

local function setup()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    hs.load(CONFIG)
end

-- The log's lines, each split into { time, key, desc, id }
local function lines()
    local out = {}
    for line in (hs.files[LOG] or ""):gmatch("[^\n]+") do
        local time, key, desc, id = line:match("^([^\t]+)\t([^\t]+)\t([^\t]*)\t([^\t]+)$")
        assert(time, "malformed line: " .. line)
        assert(time:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d$"), "bad time: " .. time)
        table.insert(out, { time = time, key = key, desc = desc, id = id })
    end
    return out
end

test("Usage: a Hyper key logs its key and cheatsheet description", function()
    setup()
    assert(#lines() == 0, "logged something at load")
    hs.press("`")
    local l = lines()
    assert(#l == 1, "expected 1 line, got " .. #l)
    assert(l[1].key == "Hyper+`", "key " .. l[1].key)
    assert(l[1].desc == "Cycle windows stacked on this half", "desc " .. l[1].desc)
    assert(l[1].id == "cycle-stack", "id " .. l[1].id)
end)

test("Usage: the uncheatsheeted alias and plain keys log too", function()
    setup()
    hs.press(";")
    hs.pressWith({}, "f19")
    local l = lines()
    assert(#l == 2, "expected 2 lines, got " .. #l)
    -- The alias counts as the same action as Hyper+`
    assert(l[1].key == "Hyper+;" and l[1].id == "cycle-stack", "alias: " .. l[1].key .. " " .. l[1].id)
    assert(l[2].key == "f19" and l[2].desc:match("^Show / hide Messages") and l[2].id == "messages-prog",
        "plain: " .. l[2].key)
end)

-- Launcher picks: the second key is logged too, by app rather than key, and
-- Shift+key (beside) as an action of its own
test("Usage: a launcher pick logs the app, and Shift+key its beside action", function()
    setup()
    hs.window("Slack", "com.tinyspeck.slackmacgap", { x = 0, y = 25, w = 1512, h = 957 })
    hs.pressNow("space")
    hs.typeKey("s")
    hs.pressNow("space")
    hs.typeKey("s", { shift = true })
    hs.pressNow("space")
    hs.typeKey("p", { shift = true })  -- a command: Shift is the same action
    hs.pressNow("space")
    hs.typeKey("x")  -- no such pick: closes the panel, logs nothing
    local l = lines()
    assert(#l == 7, "expected 4 Hyper+Space and 3 picks, got " .. #l)
    assert(l[2].key == "Hyper+Space S" and l[2].id == "launcher-slack" and l[2].desc == "Launcher: Slack",
        "pick: " .. l[2].key .. " " .. l[2].id)
    assert(l[4].key == "Hyper+Space Shift+S" and l[4].id == "launcher-slack-beside", "beside: " .. l[4].id)
    assert(l[6].id == "launcher-prepare-share", "command: " .. l[6].id)
    assert(l[7].id == "launcher", "a miss logged: " .. l[7].id)
end)

test("Usage: every action ID is unique, lowercase and hyphenated", function()
    setup()
    hyperCheatsheetExport("cheatsheet.json")
    local seen = {}
    for _, section in ipairs(hs.written["cheatsheet.json"].sections) do
        if section.name ~= "Karabiner" then
            for _, e in ipairs(section.entries) do
                assert(e.id and e.id:match("^[a-z0-9][a-z0-9.-]*$"), "bad ID for " .. e.desc .. ": " .. tostring(e.id))
                assert(not seen[e.id], "ID " .. e.id .. " used twice")
                seen[e.id] = true
            end
        end
    end
end)
