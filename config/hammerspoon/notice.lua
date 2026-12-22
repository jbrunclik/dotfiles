-- notice(icon, text): short feedback in the middle of the screen, an hs.alert
-- in the launcher's style (designed by Astra). Still hs.alert underneath: an
-- error has to show even when nothing else here works.
-- A new notice replaces the one before, so a burst of presses leaves only the
-- last state; a warning stays its full time and the next goes below it.

local red, peach, blue = "#f38ba8", "#fab387", "#89b4fa"  -- live · warning · on
local lavender, sub = "#b4befe", "#bac2de"                -- just so you know · off
local SIZE = 28

-- Colour, then the strokes as SVG paths (absolute M, L, C, Z only) in a
-- 24 × 24 box: Hammerspoon can't load SF Symbols
local ICONS = {
    mic = { red,
        "M8.5 5.5C8.5 3.57 10.07 2 12 2C13.93 2 15.5 3.57 15.5 5.5L15.5 11C15.5 12.93 13.93 14.5 12 14.5C10.07 14.5 8.5 12.93 8.5 11Z",
        "M5 10.5L5 11C5 14.87 8.13 18 12 18C15.87 18 19 14.87 19 11L19 10.5",
        "M12 18L12 22",
        "M8.5 22L15.5 22",
    },
    mic_off = { sub,
        "M8.5 5.2C8.65 3.4 10.15 2 12 2C13.93 2 15.5 3.57 15.5 5.5L15.5 11C15.5 11.28 15.47 11.55 15.41 11.81",
        "M8.5 8.5L8.5 11C8.5 12.93 10.07 14.5 12 14.5C12.87 14.5 13.67 14.18 14.28 13.65",
        "M5 10.5L5 11C5 14.87 8.13 18 12 18C13.87 18 15.57 17.27 16.82 16.08",
        "M18.42 13.8C18.79 12.94 19 12 19 11L19 10.5",
        "M12 18L12 22",
        "M8.5 22L15.5 22",
        "M2.5 2.5L21.5 21.5",
    },
    headset = { lavender,
        "M3 14L3 11.5C3 6.53 7.03 2.5 12 2.5C16.97 2.5 21 6.53 21 11.5L21 15",
        "M5 11L6.5 11C7.33 11 8 11.67 8 12.5L8 17C8 17.83 7.33 18.5 6.5 18.5L5 18.5C3.9 18.5 3 17.6 3 16.5L3 13C3 11.9 3.9 11 5 11Z",
        "M17.5 11L19 11C20.1 11 21 11.9 21 13L21 16.5C21 17.6 20.1 18.5 19 18.5L17.5 18.5C16.67 18.5 16 17.83 16 17L16 12.5C16 11.67 16.67 11 17.5 11Z",
        "M20.5 18C20.5 20.21 18.71 21.5 16.5 21.5L13.5 21.5",
    },
    speaker = { lavender,
        "M7 2L17 2C18.38 2 19.5 3.12 19.5 4.5L19.5 19.5C19.5 20.88 18.38 22 17 22L7 22C5.62 22 4.5 20.88 4.5 19.5L4.5 4.5C4.5 3.12 5.62 2 7 2Z",
        "M13.5 6.5C13.5 7.33 12.83 8 12 8C11.17 8 10.5 7.33 10.5 6.5C10.5 5.67 11.17 5 12 5C12.83 5 13.5 5.67 13.5 6.5Z",
        "M16.25 14.75C16.25 17.1 14.35 19 12 19C9.65 19 7.75 17.1 7.75 14.75C7.75 12.4 9.65 10.5 12 10.5C14.35 10.5 16.25 12.4 16.25 14.75Z",
        "M10.75 14.75C10.75 14.06 11.31 13.5 12 13.5",
    },
    laptop = { lavender,
        "M4 16.5L4 6C4 4.9 4.9 4 6 4L18 4C19.1 4 20 4.9 20 6L20 16.5",
        "M2 16.5L22 16.5L22 17.5C22 18.88 20.88 20 19.5 20L4.5 20C3.12 20 2 18.88 2 17.5Z",
        "M10 16.5L10.5 17.5L13.5 17.5L14 16.5",
    },
    awake = { blue,
        "M3.5 9L17 9L17 14.5C17 17.54 14.54 20 11.5 20L9 20C5.96 20 3.5 17.54 3.5 14.5Z",
        "M17 10L18.75 10C20.54 10 22 11.46 22 13.25C22 15.04 20.54 16.5 18.75 16.5L16.63 16.5",
        "M6 6C7.6 4.6 4.4 3.4 6 2",
        "M10.25 6C11.85 4.6 8.65 3.4 10.25 2",
        "M14.5 6C16.1 4.6 12.9 3.4 14.5 2",
        "M2.5 22L18 22",
    },
    asleep = { sub,
        "M20.9 14.25C19.71 18.54 15.91 21.5 11.5 21.5C6.25 21.5 2 17.25 2 12C2 7.13 5.67 3.1 10.4 2.56C8.99 4.27 8.29 6.44 8.5 8.64C8.91 12.92 12.71 16.05 16.99 15.64C18.41 15.5 19.76 15.02 20.9 14.25Z",
    },
    calendar = { lavender,
        "M5 5L19 5C20.38 5 21.5 6.12 21.5 7.5L21.5 19C21.5 20.38 20.38 21.5 19 21.5L5 21.5C3.62 21.5 2.5 20.38 2.5 19L2.5 7.5C2.5 6.12 3.62 5 5 5Z",
        "M7 2L7 7",
        "M17 2L17 7",
        "M2.5 10L21.5 10",
        "M7 14L7.5 14",
        "M11.75 14L12.25 14",
        "M16.5 14L17 14",
        "M7 17.5L7.5 17.5",
        "M11.75 17.5L12.25 17.5",
    },
    warning = { peach,
        "M10.27 3.75C11.04 2.42 12.96 2.42 13.73 3.75L22 18C22.77 19.33 21.81 21 20.27 21L3.73 21C2.19 21 1.23 19.33 2 18Z",
        "M12 9L12 13.5",
        "M12 17L12 17.3",
    },
    zoom_off = { sub,
        "M7.5 5L13.5 5C14.88 5 16 6.12 16 7.5L16 12.5",
        "M16 10L21 7C21.44 6.74 22 7.06 22 7.57L22 16.43C22 16.94 21.44 17.26 21 17L19 15.8",
        "M16 16L16 16.5C16 17.88 14.88 19 13.5 19L4.5 19C3.12 19 2 17.88 2 16.5L2 7.5C2 6.12 3.12 5 4.5 5L5 5",
        "M2.5 2.5L21.5 21.5",
    },
    hammer = { lavender,
        "M3 4L8 4L9.5 5.5L13 5.5L14.5 4L16 4C19.5 4 21.5 6.5 22 10C20.5 8.75 18.75 8.25 17 8.5L14.5 10.5L9.5 10.5L8 9L6.5 9L6.5 10.5L3 10.5Z",
        "M10 10.5L9.5 20C9.45 21.1 10.4 22 11.5 22L12.5 22C13.6 22 14.55 21.1 14.5 20L14 10.5",
    },
}
-- Toggled, but Zoom didn't say to what: the mic without the red of a live one
ICONS.mic_unknown = { lavender, table.unpack(ICONS.mic, 2) }

local STYLE = {
    fillColor = { hex = "#282a38" }, strokeColor = { white = 1, alpha = 0.15 }, strokeWidth = 1,
    radius = 18, padding = 16, textFont = ".AppleSystemUIFontDemi", textSize = 19, textColor = { hex = "#cdd6f4" },
    fadeInDuration = 0, fadeOutDuration = 0.15,
}

local function coordinates(path)
    local out, k = {}, SIZE / 24
    for args in path:gmatch("[MLC]([^MLCZ]+)") do
        local n = {}
        for v in args:gmatch("%S+") do table.insert(n, tonumber(v) * k) end
        table.insert(out, #n == 2 and { x = n[1], y = n[2] }
            or { c1x = n[1], c1y = n[2], c2x = n[3], c2y = n[4], x = n[5], y = n[6] })
    end
    return out
end

local images = {}
local function image(name)
    if not images[name] then
        local icon = ICONS[name]
        local c = hs.canvas.new({ x = 0, y = 0, w = SIZE, h = SIZE })
        for i = 2, #icon do
            c:appendElements({ type = "segments", action = "stroke", coordinates = coordinates(icon[i]),
                               closed = icon[i]:sub(-1) == "Z", strokeColor = { hex = icon[1] },
                               strokeWidth = 1.7 * SIZE / 24, strokeCapStyle = "round", strokeJoinStyle = "round" })
        end
        images[name] = c:imageFromCanvas()
        c:delete()
    end
    return images[name]
end

local last  -- the notice a new one replaces
return function(icon, text)
    assert(ICONS[icon], "no notice icon " .. tostring(icon))
    if last then hs.alert.closeSpecific(last, 0) end
    local id = hs.alert.showWithImage(text, image(icon), STYLE)
    last = icon ~= "warning" and id or nil
end
