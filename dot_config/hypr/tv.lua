-- The TV as a second screen: a virtual monitor named "TV"
-- (`hyprctl output create headless TV`) that Network Displays streams over
-- Miracast. It is no real screen: monitors.lua never counts it as one.
--
-- SUPER+SHIFT+V locks the mouse out of it (the TV moves far away in the
-- layout, no screen edge leads there) or lets it over the right edge again.
-- Whatever the state: pressed while the pointer is on the TV, it always comes
-- back to the laptop. The state is read from where the TV is, not remembered,
-- so it cannot get out of step.

local M = { name = "TV" }
local far = 8000   -- px; further out than any real layout reaches

-- set by monitors.lua: name of the main screen / workspace rules rewritten
M.main = function() return "eDP-1" end
M.pin = function() end

function M.locked()
    local tv = hl.get_monitor(M.name)
    return tv ~= nil and tv.x >= far
end

local function place(lock)
    hl.monitor({
        output = M.name,
        mode = "1920x1080@60",
        position = lock and (far .. "x" .. far) or "auto-center-right",
        scale = 1,
    })
end

-- A config reload keeps the lock (and gives a new TV its mode)
function M.setup()
    place(M.locked())
end

local function pointer_on_tv()
    local here = hl.get_monitor_at_cursor()
    return here ~= nil and here.name == M.name
end

-- Pointer and focus back to the middle of the main screen
local function home()
    local m = hl.get_monitor(M.main())
    if not m or m.name == M.name then return end
    local w, h = m.width / m.scale, m.height / m.scale
    if m.transform % 2 == 1 then w, h = h, w end
    hl.dispatch(hl.dsp.focus({ monitor = m.name }))
    hl.dispatch(hl.dsp.cursor.move({ x = math.floor(m.x + w / 2), y = math.floor(m.y + h / 2) }))
end

-- The pointer landed on the locked TV (a screen went away under it): fetch it
function M.rescue()
    if M.locked() and pointer_on_tv() then home() end
end

function M.toggle()
    if not hl.get_monitor(M.name) then return end
    local on_tv = pointer_on_tv()
    local lock = on_tv or not M.locked()
    -- first off the TV, then move it: otherwise it takes the pointer along
    if on_tv then home() end
    M.pin()   -- moving a screen applies the workspace rules again
    place(lock)
    if lock then hl.timer(M.rescue, { timeout = 400, type = "oneshot" }) end
end

-- Play/pause of the video in the browser on the TV, without the mouse
function M.play_pause()
    for _, w in ipairs(hl.get_windows()) do
        if w.monitor and w.monitor.name == M.name and w.class and w.class:find("^vivaldi") then
            hl.dispatch(hl.dsp.send_shortcut({ mods = "", key = "space", window = "address:" .. w.address }))
            return
        end
    end
end

return M
