-- Hyper+Return's choice of meeting: the real init.lua under the fake hs in
-- mock.lua, fed made-up Zoom calendar cards through zoomJoinableMeetings
-- (cards as { name, detail }, detail as the card's title reads, and the time
-- as minutes since midnight). It joins a call, so a wrong pick matters.
-- Run from the repo root: lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"

local function setup()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    hs.load(CONFIG)
end

local function card(name, rest)
    return { name = name, detail = name .. " " .. rest }
end

local function at(h, m) return h * 60 + m end

local function pick(cards, nowMin)
    return zoomJoinableMeetings(cards, nowMin)
end

local function expect(got, want)
    assert(got == want, "\n  want: " .. want .. "\n  got:  " .. got)
end

test("Zoom: a single meeting that already ended isn't joined", function()
    setup()
    expect(pick({ card("Standup", "Repeating event Repeating event 9:00 - 9:15 Organizer: x") }, at(10, 0)),
        "none")
end)

test("Zoom: of an ended and an upcoming meeting, the upcoming one", function()
    setup()
    expect(pick({
        card("Standup", "9:00 - 9:15 Organizer: x"),
        card("1:1", "In 5 min 10:05 - 10:30 Organizer: x"),
    }, at(10, 0)), "press: 1:1 (In 5 min · 10:05 – 10:30)")
end)

test("Zoom: two meetings starting together ask", function()
    setup()
    expect(pick({
        card("A", "In 2 min 10:02 - 10:30 Organizer: x"),
        card("B", "In 3 min 10:03 - 10:30 Organizer: x"),
    }, at(10, 0)), "picker: A (In 2 min · 10:02 – 10:30) | B (In 3 min · 10:03 – 10:30)")
end)

test("Zoom: just before midnight, tonight's 00:05 meeting", function()
    setup()
    expect(pick({ card("Late", "In 7 min 00:05 - 00:30 Organizer: x") }, at(23, 58)),
        "press: Late (In 7 min · 00:05 – 00:30)")
end)

test("Zoom: a card whose time can't be read asks, even alone", function()
    setup()
    expect(pick({ card("Mystery", "Now Organizer: x") }, at(10, 0)), "picker: Mystery ( · )")
end)

test("Zoom: 12-hour and 24-hour clocks pick the same", function()
    setup()
    expect(pick({ card("1:1", "In 5 min 3:35 PM - 4:00 PM Organizer: x") }, at(15, 30)),
        "press: 1:1 (In 5 min · 15:35 – 16:00)")
    expect(pick({ card("1:1", "In 5 min 15:35 - 16:00 Organizer: x") }, at(15, 30)),
        "press: 1:1 (In 5 min · 15:35 – 16:00)")
end)

test("Zoom: an en dash between the times reads like a hyphen", function()
    setup()
    expect(pick({ card("1:1", "In 5 min 15:35 \u{2013} 16:00 Organizer: x") }, at(15, 30)),
        "press: 1:1 (In 5 min · 15:35 – 16:00)")
end)

test("Zoom: no cards → none", function()
    setup()
    expect(pick({}, at(10, 0)), "none")
end)
