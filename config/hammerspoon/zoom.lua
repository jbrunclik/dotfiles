-- Zoom from any app: mute (Hyper+M, the Any key), video, and joining the meeting
-- about to begin (Hyper+Return). Returns what the menu bar monitor uses.

return function(bindHyper, bindPlain, getApp, launchApp, BUNDLE_IDS, notice, after)
    -- Zoom mute state from the call toolbar's mic button (AXIdentifier "audio"),
    -- which offers the opposite action: "Unmute my audio" means muted. Not the
    -- AXTabGroups: there is one per participant tile, and the first is usually
    -- someone else's (your own tile is fastest to update, but finding it means
    -- knowing your display name). Both the button and the Meeting menu lag a
    -- toggle by ~1.2 s.
    local function isZoomMuted()
        local zoom = getApp("zoom.us")
        if not zoom then return nil end
        local axApp = hs.axuielement.applicationElement(zoom)
        axApp:setTimeout(0.25)  -- also read every 2 s by the menu bar monitor: a hung Zoom mustn't stall it
        for _, win in ipairs(axApp:childrenWithRole("AXWindow")) do
            for _, button in ipairs(win:childrenWithRole("AXButton")) do
                if button:attributeValue("AXIdentifier") == "audio" then
                    local desc = button:attributeValue("AXDescription") or ""
                    if desc:find("^Unmute") then return true end
                    if desc:find("^Mute") then return false end
                end
            end
        end
        -- Toolbar not exposed: fall back to the menu
        if zoom:findMenuItem({ "Meeting", "Unmute audio" }) then return true end
        if zoom:findMenuItem({ "Meeting", "Mute audio" }) then return false end
        return nil -- not in a meeting
    end

    -- Toggle Zoom mute from any app, without switching focus.
    -- Zoom reports a toggle ~1.2 s late (button and menu alike), so a quick
    -- double press would read a stale state. Presses before the alert are one
    -- burst: its first press's state plus the press count gives the state to
    -- expect, and only the last press reports, once Zoom shows it. The burst
    -- lives only until that alert; nothing outlives it.
    -- The first look comes MUTE_SETTLE after the last press: sooner, a double
    -- press "confirmed" its expected state from Zoom's stale display before
    -- either toggle showed, and the burst ended under a press still to come.
    local MUTE_SETTLE = 1.0
    local muteBurst = nil
    local function toggleZoomMute()
        local zoom = getApp("zoom.us")
        if not zoom then
            notice("zoom_off", "Zoom not running")
            return
        end
        -- Not `muteBurst and muteBurst.start or …`: a burst that started unmuted
        -- has start == false, which that idiom would replace with a fresh read
        local before
        if muteBurst then before = muteBurst.start else before = isZoomMuted() end
        if not (zoom:selectMenuItem({ "Meeting", "Unmute audio" }) or
                zoom:selectMenuItem({ "Meeting", "Mute audio" })) then
            notice("warning", "Not in a meeting")
            return
        end
        muteBurst = { start = before, presses = (muteBurst and muteBurst.presses or 0) + 1 }
        local burst = muteBurst
        local expected = before
        if before ~= nil and burst.presses % 2 == 1 then expected = not before end
        local tries = 0
        local function announce()
            if muteBurst ~= burst then return end -- a later press reports instead
            local muted = isZoomMuted()
            tries = tries + 1
            if (expected == nil or muted ~= expected) and tries < 40 then
                after(0.1, announce)
                return
            end
            muteBurst = nil
            if resourceMonitor then resourceMonitor.refreshMic() end
            if muted == true then
                notice("mic_off", "Muted")
            elseif muted == false then
                notice("mic", "Unmuted")
            else
                notice("mic_unknown", "Toggled")
            end
        end
        after(MUTE_SETTLE, announce)
    end
    bindHyper("m", "Zoom", "zoom-mute", "Mute / unmute (from any app)", toggleZoomMute)

    -- Stop (`stop` true) or start Zoom's video, as the menu bar monitor's
    -- camera pill does: the Meeting menu, like mute (its titles in Zoom's
    -- en.lproj: "Stop video" / "Start video"). One direction only, never a blind
    -- toggle: the pill is red when *any* app has a camera on, and a click meant
    -- to stop the camera must never start Zoom's. No alert on success: the pill
    -- and macOS's own indicator show the result.
    local function setZoomVideo(stop)
        local zoom = getApp("zoom.us")
        if zoom and zoom:selectMenuItem({ "Meeting", stop and "Stop video" or "Start video" }) then return true end
        if zoom and stop and zoom:findMenuItem({ "Meeting", "Start video" }) then
            notice("warning", "Zoom's video is off: another app has the camera")
        else
            notice("warning", "Not in a meeting")
        end
        return false
    end
    bindPlain("f18", "Any", "Zoom", "zoom-mute-any", "Mute / unmute (Model 100 Any key → F18)", toggleZoomMute)

    -- Hyper+Return = start / join the meeting that's about to begin, from any app.
    -- The work calendar isn't in macOS Calendar, but Zoom's home window has it: its
    -- calendar sidebar is a web view whose cards are readable through AX, and
    -- about 10 minutes before a Zoom meeting (once it's under way too) the card
    -- gains a button titled "Start" (you host) or "Join" — for any meeting link,
    -- not only Zoom's: Join on a Teams meeting opens it in the browser. The cards
    -- with that button are the candidates, minus meetings that have already ended
    -- (a finished meeting still open in Zoom keeps its button), never brought back
    -- even when that leaves none: this joins a call. The one whose start
    -- is nearest to now wins — at 16:29, the 16:30 meeting beats the one running
    -- since 16:00, which you're presumably in. Only starts within 5 minutes of
    -- each other ask (a picker, soonest first), and so does a card whose time
    -- can't be read, even alone; none → say so. A hidden Zoom is unhidden first (its windows are invisible
    -- to AX until then); a quit one is launched, and its sidebar takes ~9 s to load.
    local function zoomMeetingCards()
        local zoom = getApp("zoom.us")
        if not zoom then return {} end
        local ax = hs.axuielement.applicationElement(zoom)
        ax:setTimeout(1)
        local cards = {}
        local function walk(e, depth)
            if depth > 16 then return end
            local children = e:attributeValue("AXChildren") or {}
            if e:attributeValue("AXRole") == "AXGroup" then
                local name, button
                for _, c in ipairs(children) do
                    local role = c:attributeValue("AXRole")
                    if role == "AXStaticText" and not name then name = c:attributeValue("AXValue") end
                    if role == "AXButton" then
                        local t = c:attributeValue("AXTitle")
                        if t == "Start" or t == "Join" then button = c end
                    end
                end
                if button then
                    -- The card's own title reads "<name> In 6 min … 15:30 - 15:55 …"
                    table.insert(cards, { name = name or "?", detail = e:attributeValue("AXTitle") or "", button = button })
                    return
                end
            end
            for _, c in ipairs(children) do walk(c, depth + 1) end
        end
        for _, w in ipairs(ax:attributeValue("AXWindows") or {}) do walk(w, 0) end
        return cards
    end
    -- The card's title is its screen-reader text: "<name> <status> [Repeating
    -- event Repeating event] 15:30 - 15:55 Organizer: … press Tab for more
    -- options…". Status is "In 8 min", "Now" or a date. Pull out status and times,
    -- drop meetings that ended, keep the nearest. Returns the cards and whether to
    -- ask even for one (no time could be read, so nearness wasn't checked).
    local function chooseMeetings(found, nowMin)
        -- Minutes since midnight from "15:30" or "3:30 PM"; nil if it doesn't parse
        local function minutes(h, m, ampm)
            h, m = tonumber(h), tonumber(m)
            ampm = (ampm or ""):upper()
            if ampm == "PM" and h < 12 then h = h + 12 elseif ampm == "AM" and h == 12 then h = 0 end
            return h * 60 + m
        end
        local open = {}
        for _, c in ipairs(found) do
            -- Lua patterns match bytes, so a class can't hold a multibyte en or em
            -- dash: turn them into hyphens first
            local rest = c.detail:sub(#c.name + 2):gsub("\u{2013}", "-"):gsub("\u{2014}", "-")
            local sh, sm, sap, eh, em, eap =
                rest:match("(%d%d?):(%d%d)%s*([AaPp]?[Mm]?)%s*[-–]%s*(%d%d?):(%d%d)%s*([AaPp]?[Mm]?)")
            c.status = rest:match("^(.-) Repeating event") or rest:match("^(.-) %d%d?:%d%d") or ""
            c.start = sh and minutes(sh, sm, sap ~= "" and sap or eap)
            local ending = eh and minutes(eh, em, eap)
            c.time = c.start and string.format("%02d:%02d – %02d:%02d", c.start // 60, c.start % 60, ending // 60, ending % 60) or ""
            -- Over = ended earlier today. Not over: an end before the start (it
            -- runs past midnight), or a start in the next 12 hours counting across
            -- midnight (at 23:58, 00:05–00:30 is tonight's, not this morning's)
            local upcoming = c.start and (c.start - nowMin) % 1440 < 720
            if not ending or ending < c.start or ending > nowMin or upcoming then table.insert(open, c) end
        end
        local timed = {}
        for _, c in ipairs(open) do
            if c.start then
                -- Around the clock: at 23:58 a 00:05 start is 7 minutes away
                local d = math.abs(c.start - nowMin)
                c.distance = math.min(d, 1440 - d)
                table.insert(timed, c)
            end
        end
        -- No card's time parsed: offer them all, in the picker, rather than nothing
        if #timed == 0 then return open, #open > 0 end
        table.sort(timed, function(a, b) return a.distance < b.distance end)
        -- Keep the nearest, plus any about as near (genuinely simultaneous starts)
        local picked = {}
        for _, c in ipairs(timed) do
            if c.distance - timed[1].distance < 5 then table.insert(picked, c) end
        end
        table.sort(picked, function(a, b) return a.start < b.start end)
        return picked, false
    end
    local function meetingCandidates()
        local now = os.date("*t")
        return chooseMeetings(zoomMeetingCards(), now.hour * 60 + now.min)
    end
    -- Global so `hs -c` can show what Hyper+Return would do, without pressing.
    -- Tests pass made-up cards ({ name, detail } — detail as the card title reads)
    -- and minutes since midnight instead of the live Zoom window and clock.
    function zoomJoinableMeetings(cards, nowMin)
        local picked, ask
        if cards then picked, ask = chooseMeetings(cards, nowMin) else picked, ask = meetingCandidates() end
        if #picked == 0 then return "none" end
        local out = {}
        for _, c in ipairs(picked) do
            table.insert(out, string.format("%s (%s · %s)", c.name, c.status, c.time))
        end
        return ((#picked > 1 or ask) and "picker: " or "press: ") .. table.concat(out, " | ")
    end

    local function pressMeeting(cards, ask)
        if #cards == 1 and not ask then
            cards[1].button:performAction("AXPress")
            return
        end
        local choices = {}
        for i, c in ipairs(cards) do
            choices[i] = { text = c.name, sub = c.status .. " · " .. c.time, bundleID = BUNDLE_IDS["zoom.us"], button = c.button }
        end
        picker.open("Meetings", choices, function(choice) choice.button:performAction("AXPress") end)
    end

    local function joinNextMeeting()
        local zoom = getApp("zoom.us")
        if zoom and zoom:isHidden() then zoom:unhide() end
        if zoom then
            local cards, ask = meetingCandidates()
            if #cards > 0 then pressMeeting(cards, ask) return end
            if #zoom:allWindows() > 0 then
                notice("calendar", "No Zoom meeting starting soon")
                return
            end
        end
        -- Not running, or no home window: open it and wait for the sidebar
        launchApp("zoom.us")
        local deadline, cards, ask = hs.timer.secondsSinceEpoch() + 15, {}, false
        hs.timer.waitUntil(function()
            cards, ask = meetingCandidates()
            return #cards > 0 or hs.timer.secondsSinceEpoch() > deadline
        end, function()
            if #cards > 0 then pressMeeting(cards, ask) else notice("calendar", "No Zoom meeting starting soon") end
        end, 0.5)
    end
    bindHyper("return", "Zoom", "zoom-join", "Start / join the meeting about to begin", joinNextMeeting)

    return { isMuted = isZoomMuted, toggleMute = toggleZoomMute, setVideo = setZoomVideo }
end
