-- The menu bar resource monitor: the real init.lua under the fake hs in
-- mock.lua, fed made-up CPU ticks, vm_stat pages and sysctl replies.
-- Run from the repo root: lua tests/hammerspoon/run.lua

local hs = require("mock")
local test = require("runner").test

local CONFIG = os.getenv("HS_CONFIG") or "config/hammerspoon/init.lua"
local GB = 1024 ^ 3

local function setup()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    hs.load(CONFIG)
    resourceMonitor.reset()
end

-- One 2 s sample at `pct` % CPU (the first after setup only sets the baseline)
local function cpuSample(pct)
    hs.cpuTicks.user = hs.cpuTicks.user + pct
    hs.cpuTicks.idle = hs.cpuTicks.idle + 100 - pct
    resourceMonitor.tick()
end

local function wait(seconds)
    hs.at(seconds, function() end)
    hs.flush(seconds)
end

-- Answer the last sysctl the monitor started: pressure level, % free, swap MB
local function sysctl(level, free, swapMB)
    local task
    for _, t in ipairs(hs.tasks) do
        if t.path == "/usr/sbin/sysctl" then task = t end
    end
    assert(task and task.started, "no sysctl started")
    task.callback(0, string.format("%d\n%d\ntotal = 4096.00M  used = %.2fM  free = 0.00M  (encrypted)\n",
        level, free, swapMB))
end

local function level() return resourceMonitor.state().cpuLevel end

test("Resource monitor: CPU turns Peach only after 3 samples at ≥70 %", function()
    setup()
    cpuSample(0)
    cpuSample(80)
    cpuSample(85)
    assert(level() == 0, "coloured after 2 samples")
    cpuSample(75)
    assert(level() == 1, "not Peach after 3 samples at ≥70 %, got " .. level())
end)

test("Resource monitor: a single calm sample doesn't flicker it back", function()
    setup()
    cpuSample(0)
    for _ = 1, 3 do cpuSample(95) end
    assert(level() == 2, "not Red after 3 samples at ≥90 %")
    cpuSample(20)
    cpuSample(95)
    cpuSample(20)
    assert(level() == 2, "dropped on mixed samples, got " .. level())
    cpuSample(20)
    cpuSample(20)
    assert(level() == 0, "not calm after 3 calm samples, got " .. level())
end)

test("Resource monitor: MEM counts app, wired and compressed, not cached files", function()
    setup()
    local pages = 64 * GB / 16384
    -- 30 % anonymous (2 % of it purgeable), 10 % wired, 5 % compressed; the rest
    -- (file cache, free) isn't in the vm table at all, as macOS leaves it out
    hs.vm.anonymousPages = pages * 0.30
    hs.vm.pagesPurgeable = pages * 0.02
    hs.vm.pagesWiredDown = pages * 0.10
    hs.vm.pagesUsedByVMCompressor = pages * 0.05
    resourceMonitor.tick()
    local mem = resourceMonitor.state().mem
    assert(math.abs(mem - 43) < 0.01, "expected 43 % used, got " .. mem)
end)

test("Resource monitor: memory colour follows pressure, not % used", function()
    setup()
    local pages = 64 * GB / 16384
    hs.vm.anonymousPages = pages * 0.95
    resourceMonitor.tick()
    sysctl(1, 60, 0)
    assert(resourceMonitor.state().memLevel == 0, "95 % used with no pressure is coloured")
    sysctl(1, 25, 0)
    assert(resourceMonitor.state().memLevel == 1, "free ≤30 % isn't Peach")
    sysctl(1, 12, 0)
    assert(resourceMonitor.state().memLevel == 2, "free ≤15 % isn't Red")
    sysctl(4, 60, 0)
    assert(resourceMonitor.state().memLevel == 2, "the kernel's critical level isn't Red")
    sysctl(2, 60, 0)
    assert(resourceMonitor.state().memLevel == 1, "the kernel's warn level isn't Peach")
end)

test("Resource monitor: the swap dot shows growth of ≥1 GB within 5 minutes", function()
    setup()
    resourceMonitor.tick()
    sysctl(1, 60, 500)
    wait(60)
    sysctl(1, 60, 1400)
    assert(not resourceMonitor.state().swapDot, "dot for 0.9 GB of growth")
    wait(60)
    sysctl(1, 60, 1600)
    assert(resourceMonitor.state().swapDot, "no dot for 1.1 GB of growth in 2 minutes")
    wait(301)
    sysctl(1, 60, 1650)
    assert(not resourceMonitor.state().swapDot, "dot still there with swap flat for 5 minutes")
end)

test("Resource monitor: processes add up to their app, helpers and all", function()
    setup()
    local apps = resourceMonitor.parsePS(table.concat({
        "  100     1  2.0  1048576 Google Chrome",
        "  101   100 30.0  2097152 Google Chrome Helper (Renderer)",
        "  102   101  1.0  1048576 Google Chrome Helper (GPU)",  -- a helper's helper
        "  200     1 59.3    20480 coreaudiod",
        "  300     1  4.1  2097152 Notion Helper (Renderer)",   -- parent gone: its own entry
        "",
    }, "\n"))
    assert(#apps == 3, "expected 3 apps, got " .. #apps)
    local mem = resourceMonitor.topBy(apps, "mem", 5)
    assert(mem[1].name == "Google Chrome", "Chrome's helpers didn't add up to Chrome")
    assert(mem[1].mem == 4 * GB and mem[1].count == 3, "wrong Chrome total: " .. mem[1].mem .. " in " .. mem[1].count)
    assert(mem[2].name == "Notion Helper (Renderer)", "a process name with spaces didn't parse")
    local cpu = resourceMonitor.topBy(apps, "cpu", 1)
    assert(#cpu == 1 and cpu[1].name == "coreaudiod", "wrong CPU order")
    assert(math.abs(mem[1].cpu - 33) < 0.01, "Chrome's CPU isn't summed")
end)

-- Zoom in a meeting (or not: `muted` nil), as zoommute_test fakes it: the
-- Meeting menu offers the opposite of the state, and a toggle shows at once
local function zoomMeeting(muted)
    local app = hs.window("Zoom Meeting", "us.zoom.xos", { x = 0, y = 25, w = 1512, h = 957 }):application()
    local zoom = { muted = muted }
    function app:findMenuItem(path)
        if zoom.muted == nil then return nil end
        if path[2] == "Unmute audio" then return zoom.muted or nil end
        if path[2] == "Mute audio" then return (not zoom.muted) or nil end
    end
    function app:selectMenuItem(path)
        if zoom.muted ~= nil and (path[2] == "Start video" or path[2] == "Stop video") then
            if (path[2] == "Stop video") ~= (zoom.video == true) then return nil end
            zoom.video = not zoom.video
            return true
        end
        if not self:findMenuItem(path) then return nil end
        zoom.muted = not zoom.muted
        return true
    end
    return zoom
end

test("Resource monitor: the mic segment shows only in a meeting, with its state", function()
    setup()
    resourceMonitor.tick()
    assert(resourceMonitor.state().mic == nil, "mic segment without Zoom")
    local zoom = zoomMeeting(nil)
    resourceMonitor.tick()
    assert(resourceMonitor.state().mic == nil, "mic segment with Zoom but no meeting")
    zoom.muted = false
    resourceMonitor.tick()
    assert(resourceMonitor.state().mic == false, "unmuted meeting not shown as live")
    zoom.muted = true
    resourceMonitor.tick()
    assert(resourceMonitor.state().mic == true, "muted meeting not shown as muted")
end)

test("Resource monitor: a click on the mic segment toggles mute, elsewhere it doesn't", function()
    setup()
    local zoom = zoomMeeting(true)
    resourceMonitor.tick()
    assert(resourceMonitor.clickAt(80) == false, "a click on the meters didn't open the panel")  -- the CPU meter
    assert(zoom.muted == true, "a click on the meters toggled mute")
    assert(resourceMonitor.clickAt(5) == true, "a click on the mic segment opened the panel")  -- the mic pill
    assert(zoom.muted == false, "a click on the mic segment didn't unmute")
    hs.flush(10)
    assert(resourceMonitor.state().mic == false, "segment didn't follow the toggle once Zoom showed it")
end)

test("Resource monitor: the camera pill shows at once and hides 2 s after the camera stops", function()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    local builtin = hs.camera("MacBook Pro Camera")
    local virtual = hs.camera("Insta360 Virtual Camera")
    hs.load(CONFIG)
    resourceMonitor.reset()
    resourceMonitor.tick()
    assert(not resourceMonitor.state().cam, "camera pill with no camera in use")
    virtual.inUse = true
    hs.cameraChanged(virtual)
    assert(resourceMonitor.state().cam, "camera pill didn't show at once")
    builtin.inUse = true
    virtual.inUse = false
    hs.cameraChanged(virtual)
    hs.flush(5)
    assert(resourceMonitor.state().cam, "hidden while another camera is still in use")
    builtin.inUse = false
    hs.cameraChanged(builtin)
    hs.flush(1)
    assert(resourceMonitor.state().cam, "hidden before 2 s")
    builtin.inUse = true  -- a brief probe gap: back within the 2 s
    hs.cameraChanged(builtin)
    hs.flush(3)
    assert(resourceMonitor.state().cam, "a gap under 2 s hid it")
    builtin.inUse = false
    hs.cameraChanged(builtin)
    hs.flush(3)
    assert(not resourceMonitor.state().cam, "still shown 2 s after the last camera stopped")
end)

test("Resource monitor: in a meeting the camera shows even when off, beside the meters", function()
    local layout = resourceMonitor.layout
    local function kinds(parts)
        local out = {}
        for _, p in ipairs(parts) do table.insert(out, p.kind) end
        return table.concat(out, ",")
    end
    setup()
    assert(kinds(layout(nil, false)) == "cpu,mem", "outside a call: just the meters")
    assert(kinds(layout(nil, true)) == "cam,cpu,mem", "camera on outside a call")
    assert(kinds(layout(true, false)) == "mic,cam,cpu,mem", "in a call: the call group and the meters")
    local parts, width = layout(false, true)
    assert(parts[1].x == 3 and parts[2].x == 34 and parts[3].x == 70 and parts[4].x == 115, "call group spacing changed")
    assert(width == 142, "call layout should be 142 pt, got " .. width)
end)

test("Resource monitor: a click on the camera pill in a meeting starts or stops Zoom's video", function()
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    local cam = hs.camera("Insta360 Link 2C")
    hs.load(CONFIG)
    resourceMonitor.reset()
    local zoom = zoomMeeting(true)
    resourceMonitor.tick()
    -- the camera pill (mic 3–16, camera 34–52), grey: start
    assert(resourceMonitor.clickAt(43) == true, "the camera pill opened the panel")
    assert(zoom.video == true, "the dim camera pill didn't start the video")
    assert(zoom.muted == true, "the camera pill toggled mute")
    cam.inUse = true
    hs.cameraChanged(cam)
    resourceMonitor.clickAt(43)  -- red: stop
    assert(zoom.video == false, "the red camera pill didn't stop the video")
end)

test("Resource monitor: a red camera pill never starts Zoom's video", function()
    -- Another app has the camera; Zoom's own video is off
    hs.reset()
    hs.screen("Built-in Retina Display", 1512, 982)
    local cam = hs.camera("MacBook Pro Camera")
    hs.load(CONFIG)
    resourceMonitor.reset()
    local zoom = zoomMeeting(true)
    cam.inUse = true
    resourceMonitor.tick()
    assert(resourceMonitor.state().cam, "camera pill not red with a camera in use")
    resourceMonitor.clickAt(43)
    assert(not zoom.video, "a click on the red pill started Zoom's video")
end)

-- The panel: a click on the meters opens it under the item; the page's
-- buttons act; Esc, a click outside and a second click on the item close it
local function panelOpen() return resourceMonitor.panel.shown and resourceMonitor.panel.view:isVisible() end

test("Resource monitor: a click on the meters opens the panel, a second closes it", function()
    setup()
    resourceMonitor.tick()
    resourceMonitor.onClick(60)
    assert(panelOpen(), "a click on the meters didn't open the panel")
    local f = resourceMonitor.panel.view:frame()
    -- the item is at x 1000–1084: the panel centred under it, below the menu bar
    assert(math.abs(f.x + f.w / 2 - 1042) < 1 and f.y == 25, "panel not under the item: " .. f.x .. "," .. f.y)
    hs.clickAt(1042, 10)  -- on the item: left to its click callback
    assert(panelOpen(), "a click on the item closed the panel before its callback ran")
    resourceMonitor.onClick(60)
    assert(not panelOpen(), "a second click on the item didn't close the panel")
end)

test("Resource monitor: Esc or a click outside closes the panel, a click inside doesn't", function()
    setup()
    resourceMonitor.tick()
    resourceMonitor.onClick(60)
    local f = resourceMonitor.panel.view:frame()
    hs.clickAt(f.x + f.w / 2, f.y + 100)
    assert(panelOpen(), "a click inside the panel closed it")
    hs.clickAt(f.x + 5, f.y + 100)  -- in the shadow margin: outside the panel
    assert(not panelOpen(), "a click in the shadow margin didn't close it")
    resourceMonitor.onClick(60)
    hs.clickAt(200, 500)
    assert(not panelOpen(), "a click elsewhere didn't close it")
    resourceMonitor.onClick(60)
    hs.typeKey("escape")
    assert(not panelOpen(), "Esc didn't close it")
end)

test("Resource monitor: the panel's buttons act; the page gets its data once loaded", function()
    setup()
    resourceMonitor.tick()
    resourceMonitor.onClick(60)
    assert(#hs.js == 0, "data pushed before the page loaded")
    hs.panelMessage("ready")
    assert(#hs.js == 1 and hs.js[1]:find("^update%("), "no data pushed once the page loaded")
    local zoom = zoomMeeting(true)
    resourceMonitor.tick()
    hs.panelMessage("mic")
    assert(zoom.muted == false, "the panel's mic button didn't unmute")
    assert(panelOpen(), "the mic button closed the panel")
    hs.panelMessage("activity")
    assert(not panelOpen(), "Activity Monitor didn't close the panel")
end)

test("Resource monitor: the panel's data: levels, call state, apps by the app's own name", function()
    setup()
    hs.app("Ghostty", "com.mitchellh.ghostty", 500)
    resourceMonitor.applySysctl("2\n40\ntotal = 0.00M  used = 0.00M  free = 0.00M\n")
    cpuSample(0)
    cpuSample(50)
    local zoom = zoomMeeting(false)
    resourceMonitor.tick()
    _G.hs.execute = function()
        return "  500     1  120.0 102400 ghostty\n  501   500  300.0 204800 zsh\n  600     1  20.0 51200 WindowServer\n", true
    end
    resourceMonitor.onClick(80)  -- the CPU meter, right of the mic and camera
    local d = resourceMonitor.panelData()
    assert(d.mem.level == 1, "memory pressure warn not passed on")
    assert(d.mic == false and d.cam == false, "call state wrong")
    local top = d.top.cpu[1]
    assert(top.name == "Ghostty" and top.count == 2 and top.value == 42,
        "top CPU app should be Ghostty ×2 at 42 % of the Mac (420 % of a core, 10 cores), got " .. top.name .. " " .. top.count .. " " .. top.value)
    assert(d.top.cpu[2].name == "WindowServer", "a process that isn't an app keeps its process name")
    assert(d.top.mem[1].value == 300 * 1024 * 1024, "memory not summed per app")
    zoom.muted = true
end)

-- The panel opened with drift.sh's report as given (nil: none), and its data
local function panelWithDrift(report)
    setup()
    hs.files[".cache/dotfiles/drift.found"] = report
    resourceMonitor.tick()
    resourceMonitor.onClick(60)
    local d, h = resourceMonitor.panelData(), resourceMonitor.panel.view:frame().h
    hs.files[".cache/dotfiles/drift.found"] = nil
    return d, h
end

test("Resource monitor: the panel lists what drift.sh found, and grows to fit", function()
    local _, plain = panelWithDrift(nil)
    local clean, cleanH = panelWithDrift(os.time() .. "\n")
    assert(#clean.drift == 0 and cleanH == plain, "a clean run shows something")
    local d, h = panelWithDrift(os.time() .. "\nDUE\tdotfiles-update\nMISSING\tbat (cat alias)\n")
    assert(#d.drift == 2 and d.drift[1].kind == "DUE" and d.drift[2].text == "bat (cat alias)", "findings not passed on")
    assert(h > plain and h - plain == d.height - clean.height, "the window and the page disagree on the height")
end)

test("Resource monitor: many findings end in a count; an old run says so", function()
    local lines = {}
    for i = 1, 7 do lines[i] = "MISSING\ttool" .. i end
    local d = panelWithDrift(os.time() .. "\n" .. table.concat(lines, "\n") .. "\n")
    assert(#d.drift == 4 and d.drift[3].text == "tool3" and d.drift[4].kind == "+4", "7 findings should be 3 and +4")
    d = panelWithDrift(os.time() - 11 * 86400 .. "\n")
    assert(#d.drift == 1 and d.drift[1].kind == "STALE", "an 11-day-old run isn't reported")
end)

test("Resource monitor: a click on the findings reruns drift.sh in Ghostty", function()
    panelWithDrift(os.time() .. "\nDUE\tdotfiles-update\n")
    hs.panelMessage("drift")
    assert(not panelOpen(), "the panel stayed open")
    local task = hs.tasks[#hs.tasks]
    assert(task.path == "/usr/bin/open" and task.started, "nothing was opened")
end)
