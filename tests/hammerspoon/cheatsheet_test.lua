-- The hold-Hyper overlay: the real init.lua and webpanel.lua under the fake
-- hs in mock.lua. Run from the repo root:
-- lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local HYPER = { cmd = true, alt = true, ctrl = true, shift = true }

local function setup(loaded)
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    hs.window("Ghostty", "com.mitchellh.ghostty", { x = 0, y = 25, w = 756, h = 957 })
    hs.load(CONFIG)
    hs.pageAnswer = { w = 1244, h = 640 }
    if loaded then hs.pageLoaded("cheatsheet-panel.html") end
end
local function visible() return cheatsheetPanel.view:isVisible() end

test("Cheatsheet: holding Hyper shows the page at the size it asks for, centred; releasing hides it", function()
    setup(true)
    hs.flags(HYPER)
    assert(not visible(), "shown without a hold")
    hs.flush()
    assert(visible(), "holding Hyper didn't show the page")
    local f = cheatsheetPanel.view:frame()
    assert(f.w == 1244 + 48 and math.abs(f.x + f.w / 2 - 756) < 1, "x=" .. f.x .. " w=" .. f.w)
    hs.flags({})
    assert(not visible(), "releasing Hyper left it up")
    hs.flags(HYPER)
    hs.flush()
    assert(visible(), "a second hold didn't show it")
    hs.flags({})
end)

test("Cheatsheet: a chord, or letting go early, never shows it", function()
    setup(true)
    hs.flags(HYPER)
    hs.typeKey("q", HYPER)
    assert(not visible(), "a chord showed it")
    hs.flags({})
    hs.flags(HYPER)
    hs.flags({ shift = true })
    hs.flush()
    assert(not visible(), "an early release showed it")
end)

test("Cheatsheet: a page not loaded or not answering isn't shown, and is loaded again", function()
    setup(false)
    local first = cheatsheetPanel.view
    hs.flags(HYPER)
    hs.flush()
    assert(not visible() and cheatsheetPanel.view ~= first, "a page that hasn't loaded wasn't reloaded")
    hs.flags({})
    hs.pageLoaded("cheatsheet-panel.html")
    hs.pageDead = true
    hs.flags(HYPER)
    hs.flush()
    assert(not visible(), "a dead page was shown")
    hs.flags({})
    assert(not cheatsheetPanel.ready, "a page that didn't answer still counts as ready")
end)
