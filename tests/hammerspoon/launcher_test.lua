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

-- The panel is a web page loaded at startup; hs.pageLoaded("launcher-panel.html") is the
-- page saying it has loaded
local function appData(name)
    for _, a in ipairs(launcher.data().apps) do if a.name == name then return a end end
end

test("Launcher: the page shows what's running and what's in front", function()
    setup()
    local ghostty, slack, music = appData("Ghostty"), appData("Slack"), appData("Music")
    assert(ghostty.running and ghostty.front and ghostty.hyper == "1", "Ghostty isn't shown as in front, on Hyper+1")
    assert(slack.running and not slack.front, "Slack isn't shown as running behind")
    assert(not music.running and not music.front and not music.hyper, "Music, not running, is shown as something else")
    local commands = launcher.data().commands
    assert(#commands == 1 and commands[1].key == "P" and commands[1].name == "Prepare to share",
        "the footer's command: " .. tostring(commands[1] and commands[1].name))
end)

test("Launcher: the page opens centred once loaded, and a key or Hyper+Space closes it", function()
    setup()
    hs.pageLoaded("launcher-panel.html")
    hs.pressNow("space")
    assert(launcher.view:isVisible(), "Hyper+Space didn't show the page")
    local f = launcher.view:frame()
    assert(math.abs(f.x + f.w / 2 - 1512 / 2) < 1, "not centred: x=" .. f.x .. " w=" .. f.w)
    hs.typeKey("s")
    assert(not launcher.view:isVisible(), "a key left the page up")
    assert(hs.focused():application() == apps.slack, "S didn't bring Slack forward")
    hs.pressNow("space")
    assert(launcher.view:isVisible(), "the page didn't open a second time")
    hs.pressNow("space")
    assert(not launcher.view:isVisible(), "Hyper+Space again left the page up")
end)

test("Launcher: a page that isn't loaded, or stopped answering, falls back to text; keys still work", function()
    setup()
    hs.pressNow("space")
    assert(not launcher.view:isVisible(), "showed a page that hasn't loaded")
    hs.typeKey("s")
    assert(hs.focused():application() == apps.slack, "S didn't work from the text panel")
    hs.pageLoaded("launcher-panel.html")
    hs.pageDead = true
    hs.pressNow("space")  -- finds out: no answer
    hs.typeKey("escape")
    local dead = launcher.view
    hs.pressNow("space")
    hs.pageDead = false
    assert(launcher.view ~= dead and not launcher.view:isVisible(), "a dead page was shown again, not reloaded")
    hs.typeKey("escape")
    hs.pageLoaded("launcher-panel.html")
    hs.pressNow("space")
    assert(launcher.view:isVisible(), "the reloaded page isn't used")
    hs.typeKey("escape")
end)

test("Hyper+8 floats WhatsApp and hides it again; the launcher shows the key", function()
    setup()
    local w = hs.window("WhatsApp", "net.whatsapp.WhatsApp", LEFT)
    apps.ghostty:mainWindow():focus()
    hs.press("8")
    assert(hs.focused() == w and w:frame().x > LEFT.x, "WhatsApp isn't in front on the right")
    assert(appData("WhatsApp").hyper == "8", "no Hyper+8 hint in the launcher")
    hs.press("8")
    assert(w:application():isHidden(), "a second press didn't hide it")
end)

-- Unread mail: what osascript would print for a browser's Gmail tabs, and the
-- JavaScript the page gets for it
local function unreadAfter(out, close)
    setup()
    hs.pageLoaded("launcher-panel.html")
    hs.pressNow("space")
    local task
    for _, t in ipairs(hs.tasks) do
        if t.path == "/usr/bin/osascript" then
            assert(not task, "asked a browser that isn't running")
            task = t
        end
    end
    assert(task and task.started and task.args[2]:find("company.thebrowser.dia", 1, true), "didn't ask Dia")
    if close then hs.typeKey("escape") end
    task.callback(0, out, "")
    return hs.js[#hs.js]:match("^setUnread%((.*)%)$")
end
local INBOX = "https://mail.google.com/mail/u/%d/#inbox\t%s - me@example.com - Example Mail\n"

test("Launcher: unread mail shows on the browser's tile, in any language, each inbox once", function()
    for _, case in ipairs({
        { INBOX:format(0, "Inbox (3)"), '"Dia", 3' },
        { INBOX:format(0, "Doručená pošta (2)"):rep(2), '"Dia", 2' },
        { INBOX:format(0, "Inbox (3)") .. INBOX:format(1, "Inbox (4)"), '"Dia", 7' },
        { INBOX:format(0, "Inbox (1,204)"), '"Dia", 1204' },
        { INBOX:format(0, "Doručená pošta (1\u{A0}204)"), '"Dia", 1204' },
        { INBOX:format(0, "Inbox"), '"Dia", 0' },
    }) do
        local got = unreadAfter(case[1])
        assert(got == case[2], case[1] .. " gave " .. tostring(got))
    end
end)

test("Launcher: no unread number when no tab can say, or the panel has closed", function()
    local open = "https://mail.google.com/mail/u/0/#inbox/FMfcgz\tOffer (5) - me@example.com - Example Mail\n"
    assert(not unreadAfter(open), "took a number from an open message's subject")
    assert(not unreadAfter("https://mail.google.com/mail/u/0/#inbox\tGmail\n"), "a tab still loading counted as 0")
    assert(not unreadAfter(""), "a number with no Gmail tab")
    assert(not unreadAfter(INBOX:format(0, "Inbox (3)"), true), "wrote to a closed panel")
end)

test("Launcher: a browser that hasn't answered isn't asked again meanwhile", function()
    setup()
    hs.pageLoaded("launcher-panel.html")
    for _ = 1, 3 do hs.pressNow("space") hs.typeKey("escape") end
    local asked = 0
    for _, t in ipairs(hs.tasks) do if t.path == "/usr/bin/osascript" then asked = asked + 1 end end
    assert(asked == 1, "asked " .. asked .. " times")
end)
