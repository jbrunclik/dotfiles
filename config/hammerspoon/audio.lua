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

return function(bindHyper, notice)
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
end
