local v = require("vars")

-- Delays run in the shell (sleep), not in hl.timer: a config reload during the
-- first seconds after login would drop pending Lua timers.
local function later(after, cmd)
    if not after or after <= 0 then
        return v.launch .. cmd
    end
    return "sh -c 'sleep " .. after .. "; exec " .. v.launch .. cmd .. "'"
end

-- Opens `cmd` and moves its FIRST window matching `class` to `workspace`
-- without switching there. Later windows of the same app open normally.
local function open_on(workspace, cmd, class)
    local sub
    sub = hl.on("window.open", function(win)
        if win and win.class and win.class:lower():find(class, 1, true) then
            hl.dispatch(hl.dsp.window.move({ window = win, workspace = workspace, follow = false }))
            sub:remove()
        end
    end)
    hl.exec_cmd(v.launch .. cmd)
end

-- Opens `cmd` after `after` seconds and runs `hide` once its first window
-- matching `class` appears. Opened by hand before that (SUPER+M): left alone,
-- and the delayed start is skipped (pgrep finds it running)
local function open_hidden(after, cmd, class, hide)
    local due = os.time() + (after or 0)
    local sub
    sub = hl.on("window.open", function(win)
        if win and win.class and win.class:lower():find(class, 1, true) then
            if os.time() >= due then hl.exec_cmd(hide) end
            sub:remove()
        end
    end)
    hl.exec_cmd(later(after, "sh -c \"pgrep -x " .. class .. " >/dev/null || exec " .. cmd .. "\""))
end

hl.on("hyprland.start", function()
    for _, app in ipairs(v.startup) do
        open_on(app.workspace, app.cmd, app.class)
    end
    for _, cmd in ipairs(v.background) do
        hl.exec_cmd(v.launch .. cmd)
    end
    for i, cmd in ipairs(v.popups) do
        hl.exec_cmd(later(v.popups.after + (i - 1) * v.popups.step, cmd))
    end
    for _, app in ipairs(v.hidden) do
        open_hidden(app.after, app.cmd, app.class, app.hide)
    end
    for _, app in ipairs(v.later) do
        hl.exec_cmd(later(app.after, app.cmd))
    end
end)
