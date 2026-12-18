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
    _G.hs.timer.doAfter(seconds, function() end)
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
