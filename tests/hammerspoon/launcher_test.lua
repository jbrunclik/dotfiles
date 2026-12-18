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


-- Shift+key on an app already beside you: maximize only when it's in view.
-- Ghostty left, Slack right, but Notion raised over Slack: Slack is in
-- position, not in sight, so Shift+S brings it up on the right instead.
test("Launcher Shift+S brings up a covered Slack beside you, and only a visible one maximizes", function()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    local half = 756
    local slack = hs.window("Slack", "com.tinyspeck.slackmacgap", { x = half, y = 25, w = half, h = 957 })
    local notion = hs.window("Notion", "notion.id", { x = half, y = 25, w = half, h = 957 })
    local ghostty = hs.window("Ghostty", "com.mitchellh.ghostty", { x = 0, y = 25, w = half, h = 957 })
    hs.load(CONFIG)
    notion:focus()
    ghostty:focus()
    hs.pressNow("space")
    hs.typeKey("s", { shift = true })
    local f = slack:frame()
    assert(hs.focused() == slack, "Slack isn't in front")
    assert(math.abs(f.x - half) < 20 and math.abs(f.w - half) < 20,
        string.format("Slack at x=%d w=%d, not beside Ghostty on the right", f.x, f.w))
    -- Now it's in view beside Ghostty: from Ghostty, Shift+S again maximizes
    ghostty:focus()
    hs.pressNow("space")
    hs.typeKey("s", { shift = true })
    f = slack:frame()
    assert(f.w > 1400, string.format("visible pair: Slack w=%d, not maximized", f.w))
end)
