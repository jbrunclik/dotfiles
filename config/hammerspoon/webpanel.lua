-- A popup drawn by a web page in this directory (the launcher, the
-- cheatsheet, the picker): loaded hidden, so showing it only fills it in. The
-- window is borderless, transparent and never takes focus.
--
-- `ready` is cleared by each ask() and set again when the page answers. So
-- it's false while the page loads and stays false once its web process has
-- died: the caller then shows something else and calls load() again.

-- What the window adds around the visible panel for its CSS shadow
local SIDE, TOP, BOTTOM = 24, 8, 48
local dir = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")

-- `onLoad(view)`, optional: the page has loaded. `onMessage(body)`, optional:
-- anything else it posts.
return function(file, onLoad, onMessage)
    local panel = { ready = false }

    function panel.load()
        panel.ready = false
        if panel.view then panel.view:delete() end
        -- Kept in the table so it isn't garbage-collected
        panel.content = hs.webview.usercontent.new("hs"):setCallback(function(message)
            if message.body.action ~= "ready" then
                if onMessage then onMessage(message.body) end
                return
            end
            panel.ready = true
            if onLoad then onLoad(panel.view) end
        end)
        panel.view = hs.webview.new({ x = 0, y = 0, w = 100, h = 100 }, { developerExtrasEnabled = false }, panel.content)
            :windowStyle({ "borderless", "nonactivating" })
            :transparent(true):shadow(false)
            :allowGestures(false):allowNewWindows(false)
            :level(hs.canvas.windowLevels.overlay)
            :behaviorAsLabels({ "canJoinAllSpaces", "transient", "fullScreenAuxiliary" })
            :deleteOnClose(false)
            :url("file://" .. dir .. "/" .. file)
    end

    -- Calls the page's render(data); `answer`, optional, gets what it returns
    function panel.render(data, answer)
        panel.ready = false
        local view = panel.view
        view:evaluateJavaScript("render(" .. hs.json.encode(data) .. ") || true", function(result)
            if not result or view ~= panel.view then return end
            panel.ready = true
            if answer then answer(result) end
        end)
    end

    -- Shows the panel, w × h without its shadow, centred on the main screen
    function panel.place(w, h)
        local f = hs.screen.mainScreen():frame()
        panel.view:frame({ x = f.x + (f.w - w) / 2 - SIDE, y = f.y + (f.h - h) / 2 - TOP,
                           w = w + 2 * SIDE, h = h + TOP + BOTTOM }):show()
    end

    -- Whether a point on screen is on the visible panel, not its shadow
    function panel.contains(p)
        local f = panel.view:frame()
        return p.x >= f.x + SIDE and p.x <= f.x + f.w - SIDE and p.y >= f.y + TOP and p.y <= f.y + f.h - BOTTOM
    end

    panel.load()
    return panel
end
