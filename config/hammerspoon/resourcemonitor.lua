-- Resource monitor: CPU and memory in the menu bar, details on click.
-- The bar shows each as a number in a small meter, styled like AlDente's
-- battery beside it (monIcon) — a 16 pt sparkline can't be read at a
-- glance; the graphs live in the panel. Fixed width (95 pt), laid out for
-- "100", so it never jitters.
--   * Calm is Mocha's Text on Overlay 1; colour means load. CPU turns Peach at ≥70 % and Red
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
--     Crust on the Dell (menubarband.lua).

return function(configDir, ansiKeys, zoom)
    local types = hs.eventtap.event.types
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
    -- DIMM) and a 23 × 12 pt pill with no outline — an Overlay 1 body (on
    -- Overlay 0 the digits were harder to read, and CPU's are mostly on it), the load
    -- in Text from the left with a straight edge, and the number cut out of
    -- both, so the menu bar shows through. The colours are Mocha's, not
    -- AlDente's translucent white: ours follow the palette. (An outlined 21 × 13 pill with white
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
    local MON_H, PILL_W, PILL_H, GLYPH_W, MON_GAP = 22, 23, 12, 11, 18
    local MON_BLOCK = GLYPH_W + 2 + PILL_W
    local MON_GLYPH = { hex = "#bac2de" }                                -- Subtext 1
    local MON_BODY, MON_LOAD = { hex = "#7f849c" }, { hex = "#cdd6f4" }  -- Overlay 1, Text
    local MON_FONT = { name = ".AppleSystemUIFontMedium", size = 10, cut = 0.85 }

    -- The glyphs before the pills: a chip for CPU, a DIMM for memory (its notch
    -- off-centre, as on a real stick: that's what keeps it from reading as a
    -- battery). Hammerspoon can't load SF Symbols, so they're drawn here, on
    -- whole and half points to stay crisp at 2×. `x`, `y`: the box's top left.
    local function glyph(c, kind, x, y)
        local function line(x1, y1, x2, y2, width)
            c:appendElements({ type = "segments", action = "stroke", strokeWidth = width or 1,
                               strokeColor = MON_GLYPH, strokeCapStyle = "butt",
                               coordinates = { { x = x + x1, y = y + y1 }, { x = x + x2, y = y + y2 } } })
        end
        local function rect(rx, ry, w, h, r, fill)
            c:appendElements({ type = "rectangle", action = fill and "fill" or "stroke", strokeWidth = 1,
                               strokeColor = MON_GLYPH, fillColor = MON_GLYPH,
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
    -- loaded meter; off is the meters' grey body with the glyph struck through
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
    -- camera is in use. The meters always show, in a meeting too (146 pt with
    -- both pills): hiding calm ones to save width was tried, and the usage was
    -- missed.
    -- The empty margins at the ends even out the menu bar: without them the gap
    -- to AlDente was 14 pt beside gaps of 17.5 and 18.5 (measured on a
    -- screenshot). Left, a pill needs more than the chip, drawn 2 pt inside its box.
    -- The meters are as far apart as the menu bar's icons (MON_GAP): AlDente's
    -- battery reads as a third one in the row, so 6 pt between them looked off.
    local MARGIN_PILL, MARGIN_CHIP, MARGIN_RIGHT = 3, 1, 4
    local CALL_GAP = MON_GAP - 2  -- before the chip: its 2 pt inside the box
    local function monLayout(mic, cam)
        local meeting = mic ~= nil
        local parts, x = {}, (meeting or cam) and MARGIN_PILL or MARGIN_CHIP
        local function add(kind, w, gap)
            if #parts > 0 then x = x + gap end
            table.insert(parts, { kind = kind, x = x })
            x = x + w
        end
        if meeting then add("mic", SEG_W, SEG_GAP) end
        if cam or meeting then add("cam", SEG_W, SEG_GAP) end
        add("cpu", MON_BLOCK, CALL_GAP)
        add("mem", MON_BLOCK, MON_GAP)
        return parts, x + MARGIN_RIGHT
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

    -- drift.sh in a Ghostty window of its own, as btop above; it stays until a
    -- key is pressed. Bash's login shell brings the PATH drift.sh needs.
    local function openDrift()
        hs.task.new("/usr/bin/open", nil, { "-na", "Ghostty.app", "--args",
            "--quit-after-last-window-closed=true", "-e", "/opt/homebrew/bin/bash", "-lc",
            "'" .. configDir .. "/../../drift.sh'; read -rsn1 -p 'Any key closes this. '" }):start()
    end

    -- What the last full drift.sh run found, for the panel: a list of
    -- { kind, text }, at most DRIFT_ROWS long (the last then says how many
    -- more). Empty when all was well, or it never ran. The file: the run's
    -- time, then "<kind><tab><text>" lines. A weekly job that stopped running
    -- would look like good news, so a run older than 10 days is a finding too.
    local DRIFT_FILE = os.getenv("HOME") .. "/.cache/dotfiles/drift.found"
    local DRIFT_ROWS, DRIFT_ROW_H = 4, 20
    local function readDrift()
        local f = io.open(DRIFT_FILE, "r")
        if not f then return {} end
        local text = f:read("a")
        f:close()
        local found = {}
        local days = math.floor((os.time() - (tonumber(text:match("^%d+")) or 0)) / 86400)
        if days > 10 then
            table.insert(found, { kind = "STALE", text = "drift.sh last ran " .. days .. " days ago" })
        end
        for kind, what in text:gmatch("([^\n\t]+)\t([^\n]+)") do
            table.insert(found, { kind = kind, text = what })
        end
        if #found > DRIFT_ROWS then
            local more = #found - DRIFT_ROWS + 1
            while #found >= DRIFT_ROWS do table.remove(found) end
            table.insert(found, { kind = "+" .. more, text = "more" })
        end
        return found
    end

    -- The panel a click on the item opens: AlDente's panel language (designed
    -- by Astra), drawn by monitor-panel.html in a borderless, transparent
    -- webview under the item. A native menu can't look like that: it takes rows
    -- of text and small images only. Lua sends it everything below every 2 s
    -- while it's open (and one `ps` with it, async); it sends clicks back.
    -- It never takes focus, like a menu: Esc, A and B come from an event tap,
    -- and a click anywhere else closes it.
    local PANEL_W, PANEL_H = 392, 522  -- PANEL_H: without the drift tile
    -- The window is larger than the panel by the panel's CSS shadow (the window
    -- has none of its own); a click in that margin counts as outside
    local PANEL_SIDE, PANEL_TOP, PANEL_BOTTOM = 24, 8, 48
    local panel = { shown = false, ready = false, drift = {} }
    -- The drift tile adds its rows, its padding and border, and the gap above
    local function panelHeight()
        return PANEL_H + (#panel.drift > 0 and #panel.drift * DRIFT_ROW_H + 16 + 10 or 0)
    end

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
        -- ps counts 100 % per core, so an app's processes add up past 1000 %:
        -- shown as a share of the whole Mac, like the CPU number above the list
        local topCPU, cores = panelTop("cpu", apps), hs.host.cpuUsageTicks().n
        for _, app in ipairs(topCPU) do app.value = app.value / cores end
        return {
            cpu = { pct = mon.cpu[#mon.cpu] or 0, user = mon.cpuUser or 0, sys = mon.cpuSystem or 0,
                    level = mon.cpuLevel, history = mon.cpu },
            mem = { pct = mon.mem[#mon.mem] or 0, used = mon.memUsed or 0, total = mon.memTotal or 1,
                    level = mon.memLevel, history = mon.mem, app = parts.app, wired = parts.wired,
                    compressed = parts.compressed, swap = mon.swapUsed, swapGrowing = swapGrowing() },
            mic = mon.mic,  -- nil outside a Zoom meeting, else whether it's muted
            cam = mon.cam == true,
            drift = panel.drift, height = panelHeight(),
            top = { cpu = topCPU, mem = panelTop("mem", apps) },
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
        drift = function() closePanel(); openDrift() end,
        mic = function() if mon.mic ~= nil then zoom.toggleMute() end end,
        camera = function() if mon.mic ~= nil then zoom.setVideo(mon.cam == true) end end,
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
        panel.drift = readDrift()  -- once per opening: the window is sized for it
        local w, h = PANEL_W + 2 * PANEL_SIDE, panelHeight() + PANEL_TOP + PANEL_BOTTOM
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

    -- The mic state, read live from Zoom's toolbar (zoom.isMuted): nil when Zoom
    -- isn't running or not in a meeting. Each tick, and right after a Hyper+M
    -- toggle shows, so the segment follows a press as soon as Zoom does.
    function resourceMonitor.refreshMic()
        mon.mic = zoom.isMuted()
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
        mon.mic = zoom.isMuted()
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
        x = x - MARGIN_PILL  -- a meeting always starts with a pill
        if mon.mic ~= nil and x < SEG_W + SEG_GAP / 2 then
            zoom.toggleMute()
            return true
        end
        if mon.mic ~= nil and x < 2 * SEG_W + 2 * SEG_GAP then
            zoom.setVideo(mon.cam == true)  -- red pill: stop; dim pill: start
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
end
