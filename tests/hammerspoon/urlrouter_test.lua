-- The link router: the real init.lua and urlrouter.lua under the fake hs in
-- mock.lua, with a made-up work list and links arriving as macOS hands them
-- to the default browser. Run from the repo root:
-- lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local DIA, ZOOM = "company.thebrowser.dia", "us.zoom.xos"
local WORK = [[
# comment, then one rule per line
Example.com
acme              # a word: any host with it
chat.test/signin/
docs.test/team
]]

-- A fresh world with the work list (`false`: no such file), Chrome running
-- unless `noChrome`
local function setup(list, noChrome)
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    if not noChrome then hs.window("Google Chrome", "com.google.Chrome", { x = 0, y = 25, w = 1512, h = 957 }) end
    if list ~= false then hs.files[".config/url-router/work.local"] = list or WORK end
    hs.load(CONFIG)
    hs.tasks = {}
end

-- Where a link clicked in another app ends up: "dia", "chrome", or what Zoom
-- was given
local function click(url)
    hs.opened, hs.tasks = {}, {}
    local scheme, host = url:match("^(%a+)://([^/?#]*)")
    _G.hs.urlevent.httpCallback(scheme, host, {}, url, 1)
    assert(#hs.opened + #hs.tasks == 1, url .. " opened " .. #hs.opened + #hs.tasks .. " times")
    if hs.tasks[1] then
        local t = hs.tasks[1]
        assert(t.started and t.args[#t.args] == url, "Chrome wasn't given " .. url)
        return "chrome"
    end
    local app, link = hs.opened[1]:match("^(%S+) (.*)$")
    if app == ZOOM then return link end
    assert(app == DIA and link == url, "opened " .. hs.opened[1])
    return "dia"
end
local function goes(url, want)
    local got = click(url)
    assert(got == want, url .. " went to " .. got .. ", not " .. want)
end

test("Links: a domain on the work list and its subdomains go to Chrome, look-alikes to Dia", function()
    setup()
    goes("https://example.com/a?b=c", "chrome")
    goes("https://App.EXAMPLE.com/", "chrome")
    goes("https://evilexample.com/", "dia")
    goes("https://example.com.evil.test/", "dia")
    goes("https://other.test/?next=example.com", "dia")
end)

test("Links: a word on the work list matches any host with it, not a path", function()
    setup()
    goes("https://acme.slack.test/x", "chrome")
    goes("https://my-acme-site.test/", "chrome")
    goes("https://other.test/acme", "dia")
end)

test("Links: a rule with a path takes only what's under it", function()
    setup()
    goes("https://chat.test/signin/connect?x=1", "chrome")
    goes("https://chat.test/signin/", "chrome")
    goes("https://chat.test/messages", "dia")
    goes("https://docs.test/team", "chrome")
    goes("https://docs.test/Team/plan", "chrome")
    goes("https://docs.test/", "dia")
end)

test("Links: without a work list, or with only comments in it, all go to Dia", function()
    setup(false)
    goes("https://example.com/", "dia")
    setup("# nothing yet\n\n   \n")
    goes("https://example.com/", "dia")
end)

test("Links: an edit to the work list counts from the next link", function()
    setup("example.com\n")
    goes("https://new.test/", "dia")
    hs.files[".config/url-router/work.local"] = "example.com\nnew.test\n"
    goes("https://new.test/", "chrome")
end)

test("Links: Option swaps the browsers, but not a Zoom meeting", function()
    setup()
    hs.held = { alt = true }
    goes("https://example.com/", "dia")
    goes("https://other.test/", "chrome")
    goes("https://zoom.us/j/123", "zoommtg://zoom.us/join?action=join&confno=123")
end)

test("Links: Zoom meetings and webinars open in Zoom, with host and password kept", function()
    setup()
    goes("https://us02web.zoom.us/j/123456789?pwd=aB3.1&from=x",
        "zoommtg://us02web.zoom.us/join?action=join&confno=123456789&pwd=aB3.1")
    goes("https://acme.zoom.us/w/987", "zoommtg://acme.zoom.us/join?action=join&confno=987")
end)

test("Links: other Zoom pages and look-alikes of Zoom stay in a browser", function()
    setup()
    goes("https://zoom.us/recording/123", "dia")
    goes("https://acme.zoom.us/profile", "chrome")
    goes("https://zoom.us/j/not-a-number", "dia")
    goes("https://evilzoom.us/j/123", "dia")
    goes("https://zoom.us.evil.test/j/123", "dia")
end)

test("Links: Chrome gets the Work profile, whether it's running or not", function()
    setup()
    click("https://example.com/")
    local t = hs.tasks[1]
    assert(t.path:find("/MacOS/Google Chrome$"), "running: ran " .. t.path)
    assert(t.args[1] == "--profile-directory=Default", "running: " .. tostring(t.args[1]))
    setup(nil, true)
    click("https://example.com/")
    t = hs.tasks[1]
    assert(t.path == "/usr/bin/open", "not running: ran " .. t.path)
    assert(table.concat(t.args, " ") == "-b com.google.Chrome --args --profile-directory=Default https://example.com/",
        table.concat(t.args, " "))
end)
