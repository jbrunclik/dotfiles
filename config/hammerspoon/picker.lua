-- A search line and a list in the launcher's style (picker-panel.html,
-- designed by Astra): Hyper+G's windows, and the meetings when two start at
-- once, and Hyper+9's Claude sessions. Type to filter, arrows or Ctrl+N/P move, Return or a click picks,
-- Cmd+1–9 pick directly, Esc or a click elsewhere closes.
--
-- The page only draws; the query, the filter and the selection are here. The
-- window never takes focus, so keys come from an event tap that runs, and
-- swallows them, only while it's open. It's used a few times a month, so the
-- page is loaded on the first use (0.3 s), not at startup, and then stays
-- (0.1 s). Keys count from the first moment, and if the page isn't up in a second,
-- hs.chooser takes over with what was typed.
--
--   picker.open(title, choices, fn)  choices: { text, sub, bundleID, … };
--                                    fn gets the one picked
--                                    choices nil: they come later, by fill.
--                                    Keys count meanwhile, Return included
--   picker.fill(list, choices)       list: what open returned. nil closes it;
--                                    false if it's no longer up
--   picker.close()                   true if it was open
--   picker.toggled(title)            closes it; true if it was this list

local types = hs.eventtap.event.types
local KEY = { esc = 53, enter = 36, padEnter = 76, delete = 51, down = 125, up = 126, tab = 48, n = 45, p = 35 }
local DIGITS = { [18] = 1, [19] = 2, [20] = 3, [21] = 4, [23] = 5, [22] = 6, [26] = 7, [28] = 8, [25] = 9 }

-- Lowercase, and without Czech accents, so "cestina" finds "Čeština"
-- (string.lower only knows ASCII)
local PLAIN = {}
for plain, accented in pairs({ a = "áÁäÄ", c = "čČ", d = "ďĎ", e = "éÉěĚ", i = "íÍ", n = "ňŇ", o = "óÓöÖ",
                               r = "řŘ", s = "šŠ", t = "ťŤ", u = "úÚůŮüÜ", y = "ýÝ", z = "žŽ" }) do
    for _, code in utf8.codes(accented) do PLAIN[utf8.char(code)] = plain end
end
local function fold(s) return (s:lower():gsub("[\xC2-\xF4][\x80-\xBF]*", PLAIN)) end

return function(webPanel)
    local picker = {}
    local panel  -- the page, from the first use on
    -- While it's up: { title, choices, fn, query, rows, selected, tap, … }.
    -- Its timers are in it too: nothing else keeps them from being collected
    local open

    -- The choices with every word of the query somewhere in their text or sub
    local function filter()
        open.rows, open.selected = {}, 1
        for _, c in ipairs(open.choices) do
            local text, all = fold(c.text .. " " .. c.sub), true
            for word in fold(open.query):gmatch("%S+") do all = all and text:find(word, 1, true) ~= nil end
            if all then table.insert(open.rows, c) end
        end
    end

    local function data()
        local rows = {}
        for i, c in ipairs(open.rows) do
            rows[i] = { icon = c.bundleID, text = c.text, sub = c.sub, dot = c.dot, n = i <= 9 and i or nil }
        end
        local icons
        if not open.shown then  -- the page keeps them from the first call
            icons = {}
            for _, c in ipairs(open.choices) do
                if c.bundleID and not icons[c.bundleID] then
                    local img = hs.image.imageFromAppBundle(c.bundleID)
                    icons[c.bundleID] = img and img:setSize({ w = 72, h = 72 }, true):encodeAsURLString()
                end
            end
        end
        return { title = open.title, query = open.query, selected = open.selected, total = #open.choices,
                 rows = rows, icons = icons }
    end

    -- One call to the page at a time: keys typed meanwhile are drawn together
    local function draw()
        if open.loading then return end
        if not panel.ready then open.stale = true return end
        open.stale = false
        local this = open
        panel.render(data(), function(size)
            if this ~= open then return end
            if not this.shown then
                this.shown = true
                panel.place(size.w, size.h)
            end
            if this.stale then draw() end
        end)
    end

    function picker.close()
        if not open then return false end
        open.tap:stop()
        panel.view:hide()
        open = nil
        return true
    end

    local function pick(i)
        if open.loading then open.enter = i return end  -- once they're here
        local choice, fn = open.rows[i], open.fn
        if not choice then return end
        picker.close()
        fn(choice)
    end

    local function move(by)
        if #open.rows > 0 then open.selected = (open.selected - 1 + by) % #open.rows + 1 end
        draw()
    end
    local function search(query)
        open.query = query
        filter()
        draw()
    end

    -- True swallows the event
    local function onEvent(e)
        if e:getType() ~= types.keyDown then
            if open.shown and not panel.contains(e:location()) then picker.close() end
            return false
        end
        local m, code = e:getFlags(), e:getKeyCode()
        if code == KEY.esc then picker.close()
        elseif code == KEY.enter or code == KEY.padEnter then pick(open.selected)
        elseif code == KEY.down or (code == KEY.tab and not m.shift and not m.cmd) or (m.ctrl and code == KEY.n) then move(1)
        elseif code == KEY.up or (code == KEY.tab and not m.cmd) or (m.ctrl and code == KEY.p) then move(-1)
        elseif code == KEY.delete then
            search((m.cmd and "") or (m.alt and open.query:gsub("%s*%S+%s*$", ""))
                or open.query:sub(1, (utf8.offset(open.query, -1) or 1) - 1))
        elseif m.cmd and DIGITS[code] then pick(DIGITS[code])
        elseif m.cmd or m.ctrl then  -- another shortcut: it's for the app or macOS
            picker.close()
            return false
        else
            local typed = e:getCharacters() or ""
            -- Not control characters, nor the private-use ones F-keys and Home send
            if typed ~= "" and not typed:find("%c") and not typed:find("^\xEF[\x9C-\xA3]") then search(open.query .. typed) end
        end
        return true
    end

    -- hs.chooser, for when the page didn't come up
    local function openChooser()
        panel.ready = false  -- loaded again next time
        local choices, fn, query, rows = open.choices, open.fn, open.query, {}
        picker.close()
        for i, c in ipairs(choices) do
            rows[i] = { text = c.text, subText = c.sub, index = i,
                        image = c.bundleID and hs.image.imageFromAppBundle(c.bundleID) }
        end
        -- Global so it isn't garbage-collected while it's up
        pickerChooser = hs.chooser.new(function(row) if row then fn(choices[row.index]) end end)
        pickerChooser:searchSubText(true):choices(rows):rows(math.min(#rows, 10)):query(query):show()
    end

    -- The page has a second to come up
    local function expectPage(this)
        this.timer = hs.timer.doAfter(1, function() if this == open and not this.shown then openChooser() end end)
    end

    -- `late`, optional: choices to be filled in didn't come within 3 s, and
    -- the picker has closed rather than go on swallowing keys
    function picker.open(title, choices, fn, late)
        picker.close()
        local this = { title = title, choices = choices or {}, loading = not choices, fn = fn, query = "" }
        open = this
        filter()
        this.tap = hs.eventtap.new({ types.keyDown, types.leftMouseDown, types.rightMouseDown }, onEvent):start()
        if not panel then
            panel = webPanel("picker-panel.html", function() if open then draw() end end,
                function(message) if open then pick(math.tointeger(message.index)) end end)  -- a click on a row
        elseif panel.ready then
            draw()
        else  -- it stopped answering
            panel.load()
        end
        if not this.loading then
            expectPage(this)
        else
            this.timer = hs.timer.doAfter(3, function()
                if this ~= open then return end
                picker.close()
                if late then late() end
            end)
        end
        return this
    end

    function picker.fill(this, choices)
        if this ~= open then return false end
        if not choices then return picker.close() end
        this.timer:stop()
        this.choices, this.loading = choices, false
        filter()
        if this.enter then
            pick(this.enter)
        else
            expectPage(this)
            draw()
        end
        return true
    end

    function picker.toggled(title)
        local same = open ~= nil and open.title == title
        picker.close()
        return same
    end

    -- For the tests and `hs -c`: nil when closed
    function picker.state()
        if not open then return nil end
        local texts = {}
        for i, c in ipairs(open.rows) do texts[i] = c.text end
        return { query = open.query, selected = open.selected, rows = texts, shown = open.shown == true, view = panel.view }
    end

    return picker
end
