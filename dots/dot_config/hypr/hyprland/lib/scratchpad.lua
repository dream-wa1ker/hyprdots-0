-- Scratchpad actions shared by directional and modifier gestures.
-- Functions act only when invoked; requiring this module has no side effects.
local M = {}
local name = "special"
local selector = "special:" .. name

function M.show()
    local monitor = hl.get_active_monitor()
    if not monitor then return end
    local active = hl.get_active_special_workspace(monitor)
    if not active or active.addressable_name ~= selector then
        hl.dispatch(hl.dsp.workspace.toggle_special(name))
    end
end

function M.hide()
    local monitor = hl.get_active_monitor()
    if not monitor then return end
    local active = hl.get_active_special_workspace(monitor)
    if active and active.addressable_name == selector then
        hl.dispatch(hl.dsp.workspace.toggle_special(name))
    end
end

function M.send()
    local win = hl.get_active_window()
    if not (win and win.mapped and win.workspace) then return end
    if win.workspace.addressable_name == selector then return end
    hl.dispatch(hl.dsp.window.move({
        window = "address:" .. win.address, workspace = selector, follow = false,
    }))
end

function M.restore()
    local win = hl.get_active_window()
    if not (win and win.mapped and win.workspace and win.monitor) then return end
    if win.workspace.addressable_name ~= selector then return end
    local normal = hl.get_active_workspace(win.monitor)
    if not (normal and normal.addressable_name and not normal.special) then return end
    -- Keep the scratchpad open when it still contains other windows.
    hl.dispatch(hl.dsp.window.move({
        window = "address:" .. win.address, workspace = normal.addressable_name, follow = false,
    }))
end

return M
