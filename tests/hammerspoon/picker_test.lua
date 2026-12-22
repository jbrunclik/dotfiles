-- The picker (Hyper+G's windows, simultaneous Zoom meetings): the real
-- init.lua, picker.lua and webpanel.lua under the fake hs in mock.lua. Run
-- from the repo root: lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local PAGE = "picker-panel.html"
local FRAME = { x = 0, y = 25, w = 1512, h = 957 }

-- Back to front: a minimized Notion, Slack, Dia, Ghostty in front
local win
local function setup()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    win = {
        notion = hs.window("Notion", "notion.id", FRAME),
        slack = hs.window("Slack", "com.tinyspeck.slackmacgap", FRAME),
        dia = hs.window("Dia", "company.thebrowser.dia", FRAME),
        ghostty = hs.window("Ghostty", "com.mitchellh.ghostty", FRAME),
    }
    win.notion.t, win.slack.t, win.dia.t, win.ghostty.t = "Plan", "general", "Čeština pro všechny", "~/src: vim"
    win.notion.minimized = true
    hs.load(CONFIG)
    win.ghostty:focus()
    hs.pageAnswer = { w = 720, h = 400 }
end
local function open()
    hs.pressNow("g")
    if not picker.state().shown then hs.pageLoaded(PAGE) end  -- the first time
end
local function type(text) for c in text:gmatch(".") do hs.typeKey(c == " " and "space" or c) end end
local function rows() return table.concat(picker.state().rows, " | ") end

test("Picker: Hyper+G lists the windows front to back, minimized last, and again closes it", function()
    setup()
    open()
    local s = picker.state()
    assert(rows() == "~/src: vim | Čeština pro všechny | general | Plan", rows())
    assert(s.shown and s.view:isVisible(), "not on screen")
    hs.pressNow("g")
    assert(not picker.state(), "Hyper+G again left it open")
end)

test("Picker: typing filters by app and title, words in any order, accents ignored", function()
    setup()
    open()
    type("cestina")
    assert(rows() == "Čeština pro všechny", rows())
    for _ = 1, 7 do hs.typeKey("delete") end
    assert(#picker.state().rows == 4, "deleting the query didn't bring all back: " .. picker.state().query)
    type("vim ghost")
    assert(rows() == "~/src: vim", rows())
    hs.typeKey("delete", { alt = true })
    assert(picker.state().query == "vim", "Option+delete left " .. picker.state().query)
    hs.typeKey("delete", { cmd = true })
    type("xyz")
    assert(rows() == "", rows())
    hs.typeKey("enter")
    assert(picker.state(), "Return on nothing closed it")
end)

test("Picker: arrows and Return, or Cmd+number, focus the window; a minimized one comes back", function()
    setup()
    open()
    hs.typeKey("down")
    hs.typeKey("down")
    hs.typeKey("enter")
    assert(not picker.state() and hs.focused() == win.slack, "down, down, Return didn't pick Slack")
    open()
    hs.typeKey("up")  -- wraps to the last
    hs.typeKey("enter")
    assert(hs.focused() == win.notion and not win.notion.minimized, "up, Return didn't restore Notion")
    open()
    local third = picker.state().rows[3]
    hs.typeKey("3", { cmd = true })
    assert(hs.focused().t == third, "Cmd+3 didn't pick " .. third)
end)

test("Picker: a click on a row picks it; Esc, a click outside or another Hyper key closes it", function()
    setup()
    open()
    local f = picker.state().view:frame()
    hs.clickAt(f.x + 100, f.y + 100)
    assert(picker.state(), "a click inside closed it")
    local before = picker.state().view
    hs.pageMessage(PAGE, { action = "pick", index = 2.0 })
    assert(not picker.state() and hs.focused() == win.dia, "a click on row 2 didn't pick Dia")
    hs.pressNow("g")
    assert(picker.state().shown and picker.state().view == before, "the page wasn't kept for the next time")
    hs.pressNow("g")
    for name, dismiss in pairs({
        Esc = function() hs.typeKey("escape") end,
        ["a click outside"] = function() hs.clickAt(5, 500) end,
        ["Hyper+4"] = function() hs.press("4") end,
        ["Prog (F19)"] = function() hs.pressWith({}, "f19") end,
        ["Cmd+W"] = function() hs.typeKey("w", { cmd = true }) end,
    }) do
        open()
        assert(picker.state(), "didn't open")
        dismiss()
        assert(not picker.state(), name .. " left it open")
    end
end)

test("Picker: nothing shows before the page is up, and without one it lets go of the keys", function()
    setup()
    hs.pressNow("g")
    hs.advance(0.1)
    local typed = picker.state()
    assert(typed and not typed.shown, "shown before the page loaded")
    hs.advance(2)
    assert(not picker.state(), "a page that never came up left the keys swallowed")
    hs.pressNow("g")
    hs.pageLoaded(PAGE)
    assert(picker.state().shown, "the page wasn't loaded again the next time")
end)

test("Picker: two meetings at once: the one picked is the one joined", function()
    setup()
    local joined
    local function meeting(name) return { text = name, sub = "Now", button = name } end
    picker.open("Meetings", { meeting("Standup"), meeting("Review") }, function(c) joined = c.button end)
    hs.pageLoaded(PAGE)
    assert(joined == nil, "joined without a pick")
    type("rev")
    hs.typeKey("enter")
    assert(joined == "Review", "joined " .. tostring(joined))
end)
