-- Hammerspoon config
-- Hyper key (Cmd+Option+Ctrl+Shift) via:
--   MacBook:    CapsLock (remapped by Karabiner-Elements)
--   Keyboardio: right thumb-cluster Fn key (set in firmware with Chrysalis;
--               backed up in config/keyboardio/model100.json)

require("hs.ipc")

-- The repo directory this file was dofile'd from, not hs.configdir
-- (~/.hammerspoon only holds the loader)
local configDir = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")
-- Parts with no state of this file's go in files of their own: a file can
-- have 200 locals, this one is close, and past it nothing loads at all.
local notice = dofile(configDir .. "/notice.lua")      -- notice(icon, text): feedback on screen
local after = dofile(configDir .. "/after.lua")        -- after(sec, fn): a one-shot timer that can't be collected
local webPanel = dofile(configDir .. "/webpanel.lua")  -- a popup drawn by a web page
picker = dofile(configDir .. "/picker.lua")(webPanel)  -- a searchable list; global, for the tests and `hs -c`

local hyper = { "cmd", "alt", "ctrl", "shift" }

-- Window moves are instant: the default 0.2 s slide made every tile, layout
-- and the Messages float visibly animate into place
hs.window.animationDuration = 0

-- Every Hyper binding goes through bindHyper so the cheatsheet (hold Hyper
-- alone) lists it. Entries keep bind order; sections appear in first-use order.
--
-- Keys are bound by physical position (macOS kVK_ANSI_* codes), not by
-- character: hs.hotkey resolves "z" with whatever layout is active when the
-- config loads, so a reload while on Czech QWERTZ would move Hyper+Z onto the
-- Y key. Karabiner matches physical keys too, so the whole Hyper layer stays
-- put on any layout. Names missing here (tab, left, right) are
-- layout-independent already.
local ansiKeys = {
    a = 0, s = 1, d = 2, f = 3, h = 4, g = 5, z = 6, x = 7, c = 8, v = 9,
    b = 11, q = 12, w = 13, e = 14, r = 15, y = 16, t = 17, o = 31, u = 32,
    i = 34, p = 35, l = 37, j = 38, k = 40, n = 45, m = 46,
    ["1"] = 18, ["2"] = 19, ["3"] = 20, ["4"] = 21, ["5"] = 23, ["6"] = 22,
    ["7"] = 26, ["8"] = 28, ["9"] = 25, ["0"] = 29, [","] = 43, ["`"] = 50, [";"] = 41,
}
local cheatsheet = {}
-- What pressing a key again does, shown once per cheatsheet section
local sectionNotes = {
    Layouts = "again: swap focus",
    Messages = "again: hide",
}
-- Counts bound key presses (Hyper and plain: F19 moves windows too), so a
-- delayed follow-up (a layout waiting on a launching app, its settling pass,
-- a float's cold start, the second focus of a pair) can tell that another key
-- came in meanwhile and stand down, and so Hyper+Down's memory starts a new
-- group per press. A count of keypresses, not window state.
local keyPresses = 0
-- Every bound key press, and every launcher pick, is appended to USAGE_LOG
-- (time, key, description, action ID; tab-separated) for the hyper-stats
-- script. It stays on this machine, out of the repo. The ID is what
-- hyper-stats counts by: fixed per action, so history survives a binding
-- moving to another key or a reworded description. Never reuse or rename an
-- ID; a new action gets a new one. Lines from before IDs have three columns.
local USAGE_DIR = os.getenv("HOME") .. "/.local/state/hammerspoon"
local USAGE_LOG = USAGE_DIR .. "/usage.tsv"
hs.fs.mkdir(os.getenv("HOME") .. "/.local/state")
hs.fs.mkdir(USAGE_DIR)
local function logUsage(key, desc, id)
    local f = io.open(USAGE_LOG, "a")
    if not f then return end
    f:write(os.date("%Y-%m-%dT%H:%M:%S"), "\t", key, "\t", desc, "\t", id, "\n")
    f:close()
end
-- `id`: the action's fixed ID in the usage log (see logUsage)
local function bindHyperKey(key, id, desc, fn)
    hs.hotkey.bind(hyper, ansiKeys[key] or key, function()
        keyPresses = keyPresses + 1
        logUsage("Hyper+" .. key, desc, id)
        if id ~= "pick-window" and id ~= "claude-sessions" then picker.close() end  -- those toggle it
        fn()
    end)
end
-- `label`, when given, is what the cheatsheet shows instead of the key
local function bindHyper(key, section, id, desc, fn, label)
    table.insert(cheatsheet, { key = key, label = label, section = section, id = id, desc = desc })
    bindHyperKey(key, id, desc, fn)
end

-- A plain key (no Hyper) that should still be on the cheatsheet — e.g. F18,
-- which the Model 100's Any key sends. `label` is what the sheet shows.
-- F13–F20 are physical keys nothing in macOS or the apps uses.
local function bindPlain(key, label, section, id, desc, fn)
    table.insert(cheatsheet, { key = key, label = label, section = section, id = id, desc = desc })
    hs.hotkey.bind({}, key, function()
        keyPresses = keyPresses + 1
        logUsage(key, desc, id)
        picker.close()
        fn()
    end)
end

-- Apps are looked up by bundle ID, never by name: a name matches any process
-- whose display name contains it, and Zoom runs a WebKit helper called
-- "zoom.us Sidebar Web Content" that getApp("zoom.us") returned
-- instead of Zoom — no windows, so layouts waited out their timeout and mute
-- reported "not in a meeting". Keys are the names used throughout this file.
local BUNDLE_IDS = {
    ["Ghostty"] = "com.mitchellh.ghostty",
    ["Dia"] = "company.thebrowser.dia",
    ["Google Chrome"] = "com.google.Chrome",
    ["Slack"] = "com.tinyspeck.slackmacgap",
    ["Notion"] = "notion.id",
    ["zoom.us"] = "us.zoom.xos",
    ["Messages"] = "com.apple.MobileSMS",
    ["Claude"] = "com.anthropic.claudefordesktop",
    ["WhatsApp"] = "net.whatsapp.WhatsApp",
    ["Visual Studio Code"] = "com.microsoft.VSCode",
    ["1Password"] = "com.1password.1password",
    ["Finder"] = "com.apple.finder",
    ["System Settings"] = "com.apple.systempreferences",
    ["Music"] = "com.apple.Music",
    ["Signal"] = "org.whispersystems.signal-desktop",
    ["KeepingYouAwake"] = "info.marcel-dierkes.KeepingYouAwake",
    ["Dock"] = "com.apple.dock",
}

local function getApp(name)
    local id = BUNDLE_IDS[name]
    if not id then return hs.application.get(name) end
    return hs.application.applicationsForBundleID(id)[1]
end

local function launchApp(name)
    local id = BUNDLE_IDS[name]
    if id then hs.application.launchOrFocusByBundleID(id) else hs.application.launchOrFocus(name) end
end

-- Find the best window for an app (handles Zoom's multiple windows)
local function bestWindow(appName)
    local app = getApp(appName)
    if not app then return nil end

    -- For Zoom: prefer the meeting/webinar window over the dashboard
    if appName == "zoom.us" then
        -- Strategy 1: exact title match
        for _, title in ipairs({ "Zoom Meeting", "Zoom Webinar" }) do
            local win = app:getWindow(title)
            if win and win:isVisible() then return win end
        end
        -- Strategy 2: title containing "Meeting" or "Webinar"
        for _, w in ipairs(app:allWindows()) do
            local t = w:title()
            if w:isStandard() and w:isVisible() and
               (t:find("Meeting") or t:find("Webinar")) then
                return w
            end
        end
        -- Strategy 3: largest visible window, skipping the home window
        -- ("Zoom Workplace" since 2024, "Zoom" before)
        local best, bestArea = nil, 0
        for _, w in ipairs(app:allWindows()) do
            local t = w:title()
            if w:isStandard() and w:isVisible() and t ~= "Zoom" and not t:find("^Zoom Workplace") then
                local s = w:size()
                local area = s.w * s.h
                if area > bestArea then best, bestArea = w, area end
            end
        end
        if best then return best end
    end

    return app:mainWindow()
end

local threshold = 20

-- Gaps: every window placed here keeps GAP from the screen's edges.
-- JankyBorders draws its border outside the window, so a window flush with
-- an edge lost that side of it; GAP is a little over the border's width
-- (config/borders/bordersrc). None between the two sides of a split: a gap
-- there would show a strip of whatever is underneath (a maximized window
-- under a pair is hidden only because both cover the same rect), and the
-- focused window's border shows anyway, over its neighbour. A window flush
-- with an edge (dragged, or tiled by macOS) is within threshold, so it
-- still counts as docked.
local GAP = 8

-- A unit rect of the screen as a frame in points, inset by the gaps at the
-- screen's edges
local function gapped(screen, unit)
    local s = screen:frame()
    local l = unit.x < 0.001 and GAP or 0
    local r = unit.x + unit.w > 0.999 and GAP or 0
    local t = unit.y < 0.001 and GAP or 0
    local b = unit.y + unit.h > 0.999 and GAP or 0
    return hs.geometry.rect(s.x + unit.x * s.w + l, s.y + unit.y * s.h + t,
        unit.w * s.w - l - r, unit.h * s.h - t - b)
end

-- Check if a window occupies a given unit rect of its screen (position only)
local function inPosition(win, unitRect)
    if not win then return false end
    local f, want = win:frame(), gapped(win:screen(), unitRect)
    return math.abs(f.x - want.x) < threshold
        and math.abs(f.y - want.y) < threshold
        and math.abs(f.w - want.w) < threshold
        and math.abs(f.h - want.h) < threshold
end

-- Sides, one definition for every key. A window is *docked* on a side when it
-- is full height and flush with that screen edge, at any width — a half, or
-- either part of a 60/40 split (Hyper+R). Its *side* is where its centre is,
-- so a two-thirds window flush right counts as right even though its left
-- edge is left of the midpoint. Exact halves agreed with any rule; splits
-- don't, which is why nothing below tests for a half.
local function dockedSide(win)
    if not win then return nil end
    -- The screen less its outer gaps: where a maximized window ends
    local f, s = win:frame(), gapped(win:screen(), hs.geometry.rect(0, 0, 1, 1))
    if math.abs(f.y - s.y) >= threshold or math.abs(f.h - s.h) >= threshold
        or f.w >= s.w - threshold then
        return nil
    end
    if math.abs(f.x - s.x) < threshold then return "left" end
    if math.abs(f.x + f.w - (s.x + s.w)) < threshold then return "right" end
    return nil
end

local function sideOf(win)
    local s = win:screen():frame()
    return win:frame().center.x < s.x + s.w / 2 and "left" or "right"
end

local function otherSide(side) return side == "left" and "right" or "left" end

-- Where a docked window's inner edge is, as a share of the screen width
local function splitRatio(win)
    local f, s = win:frame(), win:screen():frame()
    local edge = dockedSide(win) == "left" and f.x + f.w or f.x
    return (edge - s.x) / s.w
end

-- The unit rect of one side of a split at `ratio` (the left side's share)
local function sideRect(side, ratio)
    if side == "left" then return hs.geometry.rect(0, 0, ratio, 1) end
    return hs.geometry.rect(ratio, 0, 1 - ratio, 1)
end

-- The screen's split: that of the topmost docked window on it, other than
-- `except` (the one being placed); a half with nothing docked. One split
-- per screen, read off the windows each time — what anything placed on a
-- side takes, so it lines up with what's already there.
local function currentSplit(screen, except)
    local docked = hs.fnutils.find(hs.window.orderedWindows(), function(w)
        return w ~= except and w:isStandard() and w:screen() == screen and dockedSide(w) ~= nil
    end)
    return docked and splitRatio(docked) or 0.5
end

-- Check if a window occupies a given unit rect AND is the topmost window there.
-- Position-only checks are fooled by windows stacked at the same coordinates
-- (e.g. Slack and Dia both tiled right, with one covering the other).
-- "Covered": a standard window above it hides more than half of it — the
-- same half (Slack over Dia), or a maximized window over the whole layout
-- (Ghostty over Zoom | Notion), which a same-x-and-width test missed.
local function isCovered(win)
    local f = win:frame()
    for _, w in ipairs(hs.window.orderedWindows()) do
        if w == win then return false end
        if w:isStandard() and f:intersect(w:frame()).area > f.area / 2 then
            return true
        end
    end
    return false
end
local function isTiled(win, unitRect)
    return inPosition(win, unitRect) and not isCovered(win)
end

-- Hyper+Down's memory: the last action — every window one Hyper press moved
-- (a layout moves two, a swap two, Hyper+A one), each with its frame from
-- before. The one exception to deriving everything from live frames — "where
-- was it before" can't be read off the screen — and it's used only to restore
-- (Hyper+Down, and Hyper+S un-maximizing); nothing decides a layout from it. Keyed by window id, so a closed window is
-- simply skipped. A move during the same press joins the group; the first
-- move of a new press starts a new one.
local lastMove = { press = -1, frames = {} }
local function remember(win)
    if not (win and win:id()) then return end
    if lastMove.press ~= keyPresses then lastMove = { press = keyPresses, frames = {} } end
    -- The frame from before this action, not from between two of its moves
    if not lastMove.frames[win:id()] then lastMove.frames[win:id()] = win:frame() end
end
-- Move to a unit rect, remembering where it was (not on settling passes,
-- which only repeat a move the first pass already remembered)
local function moveWin(win, unitRect, settling)
    if not win then return end
    if not settling then remember(win) end
    win:setFrame(gapped(win:screen(), unitRect))
end
local function setWinFrame(win, frame)
    remember(win)
    win:setFrame(frame)
end

-- Two windows docked on opposite sides of the same split: what a "beside"
-- press leaves (50/50, or whatever Hyper+R made it)
local function besideEachOther(a, b)
    local sa, sb = dockedSide(a), dockedSide(b)
    return sa ~= nil and sb ~= nil and sa ~= sb
        and math.abs(splitRatio(a) - splitRatio(b)) * a:screen():frame().w < threshold
end

-- The next standard window below `win` in z-order that isn't another window
-- of the same app — what "the window you came from" means for "beside"
local function windowBelow(win)
    local pid = win and win:application() and win:application():pid()
    return hs.fnutils.find(hs.window.orderedWindows(), function(w)
        return w ~= win and w:isStandard() and w:application():pid() ~= pid
    end)
end

-- Apps whose window has to be opened rather than launched: with no Finder
-- window open, Finder's "main window" is the Desktop
local openers = {
    Finder = function() hs.task.new("/usr/bin/open", nil, { os.getenv("HOME") }):start() end,
}

-- Call ready(wins) once every named app has a standard window (bestWindow),
-- launching any that hasn't. Shared by the layouts and "beside".
--
-- Cold start (an app not running, or running without a window): launchOrFocus()
-- returns before the window exists, and Slack or Notion take seconds to create
-- one. So poll every 0.1 s, up to 10 s, until the windows exist, then call
-- ready — and again 0.5 s later with settling = true (move only, no focus),
-- because Electron apps restore their own saved frame just after the window
-- appears, undoing the first move. A window still missing at the deadline is
-- nil in wins. When all windows already exist, ready runs at once.
local function whenWindows(names, ready)
    local wins = {}
    local function found()
        local all = true
        for i, name in ipairs(names) do
            if not wins[i] then
                local w = bestWindow(name)
                if w and w:isStandard() then wins[i] = w else all = false end
            end
        end
        return all
    end
    -- A hidden app's windows are invisible to Hammerspoon until it's unhidden,
    -- so unhide first and give its windows 0.3 s to show (they take ~20 ms)
    -- before opening one — otherwise Finder's opener adds a second window
    -- next to the hidden one
    local unhidden = {}
    for i, name in ipairs(names) do
        local app = getApp(name)
        if app and app:isHidden() then
            app:unhide()
            unhidden[i] = true
        end
    end
    if found() then
        ready(wins)
        return
    end
    local function open(hidden)
        for i, name in ipairs(names) do
            if not wins[i] and (unhidden[i] or false) == hidden then
                (openers[name] or launchApp)(name)
            end
        end
    end
    open(false)
    local press = keyPresses
    local start, graceOver = hs.timer.secondsSinceEpoch(), false
    hs.timer.waitUntil(function()
        if found() then return true end
        local elapsed = hs.timer.secondsSinceEpoch() - start
        if not graceOver and elapsed > 0.3 then
            graceOver = true
            open(true)
        end
        return elapsed > 10
    end, function()
        -- Not if another key came in meanwhile, here or on the settling pass:
        -- moving the windows now would undo it
        if keyPresses ~= press then return end
        ready(wins)
        after(0.5, function()
            if keyPresses == press then ready(wins, true) end
        end)
    end, 0.1)
end

-- Raise `back`, then `front` over it. Rapid focus() calls race with the macOS
-- window server — the second call lands before the first is processed, so the
-- final z-order is unpredictable. A 50 ms gap lets each call settle; it's
-- imperceptible to humans but enough for the window server.
local function raisePair(back, front)
    if back then back:focus() end
    local press = keyPresses
    after(0.05, function()
        if front and keyPresses == press then front:focus() end
    end)
end

-- Tile two apps side by side; repeat press cycles focus.
--
-- KEY PRINCIPLE: never rely on memoized state — always derive from live window
-- positions. Memoized flags (like "tiled = true") go stale when the user moves
-- or maximizes windows between presses.
--
-- Cycle-vs-tile decision uses isTiled() on BOTH windows: only cycles when both
-- the expected apps are actually in position. This also handles layout switching
-- (e.g. Hyper+V then Hyper+C) correctly — a leftover window from a previous
-- layout won't match because isTiled checks the specific app's window.
local function tilePair(leftApp, rightApp)
    local lw = bestWindow(leftApp)
    local rw = bestWindow(rightApp)
    -- If both windows are already in position, cycle focus — at whatever
    -- split they share, so a Hyper+R split isn't reset to halves
    if dockedSide(lw) == "left" and besideEachOther(lw, rw)
        and isTiled(lw, sideRect("left", splitRatio(lw)))
        and isTiled(rw, sideRect("right", splitRatio(rw))) then
        local la = getApp(leftApp)
        if la and la:isFrontmost() then rw:focus() else lw:focus() end
        return
    end
    -- Read once, before anything moves: an Electron app restoring its own
    -- frame mid-launch would otherwise be what the settling pass reads
    local ratio = currentSplit(hs.screen.mainScreen())
    whenWindows({ leftApp, rightApp }, function(wins, settling)
        local l, r = wins[1], wins[2]
        moveWin(l, sideRect("left", ratio), settling)
        moveWin(r, sideRect("right", ratio), settling)
        -- Right first (brings it above the old occupant), then left on top
        if not settling then raisePair(r, l) end
    end)
end

-- Put an app's window on the other half from `anchor`, the window you're
-- working in: an anchor tiled right stays right and the app goes left;
-- tiled left, maximized or anything else, the anchor takes the left side,
-- at the screen's split.
-- The app ends up focused — it was summoned to be used. Whatever was on that
-- half stays underneath (Hyper+` reaches it). Sides are decided from the
-- anchor's live frame on every call, so the Electron re-move lands the same.
local function placeBeside(name, anchor)
    if not anchor then return end
    -- A docked anchor keeps its side and width; anything else takes the
    -- left side of the split docked windows below it share. Read once, as
    -- in tilePair.
    local side, ratio = dockedSide(anchor), nil
    if side then ratio = splitRatio(anchor) else side, ratio = "left", currentSplit(anchor:screen(), anchor) end
    whenWindows({ name }, function(wins, settling)
        local win = wins[1]
        if not win or win == anchor then return end
        moveWin(anchor, sideRect(side, ratio), settling)
        moveWin(win, sideRect(otherSide(side), ratio), settling)
        if not settling then raisePair(anchor, win) end
    end)
end

-- Layouts (bottom row: Z, X, C, V)
bindHyper("z", "Layouts", "layout-ghostty-dia", "Ghostty | Dia", function() tilePair("Ghostty", "Dia") end)
bindHyper("x", "Layouts", "layout-zoom-notion", "Zoom | Notion", function() tilePair("zoom.us", "Notion") end)
bindHyper("c", "Layouts", "layout-zoom-slack", "Zoom | Slack", function() tilePair("zoom.us", "Slack") end)
bindHyper("v", "Layouts", "layout-zoom-dia", "Zoom | Dia", function() tilePair("zoom.us", "Dia") end)

-- Hyper+Tab = toggle focus between left and right windows.
-- These three only consider standard windows: the input-mode indicator macOS
-- shows beside the cursor after a US/CZ switch is an AXDialog owned by the
-- front app, sits on top of the z-order, and would otherwise be "focused" —
-- a press that does nothing. Zoom's control strips are non-standard too.
bindHyper("tab", "Windows", "focus-other-half", "Focus the other half", function()
    local current = hs.window.focusedWindow()
    if not current then return end
    -- Nothing tiled (maximized, floating): no "other half", so the next
    -- window down instead, like Cmd+` across apps
    if not dockedSide(current) then
        local nextDown = hs.fnutils.find(hs.window.orderedWindows(), function(w)
            return w ~= current and w:isStandard()
        end)
        if nextDown then nextDown:focus() end
        return
    end
    local targetSide = otherSide(sideOf(current))
    local wins = hs.fnutils.filter(hs.window.orderedWindows(), function(w)
        return w:isStandard() and w ~= current and sideOf(w) == targetSide
    end)
    -- The other half is empty: the next window down, as with nothing tiled
    local target = wins[1] or hs.fnutils.find(hs.window.orderedWindows(), function(w)
        return w ~= current and w:isStandard()
    end)
    if target then target:focus() end
end)

-- Hyper+Left/Right = focus window in that direction
bindHyper("left", "Windows", "focus-left", "Focus left half", function()
    local wins = hs.fnutils.filter(hs.window.orderedWindows(), function(w)
        return w:isStandard() and sideOf(w) == "left"
    end)
    if wins[1] then wins[1]:focus() end
end)

bindHyper("right", "Windows", "focus-right", "Focus right half", function()
    local wins = hs.fnutils.filter(hs.window.orderedWindows(), function(w)
        return w:isStandard() and sideOf(w) == "right"
    end)
    if wins[1] then wins[1]:focus() end
end)

-- Hyper+` = cycle the windows stacked where the focused one is (Slack and
-- Notion both tiled right, two maximized windows, two floats at the same
-- spot) — Cmd+`, but per spot instead of per app. Each press brings the
-- bottom-most window of the stack to the front: with A over B over C that's
-- C, then B, then A again. Raising the one just below the top would only
-- ever flip between the top two. Derived from live frames and z-order.
-- Also on Hyper+; — on the MacBook, ` with Caps Lock held is a stretch.
local function cycleStack()
    local current = hs.window.focusedWindow()
    if not current then return end
    local f = current:frame()
    local function samePlace(w)
        local g = w:frame()
        return w:isStandard() and math.abs(g.x - f.x) < threshold and math.abs(g.y - f.y) < threshold
            and math.abs(g.w - f.w) < threshold and math.abs(g.h - f.h) < threshold
    end
    local stack = hs.fnutils.filter(hs.window.orderedWindows(), samePlace)
    if #stack > 1 then stack[#stack]:focus() end
end
bindHyper("`", "Windows", "cycle-stack", "Cycle windows stacked on this half", cycleStack, "`/;")
bindHyperKey(";", "cycle-stack", "Cycle windows stacked on this half", cycleStack)

-- Hyper+E = swap sides: the topmost left and right windows trade sides, each
-- keeping its width (a 60/40 split becomes 40/60), and the focused one keeps
-- focus. One side empty: the focused window moves over.
bindHyper("e", "Windows", "swap-sides", "Swap the two sides", function()
    local current = hs.window.focusedWindow()
    if not current then return end
    local function topDocked(side)
        return hs.fnutils.find(hs.window.orderedWindows(), function(w)
            return w:isStandard() and dockedSide(w) == side
        end)
    end
    local l, r = topDocked("left"), topDocked("right")
    -- The left window's width as the right side, and vice versa
    local function flipped(w) return sideRect(otherSide(dockedSide(w)), 1 - splitRatio(w)) end
    if l and r then
        local lTo, rTo = flipped(l), flipped(r)
        -- Every other docked window stays on its side but follows the split
        -- to where the pair puts it, as with Hyper+R
        local screen, to = l:screen(), 1 - splitRatio(l)
        for _, w in ipairs(hs.window.orderedWindows()) do
            local side = dockedSide(w)
            if w ~= l and w ~= r and w:isStandard() and side and w:screen() == screen then
                moveWin(w, sideRect(side, to))
            end
        end
        moveWin(l, lTo)
        moveWin(r, rTo)
        raisePair(current == l and r or l, current)
    elseif l or r then
        -- Undocked: beside the docked side, at its split
        local docked = l or r
        moveWin(current, dockedSide(current) and flipped(current)
            or sideRect(otherSide(dockedSide(docked)), splitRatio(docked)))
    end
end)

-- Hyper+Up = reading frame: centered, two thirds of the width, full height —
-- a maximized window is too wide to read on the 5K. On the MacBook's own
-- screen it just maximizes. Again (already in the frame): maximize.
local reading = hs.geometry.rect(1 / 6, 0, 2 / 3, 1)
bindHyper("up", "Windows", "reading-frame", "Reading frame: centered ⅔ (MacBook: maximize)", function()
    local win = hs.window.focusedWindow()
    if not win then return end
    local builtin = win:screen():name():find("^Built%-in")
    if builtin or inPosition(win, reading) then
        moveWin(win, hs.geometry.rect(0, 0, 1, 1))
    else
        moveWin(win, reading)
    end
end)

-- Hyper+Down = undo the last move: every window it moved goes back (both
-- halves of a layout, swap or "beside"; tiles, maximize, the reading frame,
-- floats). Recorded as a move itself, so again: redo.
bindHyper("down", "Windows", "undo-move", "Undo the last move (again: redo)", function()
    local undo = lastMove
    for id, frame in pairs(undo.frames) do
        local win = hs.window.get(id)
        if win then setWinFrame(win, frame) end
    end
end)

-- Hyper+G = every window in one list, front to back (minimized ones last),
-- filtered by typing parts of the app name and title. Ghostty titles carry the
-- folder and the running command, so a particular Claude session is a few
-- keystrokes.
bindHyper("g", "Windows", "pick-window", "Pick a window by app or title", function()
    if picker.toggled("Windows") then return end
    local choices, seen = {}, {}
    local function add(w)
        if seen[w:id()] or not w:isStandard() then return end
        seen[w:id()] = true
        local app = w:application()
        table.insert(choices, {
            text = w:title() ~= "" and w:title() or app:name(),
            sub = app:name() .. (w:isMinimized() and " · minimized" or ""),
            bundleID = app:bundleID(),
            win = w,  -- not its ID: hs.window.get lists every window again
        })
    end
    for _, w in ipairs(hs.window.orderedWindows()) do add(w) end
    for _, w in ipairs(hs.window.allWindows()) do if w:isMinimized() then add(w) end end
    picker.open("Windows", choices, function(choice)
        if choice.win:isMinimized() then choice.win:unminimize() end
        choice.win:focus()
    end)
end)

-- Hyper+F = toggle native fullscreen
bindHyper("f", "Windows", "fullscreen", "Toggle native fullscreen", function()
    local win = hs.window.focusedWindow()
    if win then win:toggleFullScreen() end
end)

-- Splits. Steps are the left side's share for Hyper+R and the focused
-- window's own share for a repeated Hyper+A/D: thirds on the Dell (60 next
-- to 67 was too close to see), 60/40 on the MacBook, where a third is
-- ~500 pt — narrower than Messages or Slack will go.
local SPLITS = { 0.5, 2 / 3, 1 / 3 }
local SPLITS_BUILTIN = { 0.5, 0.6, 0.4 }

local function splitSteps(screen)
    return screen:name():find("^Built%-in") and SPLITS_BUILTIN or SPLITS
end

-- The step after the nearest one: a split off the list (a window dragged by
-- hand) counts as its nearest step
local function nextStep(steps, value)
    local nearest = 1
    for i, step in ipairs(steps) do
        if math.abs(step - value) < math.abs(steps[nearest] - value) then nearest = i end
    end
    return steps[nearest % #steps + 1]
end

-- Move the screen's split to `to` (the left side's share): every window
-- docked on that screen follows, each on its own side — the partner, anything
-- stacked under either (Hyper+` cycles a stack only while its windows share a
-- frame), and windows left at an older split (a 50/50 pair under a 33/66
-- one), so the one you bring forward next already fits. One split per screen.
local function moveSplit(screen, to)
    for _, w in ipairs(hs.window.orderedWindows()) do
        local side = dockedSide(w)
        if w:isStandard() and side and w:screen() == screen then
            moveWin(w, sideRect(side, to))
        end
    end
end

-- Hyper+A/D = tile left / right half. Again, on a window already docked on
-- that side: its own width steps ½ → ⅔ → ⅓ → ½ (Rectangle's convention), the
-- split moving with everything docked at it, as with Hyper+R. So A always
-- resizes the left window and D the right one.
local function tileSide(side)
    local win = hs.window.focusedWindow()
    if not win then return end
    if dockedSide(win) ~= side then
        moveWin(win, sideRect(side, currentSplit(win:screen(), win)))
        return
    end
    local split = splitRatio(win)
    local share = side == "left" and split or 1 - split
    local nextShare = nextStep(splitSteps(win:screen()), share)
    moveSplit(win:screen(), side == "left" and nextShare or 1 - nextShare)
end
bindHyper("a", "Windows", "tile-left", "Tile left, at the split (again: ⅔, ⅓)", function() tileSide("left") end)
bindHyper("d", "Windows", "tile-right", "Tile right, at the split (again: ⅔, ⅓)", function() tileSide("right") end)

-- Hyper+R = move the split: 50 → 67 → 33 → 50 % (the left side's share),
-- from wherever it is now, whichever side is focused. Read from live frames
-- each press.
bindHyper("r", "Windows", "move-split", "Move the split: 50 → 67 → 33 %", function()
    local win = hs.window.focusedWindow()
    if not dockedSide(win) then return end
    local split = splitRatio(win)
    moveSplit(win:screen(), nextStep(splitSteps(win:screen()), split))
end)

-- Hyper+S again, on a window that's already maximized, puts it back where it
-- was — when the last move was this window maximizing, Hyper+Down's record
-- has that frame (a restore, which is what the record is for). Otherwise
-- (maximized some other way, or something moved since) beside the next
-- standard window below it, at its split: terminal maximized over
-- Slack-on-the-right goes left. With nothing below, the left half.
bindHyper("s", "Windows", "maximize", "Maximize (again: back beside)", function()
    local win = hs.window.focusedWindow()
    if not win then return end
    if not inPosition(win, hs.geometry.rect(0, 0, 1, 1)) then
        moveWin(win, hs.geometry.rect(0, 0, 1, 1))
        return
    end
    local before = lastMove.frames[win:id()]
    if before and before.w < win:screen():frame().w - threshold then
        setWinFrame(win, before)
        return
    end
    local below = hs.fnutils.find(hs.window.orderedWindows(), function(w)
        return w ~= win and w:isStandard()
    end)
    -- Beside a docked window: the rest of its split. Otherwise the left
    -- side of the screen's split.
    local side = below and otherSide(sideOf(below)) or "left"
    local ratio = currentSplit(win:screen(), win)
    moveWin(win, sideRect(side, ratio))
end)

-- Hyper+Q = send the front app to the background, as Cmd+H does: macOS hands
-- focus back to the app used before. Cmd+Q next to it is the real quit; a
-- stray Hyper+Q only hides, and Hyper+1–7 or the launcher bring it back.
bindHyper("q", "Windows", "hide-app", "Hide the front app (like Cmd+H)", function()
    local app = hs.application.frontmostApplication()
    if app then app:hide() end
end)

-- Hyper+1-7 = focus app. Third field: cheatsheet label when the process name
-- isn't the one people say.
local appKeys = {
    { "1", "Ghostty" },
    { "2", "Dia" },
    { "3", "Google Chrome", "Chrome" },
    { "4", "Slack" },
    { "5", "Notion" },
    { "6", "zoom.us", "Zoom" },
    { "7", "Claude" },
}
-- bestWindow, so Zoom in a call means the call window, never its meetings
-- list ("Zoom Workplace"), and every app gets its real window rather than
-- whichever one macOS last activated.
-- Pressing it again on the app already in front does nothing: a repeat press
-- that put it beside the window below (and a third that maximized) retiled
-- the screen on every accidental double-tap. "Beside" is the launcher's
-- Shift+key, asked for on purpose.
local function focusApp(name)
    local win = bestWindow(name)
    if win and win == hs.window.focusedWindow() then
        return
    elseif win then
        win:focus()
    else
        launchApp(name)
    end
end
-- App name → its Hyper key, for the launcher panel's hints
local appHyperKeys = {}
for _, binding in ipairs(appKeys) do
    appHyperKeys[binding[2]] = binding[1]
    -- ID by app, not key: "app-ghostty", "app-zoom.us"
    bindHyper(binding[1], "Apps", "app-" .. binding[2]:lower():gsub(" ", "-"), binding[3] or binding[2],
        function() focusApp(binding[2]) end)
end

bindHyper("9", "Apps", "claude-sessions", "Claude sessions (in Ghostty)", dofile(configDir .. "/claude.lua")(picker, notice))

-- Zoom mute state from the call toolbar's mic button (AXIdentifier "audio"),
-- which offers the opposite action: "Unmute my audio" means muted. Not the
-- AXTabGroups: there is one per participant tile, and the first is usually
-- someone else's (your own tile is fastest to update, but finding it means
-- knowing your display name). Both the button and the Meeting menu lag a
-- toggle by ~1.2 s.
local function isZoomMuted()
    local zoom = getApp("zoom.us")
    if not zoom then return nil end
    local axApp = hs.axuielement.applicationElement(zoom)
    axApp:setTimeout(0.25)  -- also read every 2 s by the menu bar monitor: a hung Zoom mustn't stall it
    for _, win in ipairs(axApp:childrenWithRole("AXWindow")) do
        for _, button in ipairs(win:childrenWithRole("AXButton")) do
            if button:attributeValue("AXIdentifier") == "audio" then
                local desc = button:attributeValue("AXDescription") or ""
                if desc:find("^Unmute") then return true end
                if desc:find("^Mute") then return false end
            end
        end
    end
    -- Toolbar not exposed: fall back to the menu
    if zoom:findMenuItem({ "Meeting", "Unmute audio" }) then return true end
    if zoom:findMenuItem({ "Meeting", "Mute audio" }) then return false end
    return nil -- not in a meeting
end

-- Toggle Zoom mute from any app, without switching focus.
-- Zoom reports a toggle ~1.2 s late (button and menu alike), so a quick
-- double press would read a stale state. Presses before the alert are one
-- burst: its first press's state plus the press count gives the state to
-- expect, and only the last press reports, once Zoom shows it. The burst
-- lives only until that alert; nothing outlives it.
-- The first look comes MUTE_SETTLE after the last press: sooner, a double
-- press "confirmed" its expected state from Zoom's stale display before
-- either toggle showed, and the burst ended under a press still to come.
local MUTE_SETTLE = 1.0
local muteBurst = nil
local function toggleZoomMute()
    local zoom = getApp("zoom.us")
    if not zoom then
        notice("zoom_off", "Zoom not running")
        return
    end
    -- Not `muteBurst and muteBurst.start or …`: a burst that started unmuted
    -- has start == false, which that idiom would replace with a fresh read
    local before
    if muteBurst then before = muteBurst.start else before = isZoomMuted() end
    if not (zoom:selectMenuItem({ "Meeting", "Unmute audio" }) or
            zoom:selectMenuItem({ "Meeting", "Mute audio" })) then
        notice("warning", "Not in a meeting")
        return
    end
    muteBurst = { start = before, presses = (muteBurst and muteBurst.presses or 0) + 1 }
    local burst = muteBurst
    local expected = before
    if before ~= nil and burst.presses % 2 == 1 then expected = not before end
    local tries = 0
    local function announce()
        if muteBurst ~= burst then return end -- a later press reports instead
        local muted = isZoomMuted()
        tries = tries + 1
        if (expected == nil or muted ~= expected) and tries < 40 then
            after(0.1, announce)
            return
        end
        muteBurst = nil
        if resourceMonitor then resourceMonitor.refreshMic() end
        if muted == true then
            notice("mic_off", "Muted")
        elseif muted == false then
            notice("mic", "Unmuted")
        else
            notice("mic_unknown", "Toggled")
        end
    end
    after(MUTE_SETTLE, announce)
end
bindHyper("m", "Zoom", "zoom-mute", "Mute / unmute (from any app)", toggleZoomMute)

-- Stop (`stop` true) or start Zoom's video, as the menu bar monitor's
-- camera pill does: the Meeting menu, like mute (its titles in Zoom's
-- en.lproj: "Stop video" / "Start video"). One direction only, never a blind
-- toggle: the pill is red when *any* app has a camera on, and a click meant
-- to stop the camera must never start Zoom's. No alert on success: the pill
-- and macOS's own indicator show the result.
local function setZoomVideo(stop)
    local zoom = getApp("zoom.us")
    if zoom and zoom:selectMenuItem({ "Meeting", stop and "Stop video" or "Start video" }) then return true end
    if zoom and stop and zoom:findMenuItem({ "Meeting", "Start video" }) then
        notice("warning", "Zoom's video is off: another app has the camera")
    else
        notice("warning", "Not in a meeting")
    end
    return false
end
bindPlain("f18", "Any", "Zoom", "zoom-mute-any", "Mute / unmute (Model 100 Any key → F18)", toggleZoomMute)

-- Hyper+Return = start / join the meeting that's about to begin, from any app.
-- The work calendar isn't in macOS Calendar, but Zoom's home window has it: its
-- calendar sidebar is a web view whose cards are readable through AX, and
-- about 10 minutes before a Zoom meeting (once it's under way too) the card
-- gains a button titled "Start" (you host) or "Join" — for any meeting link,
-- not only Zoom's: Join on a Teams meeting opens it in the browser. The cards
-- with that button are the candidates, minus meetings that have already ended
-- (a finished meeting still open in Zoom keeps its button), never brought back
-- even when that leaves none: this joins a call. The one whose start
-- is nearest to now wins — at 16:29, the 16:30 meeting beats the one running
-- since 16:00, which you're presumably in. Only starts within 5 minutes of
-- each other ask (a picker, soonest first), and so does a card whose time
-- can't be read, even alone; none → say so. A hidden Zoom is unhidden first (its windows are invisible
-- to AX until then); a quit one is launched, and its sidebar takes ~9 s to load.
local function zoomMeetingCards()
    local zoom = getApp("zoom.us")
    if not zoom then return {} end
    local ax = hs.axuielement.applicationElement(zoom)
    ax:setTimeout(1)
    local cards = {}
    local function walk(e, depth)
        if depth > 16 then return end
        local children = e:attributeValue("AXChildren") or {}
        if e:attributeValue("AXRole") == "AXGroup" then
            local name, button
            for _, c in ipairs(children) do
                local role = c:attributeValue("AXRole")
                if role == "AXStaticText" and not name then name = c:attributeValue("AXValue") end
                if role == "AXButton" then
                    local t = c:attributeValue("AXTitle")
                    if t == "Start" or t == "Join" then button = c end
                end
            end
            if button then
                -- The card's own title reads "<name> In 6 min … 15:30 - 15:55 …"
                table.insert(cards, { name = name or "?", detail = e:attributeValue("AXTitle") or "", button = button })
                return
            end
        end
        for _, c in ipairs(children) do walk(c, depth + 1) end
    end
    for _, w in ipairs(ax:attributeValue("AXWindows") or {}) do walk(w, 0) end
    return cards
end
-- The card's title is its screen-reader text: "<name> <status> [Repeating
-- event Repeating event] 15:30 - 15:55 Organizer: … press Tab for more
-- options…". Status is "In 8 min", "Now" or a date. Pull out status and times,
-- drop meetings that ended, keep the nearest. Returns the cards and whether to
-- ask even for one (no time could be read, so nearness wasn't checked).
local function chooseMeetings(found, nowMin)
    -- Minutes since midnight from "15:30" or "3:30 PM"; nil if it doesn't parse
    local function minutes(h, m, ampm)
        h, m = tonumber(h), tonumber(m)
        ampm = (ampm or ""):upper()
        if ampm == "PM" and h < 12 then h = h + 12 elseif ampm == "AM" and h == 12 then h = 0 end
        return h * 60 + m
    end
    local open = {}
    for _, c in ipairs(found) do
        -- Lua patterns match bytes, so a class can't hold a multibyte en or em
        -- dash: turn them into hyphens first
        local rest = c.detail:sub(#c.name + 2):gsub("\u{2013}", "-"):gsub("\u{2014}", "-")
        local sh, sm, sap, eh, em, eap =
            rest:match("(%d%d?):(%d%d)%s*([AaPp]?[Mm]?)%s*[-–]%s*(%d%d?):(%d%d)%s*([AaPp]?[Mm]?)")
        c.status = rest:match("^(.-) Repeating event") or rest:match("^(.-) %d%d?:%d%d") or ""
        c.start = sh and minutes(sh, sm, sap ~= "" and sap or eap)
        local ending = eh and minutes(eh, em, eap)
        c.time = c.start and string.format("%02d:%02d – %02d:%02d", c.start // 60, c.start % 60, ending // 60, ending % 60) or ""
        -- Over = ended earlier today. Not over: an end before the start (it
        -- runs past midnight), or a start in the next 12 hours counting across
        -- midnight (at 23:58, 00:05–00:30 is tonight's, not this morning's)
        local upcoming = c.start and (c.start - nowMin) % 1440 < 720
        if not ending or ending < c.start or ending > nowMin or upcoming then table.insert(open, c) end
    end
    local timed = {}
    for _, c in ipairs(open) do
        if c.start then
            -- Around the clock: at 23:58 a 00:05 start is 7 minutes away
            local d = math.abs(c.start - nowMin)
            c.distance = math.min(d, 1440 - d)
            table.insert(timed, c)
        end
    end
    -- No card's time parsed: offer them all, in the picker, rather than nothing
    if #timed == 0 then return open, #open > 0 end
    table.sort(timed, function(a, b) return a.distance < b.distance end)
    -- Keep the nearest, plus any about as near (genuinely simultaneous starts)
    local picked = {}
    for _, c in ipairs(timed) do
        if c.distance - timed[1].distance < 5 then table.insert(picked, c) end
    end
    table.sort(picked, function(a, b) return a.start < b.start end)
    return picked, false
end
local function meetingCandidates()
    local now = os.date("*t")
    return chooseMeetings(zoomMeetingCards(), now.hour * 60 + now.min)
end
-- Global so `hs -c` can show what Hyper+Return would do, without pressing.
-- Tests pass made-up cards ({ name, detail } — detail as the card title reads)
-- and minutes since midnight instead of the live Zoom window and clock.
function zoomJoinableMeetings(cards, nowMin)
    local picked, ask
    if cards then picked, ask = chooseMeetings(cards, nowMin) else picked, ask = meetingCandidates() end
    if #picked == 0 then return "none" end
    local out = {}
    for _, c in ipairs(picked) do
        table.insert(out, string.format("%s (%s · %s)", c.name, c.status, c.time))
    end
    return ((#picked > 1 or ask) and "picker: " or "press: ") .. table.concat(out, " | ")
end

local function pressMeeting(cards, ask)
    if #cards == 1 and not ask then
        cards[1].button:performAction("AXPress")
        return
    end
    local choices = {}
    for i, c in ipairs(cards) do
        choices[i] = { text = c.name, sub = c.status .. " · " .. c.time, bundleID = BUNDLE_IDS["zoom.us"], button = c.button }
    end
    picker.open("Meetings", choices, function(choice) choice.button:performAction("AXPress") end)
end

local function joinNextMeeting()
    local zoom = getApp("zoom.us")
    if zoom and zoom:isHidden() then zoom:unhide() end
    if zoom then
        local cards, ask = meetingCandidates()
        if #cards > 0 then pressMeeting(cards, ask) return end
        if #zoom:allWindows() > 0 then
            notice("calendar", "No Zoom meeting starting soon")
            return
        end
    end
    -- Not running, or no home window: open it and wait for the sidebar
    launchApp("zoom.us")
    local deadline, cards, ask = hs.timer.secondsSinceEpoch() + 15, {}, false
    hs.timer.waitUntil(function()
        cards, ask = meetingCandidates()
        return #cards > 0 or hs.timer.secondsSinceEpoch() > deadline
    end, function()
        if #cards > 0 then pressMeeting(cards, ask) else notice("calendar", "No Zoom meeting starting soon") end
    end, 0.5)
end
bindHyper("return", "Zoom", "zoom-join", "Start / join the meeting about to begin", joinNextMeeting)

-- Hyper+0 = toggle KeepingYouAwake through its URL scheme, no menu bar click.
-- Its state isn't visible otherwise, so the alert says which way it went.
-- The state is read, never assumed: while active it runs a `caffeinate` child
-- process. Hyper+0 asks for the opposite of what's running now (activate or
-- deactivate, not its blind `toggle`), then waits up to 2 s for the process to
-- match and reports what it finds — so a manual click on the icon in between
-- can't put the alert out of step.
local function awakeOn()
    local app = getApp("KeepingYouAwake")
    return app ~= nil and hs.execute("/usr/bin/pgrep -P " .. app:pid() .. " caffeinate"):match("%d") ~= nil
end

local function toggleAwake()
    local want = not awakeOn()
    hs.urlevent.openURL("keepingyouawake:///" .. (want and "activate" or "deactivate"))
    local deadline = hs.timer.secondsSinceEpoch() + 2
    hs.timer.waitUntil(function()
        return awakeOn() == want or hs.timer.secondsSinceEpoch() > deadline
    end, function()
        local on = awakeOn()
        notice(on and "awake" or "asleep", (on and "Awake: on" or "Awake: off")
            .. (on ~= want and " (didn't change)" or ""))
    end, 0.1)
end
bindHyper("0", "Utilities", "keep-awake", "Keep the Mac awake (KeepingYouAwake on / off)", toggleAwake)

-- Audio setups: Headset (Shokz), External (the Dell's audio out to the desk
-- speakers, a desk mic) and Built-in (the MacBook's own). The headset
-- turning on switches to it, docked or not; turning off, or docking and
-- undocking, picks External when docked, Built-in otherwise. Hyper+Y steps
-- through the setups available right now.
--
-- The dongle can't tell whether the headset is linked: it shows the same
-- devices either way. The headset is also paired with the Mac over
-- Bluetooth, though, and that link appearing is the "headset on" signal.
-- Audio still goes through the dongle whenever it's plugged in. Devices are
-- matched by a fragment of their name (or "Built-in" by transport).
local AUDIO = {
    headset = "OpenComm2",                -- its Bluetooth link: present = on
    dongle = "Loop120",                   -- its USB dongle
    dock = "DELL",                        -- the Dell's audio: present = docked
    deskMics = { "PodMic", "Insta360" },  -- first one present
}
local AUDIO_SETUPS = {
    { name = "Headset", icon = "headset", when = function(s) return s.headset end,
      output = { AUDIO.dongle, AUDIO.headset }, input = { AUDIO.dongle, AUDIO.headset } },
    { name = "External", icon = "speaker", when = function(s) return s.docked end,
      output = { AUDIO.dock }, input = AUDIO.deskMics },
    { name = "Built-in", icon = "laptop", when = function(s) return not s.docked end,
      output = { "Built-in" }, input = { "Built-in" } },
}

-- The first device of the kind ("input" / "output") matching a fragment,
-- trying the fragments in order
local function audioDevice(kind, fragments)
    local devices = kind == "input" and hs.audiodevice.allInputDevices()
        or hs.audiodevice.allOutputDevices()
    for _, fragment in ipairs(fragments) do
        for _, d in ipairs(devices) do
            if fragment == "Built-in" and d:transportType() == "Built-in"
               or d:name():find(fragment, 1, true) then
                return d
            end
        end
    end
end

local function audioState()
    return { headset = audioDevice("output", { AUDIO.headset }) ~= nil,
             docked = audioDevice("output", { AUDIO.dock }) ~= nil }
end

local function applyAudio(setup)
    local output = audioDevice("output", setup.output)
    if not output then return end
    output:setDefaultOutputDevice()
    output:setDefaultEffectDevice()
    local input = audioDevice("input", setup.input)
    if input then input:setDefaultInputDevice() end
    -- External with neither desk mic leaves the input where it was: say so
    -- rather than announce a setup that's only half there
    local half = not input and setup.input == AUDIO.deskMics
    notice(half and "warning" or setup.icon, setup.name .. (half and " \u{00B7} no desk mic" or ""))
    return output
end

-- The setup the system output belongs to now, read live
local function currentAudio()
    local out = hs.audiodevice.defaultOutputDevice()
    for i, setup in ipairs(AUDIO_SETUPS) do
        local d = audioDevice("output", setup.output)
        if out and d and d:uid() == out:uid() then return i end
    end
end

bindHyper("y", "Utilities", "audio-next", "Audio: next setup (headset, speakers, built-in)", function()
    local state, current = audioState(), currentAudio()
    -- Starting after the current setup, the next one available now
    for step = 1, #AUDIO_SETUPS do
        local i = ((current or 0) + step - 1) % #AUDIO_SETUPS + 1
        if i ~= current and AUDIO_SETUPS[i].when(state) then return applyAudio(AUDIO_SETUPS[i]) end
    end
    local setup = AUDIO_SETUPS[current]
    notice(setup.icon, setup.name .. " (the only setup now)")
end)

-- On External, the input follows the desk mics as they come and go: the
-- best one present (PodMic over the camera's), when the input now is a desk
-- mic, the built-in mic (where macOS falls back when one is unplugged) or
-- nothing. Another mic, picked by hand, stays. The output isn't touched.
local function followDeskMic()
    local setup = AUDIO_SETUPS[currentAudio() or 0]
    if not setup or setup.input ~= AUDIO.deskMics then return end
    local best, now = audioDevice("input", AUDIO.deskMics), hs.audiodevice.defaultInputDevice()
    if not best or (now and now:uid() == best:uid()) then return end
    local ours = not now or now:transportType() == "Built-in"
    for _, fragment in ipairs(AUDIO.deskMics) do
        if now and now:name():find(fragment, 1, true) then ours = true end
    end
    if not ours then return end
    best:setDefaultInputDevice()
    notice(setup.icon, setup.name .. " \u{00B7} " .. best:name())
end

-- Devices arrive one by one (docking adds the Dell, the dongle and the
-- camera; the headset adds an input and an output), so act once the list
-- has been still for 2 s. Only a change in headset or dock switches: the
-- dongle re-appearing after sleep leaves a setup picked with Hyper+Y alone.
-- This is the one remembered value, and only to tell what changed.
local audioLast = audioState()
local audioSettle
hs.audiodevice.watcher.setCallback(function(event)
    if event ~= "dev#" then return end
    if audioSettle then audioSettle:stop() end
    audioSettle = hs.timer.doAfter(2, function()
        local state = audioState()
        local changed = state.headset ~= audioLast.headset or state.docked ~= audioLast.docked
        local connected = state.headset and not audioLast.headset
        audioLast = state
        if not changed then return followDeskMic() end
        for _, setup in ipairs(AUDIO_SETUPS) do
            if setup.when(state) then
                local output = applyAudio(setup)
                -- The dongle's output comes up muted at volume 0 each time
                -- the headset links. Zoom unmutes it for itself, Google Meet
                -- doesn't: unmute it at full volume (the headset's own
                -- buttons turn it down from there). Only the dongle, and only
                -- in that state: over Bluetooth directly, 100 is the headset's
                -- real volume, and a level already set is someone's choice.
                if connected and output and output:name():find(AUDIO.dongle, 1, true)
                   and (output:outputMuted() or (output:outputVolume() or 0) == 0) then
                    output:setOutputMuted(false)
                    output:setOutputVolume(100)
                end
                return
            end
        end
    end)
end)
hs.audiodevice.watcher.start()

-- Studio: the living room and kitchen covers and lights (Shelly Gen4, local
-- HTTP RPC, no credentials), from the Model 100's Studio layer (Fn+Y locks
-- it; keyboardio-layers). Its keys send Ctrl+Option+Cmd + F13–F20, one
-- column per room: light, cover up, preset, cover down. The devices'
-- addresses stay out of this public repo, in STUDIO_FILE: one
-- "<role> <host>" per line, the roles being living-light, living-cover,
-- kitchen-light, kitchen-cover. Re-read per press, so edits apply at once.
local STUDIO_FILE = os.getenv("HOME") .. "/.config/studio/devices.local"
local STUDIO_PRESET = 15  -- cover position (0 closed, 100 open): the slats' gaps open
local STUDIO_MODS = { "cmd", "alt", "ctrl" }

local function studioHost(role)
    local f = io.open(STUDIO_FILE, "r")
    if not f then return nil end
    for line in f:lines() do
        local r, host = line:gsub("#.*", ""):match("^%s*(%S+)%s+(%S+)")
        if r == role then f:close() return host end
    end
    f:close()
end

-- One RPC call; `done` gets the decoded reply. A failure (away from home,
-- a device offline) alerts: nothing else would show it.
local function shelly(role, method, params, done)
    local host = studioHost(role)
    if not host then
        notice("warning", "Studio: no " .. role .. " in " .. STUDIO_FILE)
        return
    end
    local query = {}
    for k, v in pairs(params) do table.insert(query, k .. "=" .. tostring(v)) end
    table.sort(query)
    local url = "http://" .. host .. "/rpc/" .. method .. "?" .. table.concat(query, "&")
    hs.http.asyncGet(url, nil, function(status, body)
        if status ~= 200 then
            notice("warning", "Studio: " .. role .. " didn't answer")
        elseif done then
            -- hs.json.decode raises on a body that isn't JSON
            local ok, reply = pcall(hs.json.decode, body or "")
            done(ok and type(reply) == "table" and reply or {})
        end
    end)
end

-- Up / down: the cover heads that way, or stops if it's already moving
-- that way, so a second press stops it where it is. The preset stops a
-- cover moving either way (it can be heading for the preset from above or
-- below). Read live per press. A reply without one of the states below (an
-- empty body, a half-written reply, "calibrating") moves nothing: a cover
-- is physical, and not knowing which way it's going is no time to send it.
local COVER_STATES = { open = true, closed = true, opening = true, closing = true, stopped = true }
local function studioCover(role, method, params, stopWhen)
    shelly(role, "Cover.GetStatus", { id = 0 }, function(status)
        if not COVER_STATES[status.state] then
            notice("warning", "Studio: " .. role .. " gave no usable state ("
                .. tostring(status.state) .. "); nothing moved")
        elseif stopWhen[status.state] then
            shelly(role, "Cover.Stop", { id = 0 })
        else
            shelly(role, method, params)
        end
    end)
end

for i, room in ipairs({ "living", "kitchen" }) do
    local f = 13 + 4 * (i - 1)
    local light, cover = room .. "-light", room .. "-cover"
    hs.hotkey.bind(STUDIO_MODS, "f" .. f, function() shelly(light, "Switch.Toggle", { id = 0 }) end)
    hs.hotkey.bind(STUDIO_MODS, "f" .. f + 1, function()
        studioCover(cover, "Cover.Open", { id = 0 }, { opening = true })
    end)
    hs.hotkey.bind(STUDIO_MODS, "f" .. f + 2, function()
        studioCover(cover, "Cover.GoToPosition", { id = 0, pos = STUDIO_PRESET }, { opening = true, closing = true })
    end)
    hs.hotkey.bind(STUDIO_MODS, "f" .. f + 3, function()
        studioCover(cover, "Cover.Close", { id = 0 }, { closing = true })
    end)
end

-- Slack: park on your own DM, where nothing new arrives, so a channel left
-- open can't mark messages read as they come in. Hyper+N parks it now;
-- otherwise Slack parks itself once it has been in the background for
-- SLACK_PARK_AFTER and no Slack window is visible (hidden, minimized or
-- covered). A Slack window still in view, say beside Zoom, is left alone
-- and checked again after the same delay; coming back to Slack cancels it.
--
-- Parking presses the DM's sidebar entry through accessibility, which
-- doesn't bring Slack forward: a slack:// link would (Slack activates
-- itself on every link, `open -g` or not). The entry is found by its DOM
-- id, the DM's conversation id, so it survives renames. The ids stay out
-- of this public repo, in SLACK_DM_FILE: "team T…" and "dm D…" lines.
local SLACK_DM_FILE = os.getenv("HOME") .. "/.config/slack/self-dm.local"
local SLACK_PARK_AFTER = 120

local function slackIds()
    local f = io.open(SLACK_DM_FILE, "r")
    if not f then return nil end
    local ids = {}
    for line in f:lines() do
        local k, v = line:gsub("#.*", ""):match("^%s*(%S+)%s+(%S+)")
        if k then ids[k] = v end
    end
    f:close()
    if ids.team and ids.dm then return ids end
end

-- Electron builds its accessibility tree only when asked, and the first
-- walk after asking can still come back empty: ask early (when Slack goes
-- to the background), so it's there by the time parking needs it
local function slackAX(slack)
    local ax = hs.axuielement.applicationElement(slack)
    ax:setAttributeValue("AXManualAccessibility", true)
    return ax
end

-- The DM's sidebar entry, searched for in every Slack window (hidden ones
-- included): the row carries the DM id, its first child takes the press
local function slackDMEntry(slack, dm)
    for _, win in ipairs(slackAX(slack):attributeValue("AXWindows") or {}) do
        local found, seen = nil, 0
        local function walk(el, depth)
            if found or depth > 40 or seen > 20000 then return end
            seen = seen + 1
            if el:attributeValue("AXDOMIdentifier") == dm then found = el return end
            for _, child in ipairs(el:attributeValue("AXChildren") or {}) do walk(child, depth + 1) end
        end
        walk(win, 0)
        if found then return (found:attributeValue("AXChildren") or {})[1] end
    end
end

-- `orLink`: when the entry can't be pressed, open the DM's link instead,
-- which brings Slack forward. The automatic park never does: better to
-- skip a park than to pull Slack over a call.
local function parkSlack(orLink)
    local slack, ids = getApp("Slack"), slackIds()
    if not ids then
        if orLink then notice("warning", "Slack: no team / dm in " .. SLACK_DM_FILE) end
        return
    end
    local entry = slack and slackDMEntry(slack, ids.dm)
    if entry and entry:performAction("AXPress") then return end
    if orLink then hs.urlevent.openURL("slack://channel?team=" .. ids.team .. "&id=" .. ids.dm) end
end
bindHyper("n", "Utilities", "slack-park", "Slack: park on your own DM (focus stays)", function() parkSlack(true) end)

-- A Slack window is visible when it isn't minimized, its app isn't hidden,
-- and some of it isn't covered by the windows above it (sampled on a grid)
local function slackVisible(slack)
    if slack:isHidden() then return false end
    local above = {}
    for _, w in ipairs(hs.window.orderedWindows()) do
        if w:application() and w:application():bundleID() == BUNDLE_IDS.Slack then
            if w:isStandard() and not w:isMinimized() then
                local f = w:frame()
                for i = 1, 3 do
                    for j = 1, 3 do
                        local x, y = f.x + f.w * i / 4, f.y + f.h * j / 4
                        local covered = hs.fnutils.find(above, function(a)
                            return x >= a.x and x <= a.x + a.w and y >= a.y and y <= a.y + a.h
                        end)
                        if not covered then return true end
                    end
                end
            end
        else
            table.insert(above, w:frame())
        end
    end
    return false
end

local slackParkTimer
local function scheduleSlackPark()
    if slackParkTimer then slackParkTimer:stop() end
    slackParkTimer = hs.timer.doAfter(SLACK_PARK_AFTER, function()
        slackParkTimer = nil
        local slack = getApp("Slack")
        if not slack or slack:isFrontmost() then return end
        if slackVisible(slack) then return scheduleSlackPark() end
        parkSlack(false)
    end)
end
-- A global, so the watcher isn't garbage-collected
slackParkWatcher = hs.application.watcher.new(function(_, event, app)
    if not app or app:bundleID() ~= BUNDLE_IDS.Slack then return end
    if event == hs.application.watcher.activated then
        if slackParkTimer then slackParkTimer:stop() slackParkTimer = nil end
    elseif event == hs.application.watcher.deactivated then
        slackAX(app)
        scheduleSlackPark()
    end
end):start()

-- Quick-reply floats: summon / dismiss a messenger without touching the
-- current layout. It floats over the right third; pressing again hides it,
-- and macOS hands focus back to the app you were in. Nothing is remembered
-- between presses: whether the app is frontmost decides. On a cold start,
-- wait (up to 5 s) for its window before placing it.
--
-- Each app refuses to be narrower than a minimum (measured), wider than a
-- third of the MacBook screen (504 pt): asked for a third, it kept the
-- third's left edge and ran off the right. A fixed property of the app, not
-- window state, so constants rather than something read back. The float is
-- a third, flush right — or two thirds where the minimum won't fit a third.
local FLOAT_MIN_WIDTH = {
    Messages = 660,
    WhatsApp = 800,
}

local function placeFloat(win, minWidth)
    -- A third, or two thirds where the app can't fit in a third (both
    -- messengers on the MacBook): squeezed to its minimum, the fixed
    -- sidebars leave the conversation a narrow strip. Gapped like a tiled
    -- third, so it lines up with one.
    local third = gapped(win:screen(), hs.geometry.rect(2 / 3, 0, 1 / 3, 1))
    local share = minWidth > third.w and 2 / 3 or 1 / 3
    local frame = gapped(win:screen(), hs.geometry.rect(1 - share, 0, share, 1))
    setWinFrame(win, frame)
    -- Fallback if a minimum ever grows: apps widen themselves back only some
    -- time after a move, so watch for an overflow for 1.5 s and pin the
    -- right edge
    local edge = frame.x + frame.w
    local deadline = hs.timer.secondsSinceEpoch() + 1.5
    hs.timer.waitUntil(function()
        local f = win:frame()
        return f.x + f.w > edge + 1 or hs.timer.secondsSinceEpoch() > deadline
    end, function()
        local f = win:frame()
        if f.x + f.w > edge + 1 then
            f.x = edge - f.w
            win:setFrame(f)
        end
    end, 0.05)
end

local function toggleFloat(name)
    local app = getApp(name)
    if app and app:isFrontmost() then
        app:hide()
        return
    end
    local function window()
        local running = getApp(name)
        return running and running:mainWindow()
    end
    local minWidth = FLOAT_MIN_WIDTH[name] or 0
    -- Running (hidden or behind): unhide and place in the same tick, so it
    -- doesn't show at its old spot first
    if app then
        app:unhide()
        local win = window()
        if win then
            placeFloat(win, minWidth)
            win:focus()
            return
        end
    end
    -- Cold start: wait (up to 5 s) for its window
    launchApp(name)
    local deadline, press = hs.timer.secondsSinceEpoch() + 5, keyPresses
    hs.timer.waitUntil(function()
        return window() or hs.timer.secondsSinceEpoch() > deadline
    end, function()
        local win = window()
        if win and keyPresses == press then placeFloat(win, minWidth) end
    end, 0.05)
end
local function toggleMessages() toggleFloat("Messages") end
bindHyper("t", "Messages", "messages", "Show / hide Messages", toggleMessages)
appHyperKeys["Messages"] = "t"
bindHyper("8", "Messages", "whatsapp", "Show / hide WhatsApp", function() toggleFloat("WhatsApp") end)
appHyperKeys["WhatsApp"] = "8"
bindPlain("f19", "Prog", "Messages", "messages-prog", "Show / hide Messages (Model 100 Prog key → F19)", toggleMessages)

-- No reload key: saving a .lua file reloads (below), so Hyper+R is free for
-- something used daily. Without an edit: `(hs -c 'hs.reload()' &)`.

-- Auto-reload when a .lua file in this directory is saved. Kept in a global so the watcher isn't garbage-collected.
configWatcher = hs.pathwatcher.new(configDir, function(paths)
    for _, path in ipairs(paths) do
        if path:match("%.lua$") then
            hs.reload()
            return
        end
    end
end):start()

-- Cheatsheet: hold Hyper alone for a moment to list every Hyper binding;
-- release it or press any key to hide. Hammerspoon bindings come from the
-- bindHyper registry, Karabiner remaps from karabiner.json's rule descriptions
-- (any rule written "[App: ]Hyper+<keys> → <action>"), so nothing is listed by
-- hand.
local keyLabels = { tab = "Tab", left = "←", right = "→", up = "↑", down = "↓", space = "Space", ["return"] = "Return" }

-- The selected Karabiner profile's rules ({} if the file or any level is
-- missing), so a second profile or a hand-edit can't break the overlay or PDF
local function karabinerRules()
    local config = hs.json.read(configDir .. "/../karabiner/karabiner.json")
    local profiles = config and config.profiles or {}
    local profile = profiles[1]
    for _, p in ipairs(profiles) do
        if p.selected then profile = p end
    end
    return profile and profile.complex_modifications and profile.complex_modifications.rules or {}
end

local function karabinerEntries()
    local entries = {}
    for _, rule in ipairs(karabinerRules()) do
        local description = rule.description or ""
        local app, keys, action = description:match("^(.-)Hyper%+(%S+) → (.-)%s*%b()$")
        if not keys then
            app, keys, action = description:match("^(.-)Hyper%+(%S+) → (.+)$")
        end
        if keys then
            app = app:gsub(":%s*$", "")
            table.insert(entries, {
                key = keys,
                desc = action:gsub("^%l", string.upper) .. (app ~= "" and " (" .. app .. ")" or ""),
            })
        end
    end
    return entries
end

-- The cheatsheet as data: Hammerspoon sections in bind order, then the
-- Karabiner remaps. Both the overlay and the printable PDF (the
-- hyper-cheatsheet script) render this, so they always list the same bindings.
local function cheatsheetSections()
    local sections, byName = {}, {}
    local function label(key) return keyLabels[key] or key:upper() end
    for _, e in ipairs(cheatsheet) do
        if not byName[e.section] then
            byName[e.section] = { name = e.section, note = sectionNotes[e.section], entries = {} }
            table.insert(sections, byName[e.section])
        end
        table.insert(byName[e.section].entries, { key = e.label or label(e.key), desc = e.desc, id = e.id })
    end
    local remaps = karabinerEntries()
    if #remaps > 0 then
        local karabiner = { name = "Karabiner", entries = {} }
        for _, e in ipairs(remaps) do
            table.insert(karabiner.entries, { key = label(e.key), desc = e.desc })
        end
        table.insert(sections, karabiner)
    end
    return sections
end

-- Used by the hyper-cheatsheet script: writes the sections, plus the CapsLock
-- rule's description, as JSON to `path`. Global so `hs -c` can call it.
function hyperCheatsheetExport(path)
    local caps
    for _, rule in ipairs(karabinerRules()) do
        if (rule.description or ""):match("^CapsLock") then caps = rule.description end
    end
    return hs.json.write({ sections = cheatsheetSections(), caps = caps }, path, false, true)
end

-- Sections ({ name, note, entries = {{ key, desc }} }) as Catppuccin styled
-- text with `footer` dimmed at the end; what the
-- cheatsheet and the launcher fall back to when their page isn't there
local function overlayText(sections, footer)
    local font = { name = "Maple Mono NF", size = 15 }
    local mocha = {
        text = { hex = "#cdd6f4" }, key = { hex = "#cba6f7" },
        section = { hex = "#89b4fa" }, dim = { hex = "#9399b2" },  -- Overlay2: Overlay1 was 4.4:1 on Base
    }
    local out = hs.styledtext.new("")
    local function add(str, color)
        out = out .. hs.styledtext.new(str, { font = font, color = color })
    end
    -- Three columns: key, description, and a dimmed hint — the entry's `hint`,
    -- else a trailing "(…)" split off the description. Widths come from the
    -- widest cell across all sections, counted in characters, not bytes ("←"
    -- is three bytes in UTF-8); the font is monospaced.
    local rows, keyW, descW = {}, 0, 0
    for _, section in ipairs(sections) do
        for _, e in ipairs(section.entries) do
            local desc, hint = e.desc, e.hint
            if not hint then
                local main, paren = desc:match("^(.-)%s+(%b())$")
                if main then desc, hint = main, paren end
            end
            rows[e] = { desc = desc, hint = hint }
            keyW = math.max(keyW, utf8.len(e.key))
            if hint then descW = math.max(descW, utf8.len(desc)) end
        end
    end
    local function pad(str, width) return str .. string.rep(" ", width - utf8.len(str)) end
    for i, section in ipairs(sections) do
        add(section.name, mocha.section)
        add((section.note and "  · " .. section.note or "") .. "\n", mocha.dim)
        for _, e in ipairs(section.entries) do
            local row = rows[e]
            add("  " .. pad(e.key, keyW + 3), mocha.key)
            if row.hint then
                add(pad(row.desc, descW + 3), mocha.text)
                add(row.hint .. "\n", mocha.dim)
            else
                add(row.desc .. "\n", mocha.text)
            end
        end
        if footer ~= "" or i < #sections then add("\n", mocha.text) end
    end
    add(footer, mocha.dim)
    return out
end

-- An overlay of `texts` side by side, one column each, centered on the main
-- screen; not shown yet
local function overlayCanvas(texts)
    local pad, gap = 28, 48
    local sizes, w, h = {}, 2 * pad - gap, 0
    for i, text in ipairs(texts) do
        sizes[i] = hs.drawing.getTextDrawingSize(text)
        w, h = w + sizes[i].w + gap, math.max(h, sizes[i].h)
    end
    h = h + 2 * pad
    local f = hs.screen.mainScreen():frame()
    local canvas = hs.canvas.new({ x = f.x + (f.w - w) / 2, y = f.y + (f.h - h) / 2, w = w, h = h })
    canvas:appendElements({
        type = "rectangle", action = "strokeAndFill",
        fillColor = { hex = "#1e1e2e", alpha = 0.97 },
        strokeColor = { hex = "#cba6f7" }, strokeWidth = 2,
        roundedRectRadii = { xRadius = 12, yRadius = 12 },
    })
    local x = pad
    for i, text in ipairs(texts) do
        canvas:appendElements({ type = "text", text = text, frame = { x = x, y = pad, w = sizes[i].w + 4, h = sizes[i].h } })
        x = x + sizes[i].w + gap
    end
    return canvas
end

-- The cheatsheet in as few columns as fit the main screen's height (one on
-- the 5K, more on the MacBook). Sections stay whole and in order; each column
-- takes sections until it reaches the line budget, raised until the sections
-- fit in that many columns, so the columns come out about even.
local function cheatsheetColumns(sections, footer)
    local maxH = hs.screen.mainScreen():frame().h - 2 * 28 - 40
    local lines, total = {}, 0
    for i, section in ipairs(sections) do
        lines[i] = #section.entries + 2
        total = total + lines[i]
    end
    local columns
    for n = 1, #sections do
        local limit = math.ceil(total / n)
        repeat
            columns = { {} }
            local used = 0
            for i, section in ipairs(sections) do
                if used > 0 and used + lines[i] > limit then
                    table.insert(columns, {}); used = 0
                end
                table.insert(columns[#columns], section)
                used = used + lines[i]
            end
            limit = limit + 1
        until #columns <= n
        local texts, fits = {}, true
        for i, column in ipairs(columns) do
            texts[i] = overlayText(column, i == #columns and footer or "")
            fits = fits and hs.drawing.getTextDrawingSize(texts[i]).h <= maxH
        end
        if fits or n == #sections then return texts end
    end
end

-- The overlay is a web page (cheatsheet-panel.html); the text columns above
-- stand in while it isn't there. Global, for the tests and `hs -c`.
cheatsheetPanel = webPanel("cheatsheet-panel.html")

-- Used by `hyper-cheatsheet --readme`: renders the overlay to a PNG for the
-- README, half a second after returning. A picture of that one window, not of
-- the screen, so nothing else can end up in the image.
function hyperCheatsheetImage(path)
    if not cheatsheetPanel.ready then return false end
    cheatsheetPanel.render({ sections = cheatsheetSections() }, function(size)
        cheatsheetPanel.place(size.w, size.h)
        cheatsheetPanel.timer = hs.timer.doAfter(0.5, function()
            local image = hs.window.snapshotForID(cheatsheetPanel.view:hswindow():id())
            cheatsheetPanel.view:hide()
            image:saveToFile(path)
        end)
    end)
    return true
end

local sheet  -- this hold's overlay: { page = true } or { text = canvas } once it's up
local function showCheatsheet()
    local hold = {}
    sheet = hold
    local function showText()
        if sheet ~= hold or hold.page then return end
        hold.text = overlayCanvas(cheatsheetColumns(cheatsheetSections(), "Release Hyper to close"))
        hold.text:level(hs.canvas.windowLevels.overlay):show()
    end
    if not cheatsheetPanel.ready then
        cheatsheetPanel.load()
        return showText()
    end
    cheatsheetPanel.render({ sections = cheatsheetSections() }, function(size)
        if sheet ~= hold or hold.text then return end
        hold.page = true
        cheatsheetPanel.place(size.w, size.h)
    end)
    hold.timer = hs.timer.doAfter(0.3, showText)  -- no answer: don't leave the hold empty
end

local function hideCheatsheet()
    if not sheet then return end
    if sheet.page then cheatsheetPanel.view:hide() end
    if sheet.text then sheet.text:delete() end
    sheet = nil
end

-- Show after Hyper (all four modifiers, nothing else) has been held 1.2 s with
-- no key pressed, so normal chords never flash it. Globals so neither the tap
-- nor the timer is garbage-collected.
local types = hs.eventtap.event.types
cheatsheetTimer = nil
cheatsheetTap = hs.eventtap.new({ types.flagsChanged, types.keyDown }, function(e)
    local m = e:getFlags()
    local hyperOnly = m.cmd and m.alt and m.ctrl and m.shift
    if e:getType() == types.keyDown or not hyperOnly then
        if cheatsheetTimer then cheatsheetTimer:stop(); cheatsheetTimer = nil end
        hideCheatsheet()
    elseif not cheatsheetTimer and not sheet then
        cheatsheetTimer = hs.timer.doAfter(1.2, function()
            cheatsheetTimer = nil
            showCheatsheet()
        end)
    end
    return false
end):start()

-- Screen-share guard: when a Zoom share starts, hide the apps that shouldn't
-- be on a shared screen — messengers and the personal browser. Zoom opens a
-- window titled "zoom share toolbar window" only while you share (observed
-- live; also a "zoom share statusbar window"), destroyed on stop and created
-- afresh on each share, so its appearance is the trigger. Checked every
-- 0.5 s: hs.window.filter caught only the first share's window — Zoom's
-- floating windows don't reliably send the AX notifications it relies on.
-- Nothing is restored afterwards: they stay hidden until summoned (Hyper+4,
-- Hyper+T, the launcher), so a second share can't re-expose them. Silent on
-- purpose: an alert would land on the very screen being shared.
-- Banners are macOS's job: with "Allow notifications when mirroring or sharing
-- the display" off (the default), it suppresses them during a Zoom share.
local SHARE_HIDE = { "Slack", "Messages", "WhatsApp", "Signal", "Dia" }

local function hideForShare()
    local hidden = {}
    for _, name in ipairs(SHARE_HIDE) do
        local app = getApp(name)
        if app and not app:isHidden() then
            app:hide()
            table.insert(hidden, name)
        end
    end
    -- Some apps ignore the hide request (Dia does: hide() and stays put).
    -- Their own "Hide <App>" menu item — what Cmd+H does — works, so use it
    -- for anything still visible a moment later.
    after(0.3, function()
        for _, name in ipairs(hidden) do
            local app = getApp(name)
            if app and not app:isHidden() then app:selectMenuItem("Hide " .. name) end
        end
    end)
end

-- What Zoom is sharing: nil, "screen" or "window". Read through AX with a
-- short timeout rather than allWindows(): this runs every 0.5 s on
-- Hammerspoon's main thread, and a hung Zoom would otherwise hold it for the
-- default AX timeout each tick — every hotkey frozen. While Zoom isn't
-- running the check is just a bundle-ID lookup (~1 ms with it up).
-- A share always opens "zoom share toolbar window"; its "Annotation - Zoom"
-- window covers exactly what's shared (observed live): the whole screen,
-- menu bar included, for a screen share; the window's own frame for a window
-- share. No annotation window found → assume the screen, the safe side.
local function zoomShare()
    local zoom = getApp("zoom.us")
    if not zoom then return nil end
    local ax = hs.axuielement.applicationElement(zoom)
    ax:setTimeout(0.25)
    local ok, windows = pcall(function() return ax:attributeValue("AXWindows") end)
    local sharing, annotation = false, nil
    for _, w in ipairs(ok and windows or {}) do
        local title = w:attributeValue("AXTitle")
        if title == "zoom share toolbar window" then sharing = true end
        if title == "Annotation - Zoom" then
            local pos, size = w:attributeValue("AXPosition"), w:attributeValue("AXSize")
            if pos and size then annotation = hs.geometry.rect(pos.x, pos.y, size.w, size.h) end
        end
    end
    if not sharing then return nil end
    if not annotation then return "screen" end
    for _, screen in ipairs(hs.screen.allScreens()) do
        local f = screen:fullFrame()
        if math.abs(f.x - annotation.x) < 2 and math.abs(f.y - annotation.y) < 2
            and math.abs(f.w - annotation.w) < 2 and math.abs(f.h - annotation.h) < 2 then
            return "screen"
        end
    end
    return "window"
end

-- Only the off → on edge hides; `wasScreenShare` is re-derived from Zoom's
-- live windows every tick. Global so the timer isn't garbage-collected.
-- A window share shows viewers that one window only — hiding the other apps
-- protects nothing, and hid the very app being shared (a Dia window) — so
-- only a screen share hides. A share that changes from window to screen
-- (Zoom's "Share" again) counts as starting.
local wasScreenShare = zoomShare() == "screen"
shareGuard = hs.timer.doEvery(0.5, function()
    local screenShare = zoomShare() == "screen"
    if screenShare and not wasScreenShare then hideForShare() end
    wasScreenShare = screenShare
end)

-- Global so `hs -c` can show what the guard sees right now
function zoomShareKind() return zoomShare() or "none" end

-- Hyper+Space = launcher: a panel of one-key shortcuts for apps without a
-- Hyper key of their own, plus the ones with (hinted), so it's a complete map.
-- Press the key with no modifiers and the app comes forward as with Hyper+1–7;
-- if it's already in front, it hides instead.
-- Escape, any other key, Hyper+Space again or 3 s of nothing closes it. Keys
-- go through an eventtap that runs only while the panel is up and swallows
-- them, so they never reach the app underneath or clash with its shortcuts.
-- Matched by physical key code, like bindHyper, so they survive the Czech
-- layout. Everything else stays with Spotlight.
-- Panel order: apps with a Hyper key (in Hyper order), the rest
-- alphabetically, System Settings last.
local launcherApps = {
    { "g", "Ghostty" },
    { "d", "Dia" },
    { "h", "Google Chrome", "Chrome" },
    { "s", "Slack" },
    { "n", "Notion" },
    { "z", "zoom.us", "Zoom" },
    { "c", "Claude" },
    { "t", "Messages" },
    { "w", "WhatsApp" },
    { "1", "1Password" },
    { "f", "Finder" },
    { "m", "Music" },
    { "v", "Visual Studio Code", "VS Code" },
    { ",", "System Settings" },
}
local launcherActions = {
    -- The same float-over-the-right-third as Hyper+T and Hyper+8
    Messages = toggleMessages,
    WhatsApp = function() toggleFloat("WhatsApp") end,
    -- With no Finder window open, its "main window" is the Desktop: open one
    Finder = function()
        local win = bestWindow("Finder")
        if win and win:isStandard() then focusApp("Finder") else openers.Finder() end
    end,
}

-- Shift+key puts the app beside the front window instead (placeBeside) — a
-- tiled half even for Messages, whose plain key floats it
-- launcherPicks: key code → what the usage log records for it (see logUsage);
-- the ID goes by app, not key, and Shift+key is an action of its own
local launcherByCode, launcherEntries, launcherBeside, launcherPicks = {}, {}, {}, {}
for _, app in ipairs(launcherApps) do
    local key, name = app[1], app[2]
    local id = "launcher-" .. name:lower():gsub(" ", "-")
    launcherPicks[ansiKeys[key]] = { key = key:upper(), desc = "Launcher: " .. (app[3] or name), id = id,
        besideDesc = "Launcher: " .. (app[3] or name) .. " beside", besideId = id .. "-beside" }
    -- An app already in front hides instead, so the same key summons and
    -- dismisses it (Messages' toggle does this itself)
    local action = launcherActions[name] or function() focusApp(name) end
    launcherByCode[ansiKeys[key]] = function()
        local running = getApp(name)
        if running and running:isFrontmost() then running:hide() else action() end
    end
    -- With no front window to go beside, Shift+key does what the key does.
    -- Standard windows only: after a click on the desktop, the focused
    -- "window" is Finder's desktop (an AXScrollArea), nothing to tile against.
    launcherBeside[ansiKeys[key]] = function()
        local anchor = hs.window.focusedWindow()
        -- In front is the app itself (a second Chrome window): beside the
        -- window below it instead
        local app = getApp(name)
        if anchor and app and anchor:application():pid() == app:pid() then anchor = windowBelow(anchor) end
        local win = bestWindow(name)
        -- Already beside it and in view: maximize, so a mistaken Shift+key is
        -- one more press from undone. Beside but covered (Notion raised over
        -- Slack's half) is the case "beside" is for: bring it up there.
        if anchor and anchor:isStandard() and besideEachOther(win, anchor) and not isCovered(win) then
            win:focus()
            moveWin(win, hs.geometry.rect(0, 0, 1, 1))
        elseif anchor and anchor:isStandard() then
            placeBeside(name, anchor)
        else
            launcherByCode[ansiKeys[key]]()
        end
    end
    local hyperKey = appHyperKeys[name]
    table.insert(launcherEntries, {
        key = key:upper(),
        desc = app[3] or name,
        hint = hyperKey and "Hyper+" .. hyperKey:upper(),
    })
end

-- Commands: a key that does something rather than bring an app forward;
-- Shift+key does the same, as there's nothing to put beside
local launcherCommands = {
    -- The screen-share guard's hiding, ahead of time: for a share the guard
    -- doesn't act on (a window share, Teams, a recording), or so nothing is on
    -- screen in the half second before it notices
    { "p", "launcher-prepare-share", "Prepare to share (hide messengers, Dia)", hideForShare },
}
for _, cmd in ipairs(launcherCommands) do
    local key, id, desc, fn = cmd[1], cmd[2], cmd[3], cmd[4]
    assert(not launcherByCode[ansiKeys[key]], "launcher key " .. key .. " is taken")
    launcherByCode[ansiKeys[key]], launcherBeside[ansiKeys[key]] = fn, fn
    launcherPicks[ansiKeys[key]] = { key = key:upper(), desc = "Launcher: " .. desc, id = id }
    table.insert(launcherEntries, { key = key:upper(), desc = desc })
end

-- The panel is a web page (launcher-panel.html, designed by Astra). Icons go
-- to it once, when it has loaded; each press sends just what's running and in
-- front. Global, for the tests and `hs -c`.
launcher = webPanel("launcher-panel.html", function(view)
    local icons = {}
    for _, app in ipairs(launcherApps) do
        local img = hs.image.imageFromAppBundle(BUNDLE_IDS[app[2]])
        icons[app[3] or app[2]] = img and img:setSize({ w = 96, h = 96 }, true):encodeAsURLString()
    end
    view:evaluateJavaScript("setIcons(" .. hs.json.encode(icons) .. ")")
end)

function launcher.data()
    local apps, commands = {}, {}
    for _, app in ipairs(launcherApps) do
        local running, hyperKey = getApp(app[2]), appHyperKeys[app[2]]
        table.insert(apps, { key = app[1]:upper(), name = app[3] or app[2], hyper = hyperKey and hyperKey:upper(),
                             running = running ~= nil, front = running ~= nil and running:isFrontmost() })
    end
    for _, cmd in ipairs(launcherCommands) do
        table.insert(commands, { key = cmd[1]:upper(), name = (cmd[3]:gsub("%s*%b()$", "")) })
    end
    return { apps = apps, commands = commands }
end

-- Unread mail on the browsers' tiles, a moment after the panel shows: private
-- in Dia, work in Chrome. Asked for on each opening, never in the background.
launcher.unread = dofile(configDir .. "/unread.lua")
function launcher.showUnread()
    for _, app in ipairs(launcherApps) do
        local name = app[2]
        if (name == "Dia" or name == "Google Chrome") and getApp(name) then
            launcher.unread(BUNDLE_IDS[name], function(count)
                if not count or not launcher.view:isVisible() then return end
                launcher.view:evaluateJavaScript(string.format("setUnread(%q, %d)", app[3] or name, count))
            end)
        end
    end
end

local launcherPanel, launcherTimer  -- the panel that's up: the page or the text one
local function closeLauncher()
    if launcherTimer then launcherTimer:stop(); launcherTimer = nil end
    launcherTap:stop()
    if launcherPanel == launcher.view then launcherPanel:hide() elseif launcherPanel then launcherPanel:delete() end
    launcherPanel = nil
end
-- Global so it isn't garbage-collected. Hyper+Space itself never reaches it:
-- hotkeys are dispatched before event taps see the key.
launcherTap = hs.eventtap.new({ types.keyDown }, function(e)
    local m = e:getFlags()
    local action = not (m.cmd or m.alt or m.ctrl)
        and (m.shift and launcherBeside or launcherByCode)[e:getKeyCode()]
    closeLauncher()
    if action then
        local pick = launcherPicks[e:getKeyCode()]
        if m.shift and pick.besideId then
            logUsage("Hyper+Space Shift+" .. pick.key, pick.besideDesc, pick.besideId)
        else
            logUsage("Hyper+Space " .. (m.shift and "Shift+" or "") .. pick.key, pick.desc, pick.id)
        end
        action()
    end
    return true
end)

bindHyper("space", "Launcher", "launcher", "App launcher: then one key (panel lists them)", function()
    if launcherPanel then closeLauncher(); return end
    if launcher.ready then
        launcher.render(launcher.data())
        launcher.place(890, 326)  -- the panel's size in the page's CSS
        launcherPanel = launcher.view
        launcher.showUnread()
    else
        launcher.load()
        launcherPanel = overlayCanvas({ overlayText(
            { { name = "Launcher", entries = launcherEntries } }, "Shift+key: beside this window · Esc or any other key to close") })
        launcherPanel:level(hs.canvas.windowLevels.overlay):show()
    end
    launcherTap:start()
    launcherTimer = hs.timer.doAfter(3, closeLauncher)
end)

-- URL router. Hammerspoon is the default browser and sends each link opened
-- from another app (Slack, Notion, Zoom, mail, the terminal) to a browser:
-- hosts on the machine-local work list open in Chrome's Work profile, the rest
-- in Dia. The list stays out of this public repo; without it everything goes
-- to Dia. A line with a dot matches that domain and its subdomains, a word
-- without one any host containing it, and either followed by /path only URLs
-- under that path. Re-read per link, so edits apply at once.
local WORK_DOMAINS_FILE = os.getenv("HOME") .. "/.config/url-router/work.local"
-- Chrome's folder for the Work profile ("Default" here: chrome://version shows it)
local CHROME_WORK_PROFILE = "Default"
local CHROME_BINARY = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

-- A rule with a slash also needs the path to start with what follows the
-- host: `slack.com/openid/` is Slack's sign-in redirect, which Slack puts in
-- front of links into apps that sign in through it (Jira) — the destination
-- isn't in the URL, so the redirect itself has to count as work.
local function isWorkURL(host, path)
    local f = io.open(WORK_DOMAINS_FILE, "r")
    if not f or not host then return false end
    host, path = host:lower(), (path or "/"):lower()
    for line in f:lines() do
        local rule = line:gsub("#.*", ""):match("^%s*(.-)%s*$"):lower()
        if rule ~= "" then
            local domain, prefix = rule:match("^([^/]+)(/.*)$")
            domain = domain or rule
            local hit
            if domain:find("%.") then
                hit = host == domain or host:sub(-#domain - 1) == "." .. domain
            else
                hit = host:find(domain, 1, true) ~= nil
            end
            if hit and prefix then hit = path:sub(1, #prefix) == prefix end
            if hit then f:close() return true end
        end
    end
    f:close()
    return false
end

-- A Zoom meeting link (…zoom.us/j/<id>, webinars /w/<id>) as the zoommtg://
-- link the Zoom app joins from directly: no browser tab left behind on its
-- "launching meeting" page. The host stays, so a company's SSO domain still
-- applies. Other Zoom pages (settings, recordings) stay in the browser.
local function zoomJoinURL(url)
    local parts = hs.http.urlParts(url)
    local host = (parts.host or ""):lower()
    if not (host == "zoom.us" or host:sub(-8) == ".zoom.us") then return nil end
    local id = (parts.path or ""):match("^/[jw]/(%d+)")
    if not id then return nil end
    local pwd = (parts.query or ""):match("pwd=([^&]+)")
    return "zoommtg://" .. host .. "/join?action=join&confno=" .. id .. (pwd and "&pwd=" .. pwd or "")
end

-- Where a link goes: Zoom meetings to Zoom, the work list to Chrome's Work
-- profile, the rest to Dia. Holding Option while clicking swaps the two
-- browsers — for a host both accounts use, without editing the list.
local function routeURL(url, host, option)
    local zoom = zoomJoinURL(url)
    if zoom then return "zoom", zoom end
    local work = isWorkURL(host, hs.http.urlParts(url).path)
    if option then work = not work end
    return work and "chrome" or "dia", url
end

-- Global so `hs -c` can check where a URL would go without opening it
function urlRouterTarget(url, option)
    local target, rewritten = routeURL(url, hs.http.urlParts(url).host, option)
    local names = { zoom = "Zoom", chrome = "Chrome (Work)", dia = "Dia" }
    return names[target] .. (rewritten ~= url and " " .. rewritten or "")
end

local function openInChromeWork(url)
    local profile = "--profile-directory=" .. CHROME_WORK_PROFILE
    if getApp("Google Chrome") then
        -- Running: the binary hands the URL to the open Chrome and exits.
        -- (`open --args` would be ignored by a running app.)
        hs.task.new(CHROME_BINARY, nil, { profile, url }):start()
    else
        hs.task.new("/usr/bin/open", nil, { "-b", BUNDLE_IDS["Google Chrome"], "--args", profile, url }):start()
    end
end

hs.urlevent.httpCallback = function(_, host, _, url)
    local target, link = routeURL(url, host, hs.eventtap.checkKeyboardModifiers().alt)
    if target == "zoom" then
        hs.urlevent.openURLWithBundle(link, BUNDLE_IDS["zoom.us"])
    elseif target == "chrome" then
        openInChromeWork(link)
    else
        hs.urlevent.openURLWithBundle(link, BUNDLE_IDS["Dia"])
    end
end

-- Black menu bar. macOS 26's menu bar is transparent, so a bright wallpaper
-- shows through it (and frames the MacBook's notch). Instead of an app, draw a
-- black band, exactly the menu bar's height, into a copy of the wallpaper and
-- set that copy — on the built-in display the notch disappears into it. Black
-- there, Catppuccin Crust on other displays (see bandColor).
--   * The original wallpaper is never touched; copies live in a cache folder.
--     Its path is kept in hs.settings so the band can be redrawn for another
--     display or size.
--   * Drawn at the screen's pixel size with "fill" scaling, like macOS's own
--     "Fill Screen", so the result lines up exactly.
--   * Event-driven, no polling: re-checked on load, on display changes
--     (resolution, switching screens), on wake, and when the wallpaper changes —
--     macOS records each choice in its wallpaper store, which is watched. Our
--     own wallpaper change fires that too; the check then finds nothing to do.
local BAND_DIR = os.getenv("HOME") .. "/Library/Caches/dotfiles-menubar-band"
-- Pure black where it hides the notch (the built-in display); Catppuccin Crust
-- elsewhere, the same near-black as the wallpaper's darkest parts and Ghostty
local function bandColor(screen)
    return screen:name():match("^Built%-in") and "000000" or "11111b"
end
local BAND_SOURCE_KEY = "menubarBand.source"

local function bandWallpaper(screen)
    local url = screen:desktopImageURL()
    local current = url and hs.http.urlParts(url).path
    if not current then return end
    -- A path in our cache means the band is already ours, so the original is
    -- the remembered one; anything else is a wallpaper the user picked
    local ours = current:sub(1, #BAND_DIR) == BAND_DIR
    local source = ours and hs.settings.get(BAND_SOURCE_KEY) or current
    if not ours then hs.settings.set(BAND_SOURCE_KEY, source) end
    local full, scale = screen:fullFrame(), screen:currentMode().scale
    -- Wallpapers named <name>-<w>x<h>.<ext> (e.g. from the `wallpaper` script)
    -- may have a sibling rendered for this screen's exact size: prefer it, so
    -- nothing is cropped
    if source then
        local stem, ext = source:match("^(.*)%-%d+x%d+%.(%w+)$")
        local sibling = stem and string.format("%s-%dx%d.%s", stem, math.floor(full.w * scale), math.floor(full.h * scale), ext)
        if sibling and hs.fs.attributes(sibling) then source = sibling end
    end
    if not source or not hs.fs.attributes(source) then return end

    local band = screen:frame().y - full.y  -- the menu bar's height on this screen
    if band <= 0 then return end            -- menu bar hidden: nothing to cover
    -- Copies are named after the wallpaper *family* — the sibling's size
    -- suffix stripped — so the cleanup below keeps every display's copy of the
    -- current wallpaper. Named after the sibling, drawing the Dell's band
    -- deleted the MacBook's, and macOS fell back to its default (blue) wallpaper.
    local base = source:match("([^/]+)%.%w+$") or "wallpaper"
    local prefix = base:gsub("%-%d+x%d+$", "") .. "-"
    local color = bandColor(screen)
    -- The source's modification time is in the name, so a regenerated
    -- wallpaper (the `wallpaper` script rewrites the same file) gets a new
    -- copy, and a new URL macOS actually reloads; an unchanged name kept the
    -- old copy forever
    local display = string.format("%dx%d-%d-%s-",
        math.floor(full.w * scale), math.floor(full.h * scale), math.floor(band * scale), color)
    local name = string.format("%s%s%d.jpg", prefix, display, hs.fs.attributes(source, "modification") or 0)
    local target = BAND_DIR .. "/" .. name
    -- Already set — but only if the file is still there; a deleted copy is redrawn
    if current == target and hs.fs.attributes(target) then return end

    if not hs.fs.attributes(target) then
        -- Decoded only now: on wake and display changes the copy usually exists
        local image = hs.image.imageFromPath(source)
        if not image then return end
        hs.fs.mkdir(BAND_DIR)
        -- Fill: scale the image to cover the screen, centered, cropping overflow
        local size = image:size()
        local s = math.max(full.w / size.w, full.h / size.h)
        local w, h = size.w * s, size.h * s
        local canvas = hs.canvas.new({ x = 0, y = 0, w = full.w, h = full.h })
        canvas:appendElements(
            { type = "image", image = image, imageScaling = "scaleToFit",
              frame = { x = (full.w - w) / 2, y = (full.h - h) / 2, w = w, h = h } },
            { type = "rectangle", action = "fill", fillColor = { hex = "#" .. color },
              frame = { x = 0, y = 0, w = full.w, h = band } }
        )
        canvas:imageFromCanvas():saveToFile(target, false, "JPEG")
        canvas:delete()
        -- Keep the folder small: drop copies made from an older wallpaper,
        -- and this display's copies of an older version of this one (other
        -- displays' copies stay: each display shows its own)
        local mine = prefix .. display
        for file in hs.fs.dir(BAND_DIR) do
            if file:match("%.jpg$") and (file:sub(1, #prefix) ~= prefix
                or (file:sub(1, #mine) == mine and file ~= name)) then
                os.remove(BAND_DIR .. "/" .. file)
            end
        end
    end
    screen:desktopImageURL("file://" .. target)
end

local function bandAllScreens()
    for _, screen in ipairs(hs.screen.allScreens()) do bandWallpaper(screen) end
end
bandAllScreens()
-- Globals so the watchers and timer aren't garbage-collected
bandScreenWatcher = hs.screen.watcher.new(function() after(1, bandAllScreens) end):start()
bandWakeWatcher = hs.caffeinate.watcher.new(function(event)
    if event == hs.caffeinate.watcher.screensDidWake then after(2, bandAllScreens) end
end):start()
bandWallpaperWatcher = hs.pathwatcher.new(
    os.getenv("HOME") .. "/Library/Application Support/com.apple.wallpaper/Store",
    function() after(1, bandAllScreens) end  -- let the store finish writing
):start()

-- Karabiner stops grabbing the keyboard at sleep and only starts again a few
-- seconds after wake, so a CapsLock press in that gap (a Hyper chord the moment
-- the lid opens) reaches macOS as a real Caps Lock. Nothing here ever wants it
-- on, so clear it at unlock, once Karabiner is grabbing again.
capsLockUnlockWatcher = hs.caffeinate.watcher.new(function(event)
    if event == hs.caffeinate.watcher.screensDidUnlock then
        after(1, function() hs.hid.capslock.set(false) end)
    end
end):start()

-- The focused-window border goes transparent while Mission Control is open.
-- borders is patched onto layer 1 (Formula/borders.rb), and Mission Control
-- only gathers layer-0 windows, so the border stayed where the window had
-- been, full size, over the shrunken grid.
--
-- macOS 27 posts none of the Dock's Exposé notifications
-- (AXExposeShowAllWindows…) and leaves its accessibility tree as it was. What
-- does show is a full-screen Dock window on layer 20, there only while
-- Mission Control is open. Reading the window list takes ~6 ms, too much to
-- poll all the time, so the Dock's AXSelectedChildrenChanged — posted ~0.1 s
-- before that window appears and again before it goes — sets off a few
-- checks. While the border is hidden, it's checked again every 0.5 s, so it
-- comes back even if the closing notification never came.
local BORDERS = "/opt/homebrew/bin/borders"
local BORDERSRC = os.getenv("HOME") .. "/.config/borders/bordersrc"
local MISSION_CONTROL_LAYER = 20

local function missionControlOpen()
    local dock = getApp("Dock")
    if not dock then return false end
    for _, w in ipairs(hs.window.list(true) or {}) do
        if w.kCGWindowOwnerPID == dock:pid() and w.kCGWindowLayer == MISSION_CONTROL_LAYER then return true end
    end
    return false
end

-- What borders was last told, not window state: borders can't be asked
local borderHidden = false
local recheck
local function syncBorder()
    local open = missionControlOpen()
    if open ~= borderHidden then
        borderHidden = open
        if open then
            hs.task.new(BORDERS, nil, { "active_color=0x00000000" }):start()
        else
            -- bordersrc runs `borders` by name; Hammerspoon's PATH lacks Homebrew
            hs.task.new("/bin/bash", nil, { BORDERSRC })
                :setEnvironment({ HOME = os.getenv("HOME"), PATH = "/opt/homebrew/bin:/usr/bin:/bin" })
                :start()
        end
    end
    if borderHidden and not recheck then
        recheck = hs.timer.doAfter(0.5, function() recheck = nil syncBorder() end)
    end
end

-- Globals, so the observer and watcher aren't garbage-collected. The Dock
-- restarts after `killall Dock` (install.sh does one), and an observer
-- belongs to one process, so it's set up again for the new Dock.
local function watchDock()
    if dockObserver then dockObserver:stop() dockObserver = nil end
    local dock = getApp("Dock")
    if not dock then return end
    dockObserver = hs.axuielement.observer.new(dock:pid())
    dockObserver:callback(function()
        for _, delay in ipairs({ 0.1, 0.25, 0.5 }) do after(delay, syncBorder) end
    end)
    dockObserver:addWatcher(hs.axuielement.applicationElement(dock), "AXSelectedChildrenChanged")
    dockObserver:start()
end
watchDock()
dockRestartWatcher = hs.application.watcher.new(function(_, event, app)
    if event == hs.application.watcher.launched and app and app:bundleID() == BUNDLE_IDS.Dock then
        watchDock()
    end
end):start()

-- Resource monitor: CPU and memory in the menu bar, details on click.
-- The bar shows each as a number in a small meter, styled like AlDente's
-- battery beside it (monIcon) — a 16 pt sparkline can't be read at a
-- glance; the graphs live in the panel. Fixed width (78 pt), laid out for
-- "100", so it never jitters.
--   * Calm is white; colour means load. CPU turns Peach at ≥70 % and Red
--     at ≥90 %, held for 3 samples (6 s), and drops back only after 3 calmer
--     samples, so a spike doesn't flicker it.
--   * MEM shows % used as Activity Monitor counts it (app + wired +
--     compressed; cached files don't count), but its colour comes from memory
--     pressure, never from % used: with 64 GB, cache makes "used" look scary.
--     The kernel's warn/critical level, or free ≤30 % / ≤15 %, whichever is worse.
--   * A Peach dot on MEM's corner: swap grew by ≥1 GB in the last 5 minutes —
--     the one "act now" signal, without an alert.
--   * CPU and memory come from Hammerspoon's host API every 2 s, no process
--     spawned; pressure and swap need sysctl, so one sysctl call every 10 s.
--     The icon is redrawn only when something it shows changes. Top processes
--     come from `ps`, only while the panel is open.
--   * No background of its own: the menu bar is black on the MacBook and
--     Crust on the Dell (the band above).
local MON = {
    interval = 2, sysctlEvery = 5, history = 90,  -- 90 × 2 s = 3 min of graph
    cpuWarn = 70, cpuCrit = 90, hold = 3,
    freeWarn = 30, freeCrit = 15,
    swapGrowth = 1024 ^ 3, swapWindow = 300,
    colors = {
        text = "#cdd6f4", subtext = "#a6adc8", label = "#7f849c",
        calm = "#9399b2", track = "#45475a", [1] = "#fab387", [2] = "#f38ba8",
    },
}

local function monNew()
    return { cpu = {}, mem = {}, cpuLevels = {}, cpuLevel = 0, memLevel = 0,
             swap = {}, swapUsed = 0, free = 100, pressure = 1, ticks = 0 }
end
local mon = monNew()

local function pushHistory(list, value, max)
    table.insert(list, value)
    if #list > max then table.remove(list, 1) end
end

-- Hysteresis over the last `hold` samples: rise to a level only when every
-- one of them reached it, fall only when none did
local function holdLevel(level, recent)
    if #recent < MON.hold then return level end
    local lo, hi = math.huge, -math.huge
    for _, l in ipairs(recent) do lo, hi = math.min(lo, l), math.max(hi, l) end
    if lo > level then return lo end
    if hi < level then return hi end
    return level
end

-- CPU % since the previous call, from the host's cumulative ticks
local function sampleCPU()
    local t = hs.host.cpuUsageTicks().overall
    local busy, total = t.user + t.system + t.nice, t.user + t.system + t.nice + t.idle
    local prev = mon.lastTicks
    mon.lastTicks = { busy = busy, total = total, user = t.user, system = t.system + t.nice }
    if not prev or total <= prev.total then return nil end
    local d = total - prev.total
    mon.cpuUser = 100 * (t.user - prev.user) / d
    mon.cpuSystem = 100 * (t.system + t.nice - prev.system) / d
    return 100 * (busy - prev.busy) / d
end

-- Memory used as Activity Monitor counts it: app (anonymous minus
-- purgeable) + wired + compressed
local function sampleMemory()
    local v = hs.host.vmStat()
    local usedPages = v.anonymousPages - v.pagesPurgeable + v.pagesWiredDown + v.pagesUsedByVMCompressor
    mon.memTotal = v.memSize
    mon.memUsed = usedPages * v.pageSize
    mon.memParts = { app = (v.anonymousPages - v.pagesPurgeable) * v.pageSize,
                     wired = v.pagesWiredDown * v.pageSize, compressed = v.pagesUsedByVMCompressor * v.pageSize }
    return math.max(0, math.min(100, 100 * mon.memUsed / v.memSize))
end

-- "total = 2048.00M  used = 1024.50M  free = …" → bytes used
local function parseSwap(text)
    local n, unit = (text or ""):match("used = ([%d.]+)([KMG])")
    if not n then return 0 end
    return tonumber(n) * ({ K = 1024, M = 1024 ^ 2, G = 1024 ^ 3 })[unit]
end

-- sysctl's reply: pressure level (1 normal, 2 warn, 4 critical), % free, swap
local function applySysctl(out)
    local lines = {}
    for line in (out or ""):gmatch("[^\n]+") do table.insert(lines, line) end
    if #lines < 3 then return end
    mon.pressure = tonumber(lines[1]) or 1
    mon.free = tonumber(lines[2]) or 100
    mon.swapUsed = parseSwap(lines[3])
    local now = hs.timer.secondsSinceEpoch()
    table.insert(mon.swap, { t = now, used = mon.swapUsed })
    while mon.swap[1] and now - mon.swap[1].t > MON.swapWindow do table.remove(mon.swap, 1) end
    local kernel = mon.pressure >= 4 and 2 or mon.pressure >= 2 and 1 or 0
    local byFree = mon.free <= MON.freeCrit and 2 or mon.free <= MON.freeWarn and 1 or 0
    mon.memLevel = math.max(kernel, byFree)
end

local function swapGrowing()
    local lowest = math.huge
    for _, s in ipairs(mon.swap) do lowest = math.min(lowest, s.used) end
    return mon.swapUsed - lowest >= MON.swapGrowth
end

local function readSysctl()
    hs.task.new("/usr/sbin/sysctl", function(_, out)
        applySysctl(out)
        resourceMonitor.redraw()
    end, { "-n", "kern.memorystatus_vm_pressure_level", "kern.memorystatus_level", "vm.swapusage" }):start()
end

local function levelColor(level) return MON.colors[level] or MON.colors.calm end

-- The bar item, built as AlDente's battery is so it sits beside it at the
-- same size (measured by Astra off a 2× capture): per metric a glyph (chip,
-- DIMM) and a 23 × 12 pt pill with no outline — a 40 % white body, the load
-- 90 % white from the left with a straight edge, and the number cut out of
-- both, so the menu bar shows through. (An outlined 21 × 13 pill with white
-- digits over a dim fill read lighter and a size off beside AlDente; an
-- earlier XOR cut came out half solid, half hollow where the number crossed
-- the fill's edge, which a plain cut-out doesn't.) Under load the whole
-- body turns solid Peach or Red, the number still cut out, like the US pill:
-- bright, not a dimmed tint (that came out tan and mauve), and whole, so it
-- doesn't depend on the load (memory can be Red at 40 % used). The digits
-- are AlDente's: the system font, Medium, 10 pt (tabular, and with no
-- outline its "100" fits), cut 85 % deep so they read dark grey rather
-- than black. A full cut in Avenir Next Condensed Bold came out stamped
-- beside AlDente. The swap dot is a badge on
-- MEM's top-right corner, ringed with a transparent cut so it works on
-- either menu bar colour.
local MON_H, PILL_W, PILL_H, GLYPH_W, MON_GAP = 22, 23, 12, 11, 6
local MON_BLOCK = GLYPH_W + 2 + PILL_W
local WHITE = { white = 1, alpha = 0.85 }
local MON_BODY, MON_LOAD = { white = 1, alpha = 0.4 }, { white = 1, alpha = 0.9 }
local MON_FONT = { name = ".AppleSystemUIFontMedium", size = 10, cut = 0.85 }

-- The glyphs before the pills: a chip for CPU, a DIMM for memory (its notch
-- off-centre, as on a real stick: that's what keeps it from reading as a
-- battery). Hammerspoon can't load SF Symbols, so they're drawn here, on
-- whole and half points to stay crisp at 2×. `x`, `y`: the box's top left.
local function glyph(c, kind, x, y)
    local function line(x1, y1, x2, y2, width)
        c:appendElements({ type = "segments", action = "stroke", strokeWidth = width or 1,
                           strokeColor = WHITE, strokeCapStyle = "butt",
                           coordinates = { { x = x + x1, y = y + y1 }, { x = x + x2, y = y + y2 } } })
    end
    local function rect(rx, ry, w, h, r, fill)
        c:appendElements({ type = "rectangle", action = fill and "fill" or "stroke", strokeWidth = 1,
                           strokeColor = WHITE, fillColor = WHITE,
                           roundedRectRadii = { xRadius = r, yRadius = r },
                           frame = { x = x + rx, y = y + ry, w = w, h = h } })
    end
    if kind == "cpu" then  -- 10 × 10
        rect(2.5, 2.5, 5, 5, 1)
        rect(4, 4, 2, 2, 0.5, true)
        for _, p in ipairs({ 4, 6 }) do
            line(p, 0.5, p, 2); line(p, 8, p, 9.5)
            line(0.5, p, 2, p); line(8, p, 9.5, p)
        end
    else  -- 11 × 10
        rect(0.5, 1.5, 10, 6, 1)
        rect(2, 3, 2.5, 3, 0.5, true)
        rect(6.5, 3, 2.5, 3, 0.5, true)
        for _, cx in ipairs({ 1.75, 3, 4.25, 7, 8.25, 9.5 }) do line(cx, 8, cx, 9.5, 0.75) end
    end
end
-- The call group, left of the meters: Zoom's mic and the camera, in
-- Zoom's toolbar order, as 15 × 12 pt pills built like the meters, the glyph
-- cut out: live (unmuted, camera on) is the loud state, solid Red like a
-- loaded meter; off is the meters' 40 % body with the glyph struck through
-- (a gap kept around the strike, as macOS's mic.slash has). The mic shows
-- only in a Zoom meeting; the camera whenever one is in use, and in a
-- meeting when off.
local SEG_W, SEG_GAP = 15, 3
local CUT = { white = 1 }  -- the glyph's ink: cut out of the pill (destinationOut)
local function segment(c, ox, live, drawGlyph, slash)
    local top = (MON_H - PILL_H) / 2
    c:appendElements({
        type = "rectangle", action = "fill", roundedRectRadii = { xRadius = 3.5, yRadius = 3.5 },
        fillColor = live and { hex = MON.colors[2] } or MON_BODY,
        frame = { x = ox, y = top, w = SEG_W, h = PILL_H },
    })
    local gx, gy = drawGlyph(top)
    local function p(px, py) return { x = ox + gx + px, y = gy + py } end
    if not live then  -- the body put back along the strike, then the strike cut out
        local line = { p(slash[1], slash[2]), p(slash[3], slash[4]) }
        c:appendElements({ type = "rectangle", action = "clip", roundedRectRadii = { xRadius = 3.5, yRadius = 3.5 },
                           frame = { x = ox, y = top, w = SEG_W, h = PILL_H } },
                         { type = "segments", action = "stroke", strokeWidth = 2.5, compositeRule = "copy",
                           strokeColor = MON_BODY, coordinates = line },
                         { type = "resetClip" },
                         { type = "segments", action = "stroke", strokeWidth = 1, compositeRule = "destinationOut",
                           strokeColor = CUT, strokeCapStyle = "butt", coordinates = line })
    end
end

local function micSegment(c, ox, muted)
    segment(c, ox, not muted, function(top)
        local x, y = 3, top + 0.5  -- the 9 × 11 glyph box, centred in the pill
        local function p(px, py) return { x = ox + x + px, y = y + py } end
        local cut = "destinationOut"
        c:appendElements({
            type = "rectangle", action = muted and "stroke" or "fill", strokeWidth = 1, compositeRule = cut,
            strokeColor = CUT, fillColor = CUT, roundedRectRadii = { xRadius = 1.5, yRadius = 1.5 },
            frame = { x = ox + x + 3, y = y + 0.5, w = 3, h = 6 },
        }, {
            type = "arc", action = "stroke", strokeWidth = 1, strokeColor = CUT, arcRadii = false,
            compositeRule = cut, center = p(4.5, 4.5), radius = 3, startAngle = 90, endAngle = 270,
        }, {
            type = "segments", action = "stroke", strokeWidth = 1, strokeColor = CUT, compositeRule = cut,
            strokeCapStyle = "butt", coordinates = { p(4.5, 7.5), p(4.5, 9.5) },
        }, {
            type = "segments", action = "stroke", strokeWidth = 1, strokeColor = CUT, compositeRule = cut,
            strokeCapStyle = "butt", coordinates = { p(2.5, 10), p(6.5, 10) },
        })
        return x, y
    end, { 1, 1, 8, 10.5 })
end

local function camSegment(c, ox, on)
    segment(c, ox, on, function(top)
        local x, y = 2, top + 2  -- the 11 × 8 glyph box, centred in the pill
        local function p(px, py) return { x = ox + x + px, y = y + py } end
        c:appendElements({
            type = "rectangle", action = on and "fill" or "stroke", strokeWidth = 1,
            compositeRule = "destinationOut", strokeColor = CUT, fillColor = CUT,
            roundedRectRadii = { xRadius = 1.5, yRadius = 1.5 },
            frame = { x = ox + x + 0.5, y = y + 1, w = 7, h = 6 },
        }, {
            type = "segments", action = "fill", closed = true, fillColor = CUT, compositeRule = "destinationOut",
            coordinates = { p(8.5, 3.25), p(10.5, 1.75), p(10.5, 6.25), p(8.5, 4.75) },
        })
        return x, y
    end, { 0.5, 0, 10.5, 8 })
end

-- `mic`: nil outside a Zoom meeting, else whether it's muted; `cam`: a
-- camera is in use. The meters always show, in a meeting too (117 pt with
-- both pills): hiding calm ones to save width was tried, and the usage was
-- missed.
local function monLayout(mic, cam)
    local meeting = mic ~= nil
    local parts, x = {}, 0
    local function add(kind, w, gap)
        if #parts > 0 then x = x + gap end
        table.insert(parts, { kind = kind, x = x })
        x = x + w
    end
    if meeting then add("mic", SEG_W, SEG_GAP) end
    if cam or meeting then add("cam", SEG_W, SEG_GAP) end
    add("cpu", MON_BLOCK, MON_GAP)
    add("mem", MON_BLOCK, MON_GAP)
    return parts, x
end

local function monIcon(cpu, mem, cpuLevel, memLevel, dot, mic, cam)
    local parts, width = monLayout(mic, cam)
    local c = hs.canvas.new({ x = 0, y = 0, w = width, h = MON_H })
    local top = (MON_H - PILL_H) / 2
    local function block(x, kind, value, level)
        local px = x + GLYPH_W + 2
        local pill = { x = px, y = top, w = PILL_W, h = PILL_H }
        local round = { xRadius = 3.5, yRadius = 3.5 }
        glyph(c, kind, kind == "cpu" and x + 1.5 or x, (MON_H - 10) / 2)  -- both 2 pt from the pill
        c:appendElements({
            type = "rectangle", action = "fill", roundedRectRadii = round, frame = pill,
            fillColor = level > 0 and { hex = MON.colors[level] } or MON_BODY,
        })
        if level == 0 then  -- the load, clipped to the body: a straight edge
            c:appendElements({ type = "rectangle", action = "clip", roundedRectRadii = round, frame = pill },
                { type = "rectangle", action = "fill", fillColor = MON_LOAD,
                  frame = { x = px, y = top, h = PILL_H, w = math.max(1, PILL_W * math.min(value, 100) / 100) } },
                { type = "resetClip" })
        end
        c:appendElements({
            type = "text", compositeRule = "destinationOut",  -- cut out: the menu bar shows through
            -- 15 px of digit in a 24 px pill at 2×: 4 above, 5 below, as AlDente
            -- sets its own (measured off a screenshot of both)
            frame = { x = px, y = top - 0.5, w = PILL_W, h = PILL_H + 2 },
            text = hs.styledtext.new(string.format("%d", math.floor(value + 0.5)), {
                font = { name = MON_FONT.name, size = MON_FONT.size },
                color = { white = 1, alpha = MON_FONT.cut }, paragraphStyle = { alignment = "center" } }),
        })
        return px + PILL_W
    end
    local right
    for _, part in ipairs(parts) do
        if part.kind == "mic" then micSegment(c, part.x, mic)
        elseif part.kind == "cam" then camSegment(c, part.x, cam)
        elseif part.kind == "cpu" then block(part.x, "cpu", cpu, cpuLevel)
        else right = block(part.x, "mem", mem, memLevel) end
    end
    if dot and right then
        c:appendElements({ type = "circle", action = "fill", compositeRule = "clear",
                           center = { x = right - 1, y = top + 1 }, radius = 3, fillColor = { white = 0 } },
                         { type = "circle", action = "fill", center = { x = right - 1, y = top + 1 },
                           radius = 2, fillColor = { hex = MON.colors[1] } })
    end
    local img = c:imageFromCanvas()
    c:delete()
    return img
end


-- `ps -Aceo pid=,ppid=,pcpu=,rss=,comm=` → per app, not per process:
-- { name, cpu, mem (bytes), count, pid (the root's) }. Each process counts towards its topmost
-- ancestor below launchd, so Chrome's 36 renderers and helpers add up to
-- Chrome, and a terminal's shells (and what runs in them) to the terminal.
-- Per process, the list showed a 1.2 GB Notion renderer while Chrome's 7 GB
-- was spread too thin to make it. Resident size, so pages shared between
-- processes count more than once; it's for "who", Activity Monitor for "exactly".
local function parsePS(text)
    local procs = {}
    for line in (text or ""):gmatch("[^\n]+") do
        local pid, ppid, cpu, rss, name = line:match("^%s*(%d+)%s+(%d+)%s+([%d.]+)%s+(%d+)%s+(.-)%s*$")
        if pid and name ~= "" then
            procs[tonumber(pid)] = { ppid = tonumber(ppid), name = name, cpu = tonumber(cpu),
                                     mem = tonumber(rss) * 1024 }
        end
    end
    local apps = {}
    for pid, p in pairs(procs) do
        local root, hops = pid, 0
        while procs[root].ppid > 1 and procs[procs[root].ppid] and hops < 50 do
            root, hops = procs[root].ppid, hops + 1
        end
        local app = apps[root] or { name = procs[root].name, cpu = 0, mem = 0, count = 0, pid = root }
        app.cpu, app.mem, app.count = app.cpu + p.cpu, app.mem + p.mem, app.count + 1
        apps[root] = app
    end
    local out = {}
    for _, app in pairs(apps) do table.insert(out, app) end
    return out
end

local function topBy(procs, field, n)
    local sorted = {}
    for _, p in ipairs(procs) do table.insert(sorted, p) end
    table.sort(sorted, function(a, b) return a[field] > b[field] end)
    local out = {}
    for i = 1, math.min(n, #sorted) do out[i] = sorted[i] end
    return out
end

local function openActivityMonitor() hs.application.launchOrFocusByBundleID("com.apple.ActivityMonitor") end

-- btop in a Ghostty window of its own: Ghostty has no "new window" command on
-- macOS (`+new-window` is Linux-only, no AppleScript), so a separate instance
-- that quits when btop does. btop by full path: Ghostty runs -e through
-- login(1), whose PATH has no Homebrew
local function openBtop()
    hs.task.new("/usr/bin/open", nil, { "-na", "Ghostty.app", "--args",
        "--quit-after-last-window-closed=true", "-e", "/opt/homebrew/bin/btop" }):start()
end

-- The panel a click on the item opens: AlDente's panel language (designed
-- by Astra), drawn by monitor-panel.html in a borderless, transparent
-- webview under the item. A native menu can't look like that: it takes rows
-- of text and small images only. Lua sends it everything below every 2 s
-- while it's open (and one `ps` with it, async); it sends clicks back.
-- It never takes focus, like a menu: Esc, A and B come from an event tap,
-- and a click anywhere else closes it.
local PANEL_W, PANEL_H = 392, 522
-- The window is larger than the panel by the panel's CSS shadow (the window
-- has none of its own); a click in that margin counts as outside
local PANEL_SIDE, PANEL_TOP, PANEL_BOTTOM = 24, 8, 48
local panel = { shown = false, ready = false }

local function readPS(text) mon.procs = parsePS(text) end

-- App icons for the rows, 40 px PNG data URLs by bundle ID (an executable's
-- generic icon for a process that isn't an app). Kept: an icon doesn't change.
local panelIcons = {}
local function appIcon(bid)
    local key = bid or ""
    if panelIcons[key] == nil then
        local img = bid and hs.image.imageFromAppBundle(bid) or hs.image.iconForFileType("public.unix-executable")
        panelIcons[key] = img and img:setSize({ w = 40, h = 40 }, true):encodeAsURLString() or false
    end
    return panelIcons[key] or nil
end

-- The top 5 by `field`, named as the app calls itself (Ghostty, not ghostty)
-- (applicationForPID logs an error for every pid that isn't an app, so the
-- running apps are looked up by pid instead)
local function panelTop(field, apps)
    local out = {}
    for _, p in ipairs(topBy(mon.procs or {}, field, 5)) do
        local app = apps[p.pid]
        local bid = app and app:bundleID()
        table.insert(out, { name = app and app:name() or p.name, count = p.count, value = p[field],
                            icon = appIcon(bid) })
    end
    return out
end

local function panelData()
    local apps = {}
    for _, app in ipairs(hs.application.runningApplications()) do apps[app:pid()] = app end
    local parts = mon.memParts or { app = 0, wired = 0, compressed = 0 }
    return {
        cpu = { pct = mon.cpu[#mon.cpu] or 0, user = mon.cpuUser or 0, sys = mon.cpuSystem or 0,
                level = mon.cpuLevel, history = mon.cpu },
        mem = { pct = mon.mem[#mon.mem] or 0, used = mon.memUsed or 0, total = mon.memTotal or 1,
                level = mon.memLevel, history = mon.mem, app = parts.app, wired = parts.wired,
                compressed = parts.compressed, swap = mon.swapUsed, swapGrowing = swapGrowing() },
        mic = mon.mic,  -- nil outside a Zoom meeting, else whether it's muted
        cam = mon.cam == true,
        top = { cpu = panelTop("cpu", apps), mem = panelTop("mem", apps) },
    }
end

local function pushPanel()
    if not (panel.shown and panel.ready) then return end
    panel.view:evaluateJavaScript("update(" .. hs.json.encode(panelData()) .. ")")
end

local function closePanel()
    if not panel.shown then return end
    panel.shown = false
    panel.tap:stop()
    panel.view:hide()
end

-- What the panel's buttons send. The mic and camera act only in a meeting
-- (outside one the camera button just says a camera is in use)
local PANEL_ACTIONS = {
    ready = function() panel.ready = true; pushPanel() end,
    close = closePanel,
    activity = function() closePanel(); openActivityMonitor() end,
    btop = function() closePanel(); openBtop() end,
    console = function() closePanel(); hs.openConsole() end,
    mic = function() if mon.mic ~= nil then toggleZoomMute() end end,
    camera = function() if mon.mic ~= nil then setZoomVideo(mon.cam == true) end end,
}
local function panelAction(action)
    local fn = PANEL_ACTIONS[action]
    if fn then fn() end
end

-- While open: Esc closes, A and B open Activity Monitor and btop (swallowed,
-- as a menu would); any other key closes it and goes on to the app. A click
-- outside the panel closes it and goes through; one on the item is left to
-- the item's own click callback, which toggles.
local function panelEvent(e)
    if e:getType() == types.keyDown then
        local m, code = e:getFlags(), e:getKeyCode()
        local plain = not (m.cmd or m.alt or m.ctrl or m.shift)
        if code == 53 then closePanel(); return true end
        if plain and code == ansiKeys.a then panelAction("activity"); return true end
        if plain and code == ansiKeys.b then panelAction("btop"); return true end
        closePanel()
        return false
    end
    local p, w, item = e:location(), panel.view:frame(), resourceMonitor.item:frame()
    local function inside(r, l, t, rr, b)
        return p.x >= r.x + l and p.x <= r.x + r.w - rr and p.y >= r.y + t and p.y <= r.y + r.h - b
    end
    if not inside(w, PANEL_SIDE, PANEL_TOP, PANEL_SIDE, PANEL_BOTTOM) and not inside(item, 0, 0, 0, 0) then
        closePanel()
    end
    return false
end

local function openPanel()
    if not panel.view then
        panel.content = hs.webview.usercontent.new("hs"):setCallback(function(msg)
            if type(msg.body) == "table" then panelAction(msg.body.action) end
        end)
        panel.view = hs.webview.new({ x = 0, y = 0, w = 1, h = 1 }, { developerExtrasEnabled = false }, panel.content)
            :windowStyle({ "borderless", "nonactivating" })
            :transparent(true):shadow(false)
            :allowGestures(false):allowNewWindows(false)
            :level(hs.drawing.windowLevels.popUpMenu)
            :behaviorAsLabels({ "canJoinAllSpaces", "transient" })
            :deleteOnClose(false)
            :url("file://" .. configDir .. "/monitor-panel.html")
        panel.tap = hs.eventtap.new({ types.leftMouseDown, types.rightMouseDown, types.keyDown }, panelEvent)
    end
    -- Centred under the item, kept on screen, just below the menu bar
    local item, screen = resourceMonitor.item:frame(), hs.screen.mainScreen():frame()
    local w, h = PANEL_W + 2 * PANEL_SIDE, PANEL_H + PANEL_TOP + PANEL_BOTTOM
    local x = item.x + item.w / 2 - w / 2
    x = math.max(screen.x - PANEL_SIDE + 6, math.min(x, screen.x + screen.w - w + PANEL_SIDE - 6))
    readPS(hs.execute("/bin/ps -Aceo pid=,ppid=,pcpu=,rss=,comm="))
    panel.view:frame({ x = x, y = screen.y, w = w, h = h }):show()
    panel.shown = true
    panel.tap:start()
    pushPanel()
end

-- Global, so the menu bar item and the timer aren't garbage-collected and
-- tests (and `hs -c`) can drive a sample and read the state
resourceMonitor = {}

function resourceMonitor.redraw()
    local cpu, mem = mon.cpu[#mon.cpu], mon.mem[#mon.mem]
    if not cpu or not mem or not resourceMonitor.item then return end
    local dot = swapGrowing()
    local key = table.concat({ math.floor(cpu + 0.5), math.floor(mem + 0.5), mon.cpuLevel, mon.memLevel,
                               tostring(dot), tostring(mon.mic), tostring(mon.cam) }, " ")
    if key == mon.drawn then return end
    mon.drawn = key
    resourceMonitor.item:setIcon(monIcon(cpu, mem, mon.cpuLevel, mon.memLevel, dot, mon.mic, mon.cam), false)
end

-- The mic state, read live from Zoom's toolbar (isZoomMuted): nil when Zoom
-- isn't running or not in a meeting. Each tick, and right after a Hyper+M
-- toggle shows, so the segment follows a press as soon as Zoom does.
function resourceMonitor.refreshMic()
    mon.mic = isZoomMuted()
    resourceMonitor.redraw()
    pushPanel()
end

-- Camera: any camera in use, by any app (the Insta360's virtual camera,
-- Desk View and the built-in count as one). Shown at once, hidden 2 s after
-- the last one goes idle, so an app briefly probing a camera doesn't flash
-- it. Event-driven (hs.camera's watchers), re-read each tick as a fallback.
local function camerasInUse()
    for _, cam in ipairs(hs.camera.allCameras()) do
        if cam:isInUse() then return true end
    end
    return false
end

function resourceMonitor.refreshCamera()
    if camerasInUse() then
        if mon.camHide then mon.camHide:stop() mon.camHide = nil end
        mon.cam = true
    elseif mon.cam and not mon.camHide then
        mon.camHide = hs.timer.doAfter(2, function()
            mon.camHide = nil
            if not camerasInUse() then mon.cam = false end
            resourceMonitor.redraw()
        end)
    end
    resourceMonitor.redraw()
end

function resourceMonitor.tick()
    local cpu = sampleCPU()
    if cpu then
        pushHistory(mon.cpu, cpu, MON.history)
        pushHistory(mon.cpuLevels, cpu >= MON.cpuCrit and 2 or cpu >= MON.cpuWarn and 1 or 0, MON.hold)
        mon.cpuLevel = holdLevel(mon.cpuLevel, mon.cpuLevels)
    end
    pushHistory(mon.mem, sampleMemory(), MON.history)
    if mon.ticks % MON.sysctlEvery == 0 then readSysctl() end
    mon.ticks = mon.ticks + 1
    mon.mic = isZoomMuted()
    resourceMonitor.refreshCamera()
    if panel.shown then
        hs.task.new("/bin/ps", function(_, out) readPS(out); pushPanel() end,
            { "-Aceo", "pid=,ppid=,pcpu=,rss=,comm=" }):start()
    end
end

-- A click at `x` points into the icon: in a meeting, on the mic pill it
-- toggles mute and on the camera pill Zoom's video, and returns true;
-- anywhere else it returns false (onClick then opens or closes the panel).
function resourceMonitor.clickAt(x)
    if mon.mic ~= nil and x < SEG_W + SEG_GAP / 2 then
        toggleZoomMute()
        return true
    end
    if mon.mic ~= nil and x < 2 * SEG_W + SEG_GAP + MON_GAP / 2 then
        setZoomVideo(mon.cam == true)  -- red pill: stop; dim pill: start
        return true
    end
    return false
end

function resourceMonitor.onClick(x)
    if resourceMonitor.clickAt(x) then return end
    if panel.shown then closePanel() else openPanel() end
end

function resourceMonitor.state()
    return { cpu = mon.cpu[#mon.cpu], mem = mon.mem[#mon.mem], cpuLevel = mon.cpuLevel,
             memLevel = mon.memLevel, swapDot = swapGrowing(), mic = mon.mic, cam = mon.cam }
end

resourceMonitor.applySysctl = applySysctl
resourceMonitor.parsePS = parsePS
resourceMonitor.topBy = topBy
resourceMonitor.panel = panel
resourceMonitor.panelData = panelData
resourceMonitor.panelAction = panelAction
resourceMonitor.panelEvent = panelEvent
resourceMonitor.icon = monIcon  -- for rendering a state by hand: hs -c
resourceMonitor.layout = monLayout
resourceMonitor.font = MON_FONT  -- for trying a digit font by hand: hs -c
function resourceMonitor.reset() mon = monNew() end

-- The autosave name gives the item a stable ID for Thaw's layout.
-- Hammerspoon's own hammer icon goes: Thaw keeps an app's items together, so
-- the monitor couldn't be Visible with the hammer hidden. Its one use, the
-- Console, is a button in the panel.
hs.menuIcon(false)
resourceMonitor.item = hs.menubar.new(true, "resource-monitor")
-- No menu: a click callback, so a pill can act and anywhere else opens the
-- panel. The icon is centred in the item's frame: the click's x within the icon.
resourceMonitor.item:setClickCallback(function()
    local f, icon = resourceMonitor.item:frame(), resourceMonitor.item:icon()
    local w = icon and icon:size().w or f.w
    resourceMonitor.onClick(hs.mouse.absolutePosition().x - f.x - (f.w - w) / 2)
end)
-- Camera watchers: one per device (kept here so they aren't collected), and
-- the device list, for a camera plugged in later
resourceMonitor.cameras = {}
local function watchCamera(cam)
    cam:setPropertyWatcherCallback(function() resourceMonitor.refreshCamera() end)
    cam:startPropertyWatcher()
    table.insert(resourceMonitor.cameras, cam)
end
for _, cam in ipairs(hs.camera.allCameras()) do watchCamera(cam) end
hs.camera.setWatcherCallback(function(cam, event)
    if event == "Added" then watchCamera(cam) end
    resourceMonitor.refreshCamera()
end)
hs.camera.startWatcher()
resourceMonitor.tick()
resourceMonitor.timer = hs.timer.doEvery(MON.interval, resourceMonitor.tick)

notice("hammer", "Hammerspoon loaded")
