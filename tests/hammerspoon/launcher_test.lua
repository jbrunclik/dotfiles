-- The Hyper+Space launcher: the real init.lua under the fake hs in mock.lua,
-- with the panel's keys typed into its event tap. Run from the repo root:
-- lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local LEFT, RIGHT = { x = 0, y = 25, w = 756, h = 957 }, { x = 756, y = 25, w = 756, h = 957 }

-- Ghostty in front, with Slack, Dia and Messages open behind it
local apps
local function setup()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    apps = {
        slack = hs.window("Slack", "com.tinyspeck.slackmacgap", RIGHT):application(),
        dia = hs.window("Dia", "company.thebrowser.dia", RIGHT):application(),
        messages = hs.window("Messages", "com.apple.MobileSMS", RIGHT):application(),
    }
    local ghostty = hs.window("Ghostty", "com.mitchellh.ghostty", LEFT)
    apps.ghostty = ghostty:application()
    hs.load(CONFIG)
    ghostty:focus()
end

local function hiddenOnes()
    local out = {}
    for name, app in pairs(apps) do if app:isHidden() then table.insert(out, name) end end
    table.sort(out)
    return table.concat(out, " ")
end

test("Launcher P hides the messengers and Dia before you share, nothing else", function()
    setup()
    hs.pressNow("space")  -- press() would run the panel's 3 s close timer too
    hs.typeKey("p")
    assert(hiddenOnes() == "dia messages slack", "hidden: " .. hiddenOnes())
end)

test("Launcher Shift+P does the same: there's no window to put it beside", function()
    setup()
    hs.pressNow("space")  -- press() would run the panel's 3 s close timer too
    hs.typeKey("p", { shift = true })
    assert(hiddenOnes() == "dia messages slack", "hidden: " .. hiddenOnes())
end)

