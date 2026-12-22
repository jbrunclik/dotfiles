-- URL router. Hammerspoon is the default browser and sends each link opened
-- from another app (Slack, Notion, Zoom, mail, the terminal) to a browser:
-- hosts on the machine-local work list open in Chrome's Work profile, the rest
-- in Dia. The list stays out of this public repo; without it everything goes
-- to Dia. A line with a dot matches that domain and its subdomains, a word
-- without one any host containing it, and either followed by /path only URLs
-- under that path. Re-read per link, so edits apply at once.

return function(getApp, BUNDLE_IDS)
    local WORK_DOMAINS_FILE = os.getenv("HOME") .. "/.config/url-router/work.local"
    -- Chrome's folder for the Work profile ("Default" here: chrome://version shows it)
    local CHROME_WORK_PROFILE = "Default"
    local CHROME_BINARY = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

    -- A rule with a slash also needs the path to start with what follows the
    -- host: `slack.com/openid/` is Slack's sign-in redirect, which Slack puts in
    -- front of links into apps that sign in through it (Jira) — the destination
    -- isn't in the URL, so the redirect itself has to count as work.
    local function isWorkURL(host, path)
        local f = io.open(WORK_DOMAINS_FILE, "r")
        if not f or not host then return false end
        host, path = host:lower(), (path or "/"):lower()
        for line in f:lines() do
            local rule = line:gsub("#.*", ""):match("^%s*(.-)%s*$"):lower()
            if rule ~= "" then
                local domain, prefix = rule:match("^([^/]+)(/.*)$")
                domain = domain or rule
                local hit
                if domain:find("%.") then
                    hit = host == domain or host:sub(-#domain - 1) == "." .. domain
                else
                    hit = host:find(domain, 1, true) ~= nil
                end
                -- The "/" because urlParts drops one at the end of a path, and
                -- a rule for /team/ has to match that page too
                if hit and prefix then hit = (path .. "/"):sub(1, #prefix) == prefix end
                if hit then f:close() return true end
            end
        end
        f:close()
        return false
    end

    -- A Zoom meeting link (…zoom.us/j/<id>, webinars /w/<id>) as the zoommtg://
    -- link the Zoom app joins from directly: no browser tab left behind on its
    -- "launching meeting" page. The host stays, so a company's SSO domain still
    -- applies. Other Zoom pages (settings, recordings) stay in the browser.
    local function zoomJoinURL(url)
        local parts = hs.http.urlParts(url)
        local host = (parts.host or ""):lower()
        if not (host == "zoom.us" or host:sub(-8) == ".zoom.us") then return nil end
        local id = (parts.path or ""):match("^/[jw]/(%d+)")
        if not id then return nil end
        local pwd = (parts.query or ""):match("pwd=([^&]+)")
        return "zoommtg://" .. host .. "/join?action=join&confno=" .. id .. (pwd and "&pwd=" .. pwd or "")
    end

    -- Where a link goes: Zoom meetings to Zoom, the work list to Chrome's Work
    -- profile, the rest to Dia. Holding Option while clicking swaps the two
    -- browsers — for a host both accounts use, without editing the list.
    local function routeURL(url, host, option)
        local zoom = zoomJoinURL(url)
        if zoom then return "zoom", zoom end
        local work = isWorkURL(host, hs.http.urlParts(url).path)
        if option then work = not work end
        return work and "chrome" or "dia", url
    end

    -- Global so `hs -c` can check where a URL would go without opening it
    function urlRouterTarget(url, option)
        local target, rewritten = routeURL(url, hs.http.urlParts(url).host, option)
        local names = { zoom = "Zoom", chrome = "Chrome (Work)", dia = "Dia" }
        return names[target] .. (rewritten ~= url and " " .. rewritten or "")
    end

    local function openInChromeWork(url)
        local profile = "--profile-directory=" .. CHROME_WORK_PROFILE
        if getApp("Google Chrome") then
            -- Running: the binary hands the URL to the open Chrome and exits.
            -- (`open --args` would be ignored by a running app.)
            hs.task.new(CHROME_BINARY, nil, { profile, url }):start()
        else
            hs.task.new("/usr/bin/open", nil, { "-b", BUNDLE_IDS["Google Chrome"], "--args", profile, url }):start()
        end
    end

    hs.urlevent.httpCallback = function(_, host, _, url)
        local target, link = routeURL(url, host, hs.eventtap.checkKeyboardModifiers().alt)
        if target == "zoom" then
            hs.urlevent.openURLWithBundle(link, BUNDLE_IDS["zoom.us"])
        elseif target == "chrome" then
            openInChromeWork(link)
        else
            hs.urlevent.openURLWithBundle(link, BUNDLE_IDS["Dia"])
        end
    end
end
