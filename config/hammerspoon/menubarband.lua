-- Dark menu bar. macOS 26's menu bar is transparent, so a bright wallpaper
-- shows through it. Instead of an app, draw a Catppuccin Crust band, exactly the
-- menu bar's height, into a copy of the wallpaper and set that copy.
--   * The original wallpaper is never touched; copies live in a cache folder.
--     Its path is kept in hs.settings so the band can be redrawn for another
--     display or size.
--   * Drawn at the screen's pixel size with "fill" scaling, like macOS's own
--     "Fill Screen", so the result lines up exactly.
--   * Event-driven, no polling: re-checked on load, on display changes
--     (resolution, switching screens), on wake, and when the wallpaper changes —
--     macOS records each choice in its wallpaper store, which is watched. Our
--     own wallpaper change fires that too; the check then finds nothing to do.

return function(after)
    local BAND_DIR = os.getenv("HOME") .. "/Library/Caches/dotfiles-menubar-band"
    -- Catppuccin Crust, the same near-black as the wallpaper's darkest parts and
    -- Ghostty, so the band has no visible edge
    local BAND_COLOR = "11111b"
    -- One pixel of it, stretched over the menu bar. A canvas fill isn't sRGB: it
    -- came out #161523, a visible step lighter than the wallpaper; an image is exact
    local BAND_PIXEL = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVQI12MQFJQGAAB0AD5bcsMPAAAAAElFTkSuQmCC"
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
        local color = BAND_COLOR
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
                { type = "image", image = hs.image.imageFromURL(BAND_PIXEL), imageScaling = "scaleToFit",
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
end
