-- unread(bundleID, fn): how many unread mails a browser's Gmail tabs show.
-- fn gets the number, or nil when no tab can say. Read from the tab titles
-- ("Inbox (3) - you@example.com - …") by AppleScript: no Google credentials,
-- and only the number is kept. The browser must be running: telling an app
-- that isn't would launch it. macOS asks once per browser to allow it.

-- Only Gmail's tabs leave the script. A process of its own: it takes 0.13 s,
-- and a browser that hangs mustn't take Hammerspoon with it.
local SCRIPT = [[
set out to ""
set sep to character id 9
tell application id "%s"
    repeat with w in windows
        set us to URL of tabs of w
        set ts to title of tabs of w
        repeat with i from 1 to count of us
            if item i of us starts with "https://mail.google.com/" then ¬
                set out to out & item i of us & sep & item i of ts & linefeed
        end repeat
    end repeat
end tell
return out
]]

-- "<url>\t<title>" lines → the number, or nil. Only a tab showing the inbox
-- can say: with a message open, the title is its subject. The word before
-- the number depends on the account's language, so it isn't looked at. An
-- inbox open in two tabs counts once; several accounts add up.
local function parse(out)
    local accounts = {}
    for url, title in (out or ""):gmatch("([^\t\n]+)\t([^\n]+)") do
        local view = url:match("#(.*)$")
        local label = title:match("^(.-) %- %S+@%S+")  -- not there while it loads
        if label and (view == nil or view == "" or view == "inbox") then
            local account = url:match("/mail/u/(%d+)") or "0"
            -- Thousands may be split by a comma, a dot or a (no-break) space
            local digits = label:match("%((%d[%d., \u{A0}\u{202F}]*)%)$") or "0"
            local count = tonumber((digits:gsub("%D", "")))
            accounts[account] = math.max(accounts[account] or 0, count)
        end
    end
    local total
    for _, count in pairs(accounts) do total = (total or 0) + count end
    return total
end

-- One read per browser at a time: while macOS's permission prompt waits for
-- an answer, so does the script
local reading = {}

return function(bundleID, fn)
    if reading[bundleID] then return end
    reading[bundleID] = hs.task.new("/usr/bin/osascript", function(_, out)
        reading[bundleID] = nil
        fn(parse(out))
    end, { "-e", SCRIPT:format(bundleID) })
    reading[bundleID]:start()
end
