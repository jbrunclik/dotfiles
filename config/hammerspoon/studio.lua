-- Studio: the living room and kitchen covers and lights (Shelly Gen4, local
-- HTTP RPC, no credentials), from the Model 100's Studio layer (Fn+Y locks
-- it; keyboardio-layers). Its keys send Ctrl+Option+Cmd + F13–F20, one
-- column per room: light, cover up, preset, cover down. The devices'
-- addresses stay out of this public repo, in STUDIO_FILE: one
-- "<role> <host>" per line, the roles being living-light, living-cover,
-- kitchen-light, kitchen-cover. Re-read per press, so edits apply at once.

return function(notice)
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
end
