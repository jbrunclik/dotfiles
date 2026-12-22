-- Hyper+9: the Claude Code sessions running in Ghostty, those waiting for you
-- first; picking one brings its tab to the front. The list and the switching
-- are the project-picker script's, the same as `p` in the shell.

local dir = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$")
local SCRIPT = dir .. "/../../project-picker"
local STATES = { idle = { "Your turn", "green" }, busy = { "Working", "blue" } }

return function(picker, notice)
    local running  -- kept, so the task isn't collected; one at a time

    local function run(args, done)
        running = hs.task.new(SCRIPT, function(code, out) running = nil done(code, out or "") end, args)
        -- Hammerspoon's PATH lacks Homebrew
        running:setEnvironment({ HOME = os.getenv("HOME"), USER = os.getenv("USER"),
                                 PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" })
        running:start()
    end

    local function go(choice)
        run({ "--go", choice.terminal }, function(code)
            if code ~= 0 then notice("warning", "Couldn't switch to that Claude session") end
        end)
    end

    return function()
        if picker.toggled("Sessions") then return end
        -- Still waiting for the last one: macOS's permission prompt, probably
        if running then return notice("warning", "Claude sessions: no answer yet") end
        local list = picker.open("Sessions", nil, go, function()
            notice("warning", "Claude sessions: no answer yet")
        end)
        run({ "--sessions" }, function(code, out)
            local choices = {}
            for terminal, state, project, name in out:gmatch("([^\t\n]+)\t([^\t\n]*)\t([^\t\n]*)\t([^\t\n]*)") do
                local label = STATES[state] or { state, "yellow" }
                table.insert(choices, { text = project, sub = label[1] .. (name ~= "-" and " · " .. name or ""),
                                        dot = label[2], bundleID = "com.anthropic.claudefordesktop", terminal = terminal })
            end
            if #choices > 0 then return picker.fill(list, choices) end
            if not picker.fill(list, nil) then return end  -- closed meanwhile
            if code == 0 then notice("asleep", "No Claude sessions in Ghostty")
            else notice("warning", "Couldn't list the Claude sessions") end
        end)
    end
end
