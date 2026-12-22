-- A popup drawn by a web page in this directory (the launcher, the
-- cheatsheet): loaded once, hidden, so showing it only fills it in. The
-- window is borderless, transparent and never takes focus.
--
-- `ready` is cleared by each ask() and set again when the page answers. So
-- it's false while the page loads and stays false once its web process has
-- died: the caller then shows something else and calls load() again.

-- What the window adds around the visible panel for its CSS shadow
local SIDE, TOP, BOTTOM = 24, 8, 48
local dir = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")

-- `onLoad(view)`, optional: the page has loaded
return function(file, onLoad)
    local panel = { ready = false }

    function panel.load()
        panel.ready = false
        if panel.view then panel.view:delete() end
        -- Kept in the table so it isn't garbage-collected. The page posts one
        -- message, when it has loaded.
        panel.content = hs.webview.usercontent.new("hs"):setCallback(function()
            if onLoad then onLoad(panel.view) end
            panel.ready = true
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

    panel.load()
    return panel
end
