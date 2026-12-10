-- Show/hide named special workspaces without moving or resizing their windows.
local M = {}

local function active(name)
    local monitor = hl.get_active_monitor()
    if not monitor then return nil, nil end
    return hl.get_active_special_workspace(monitor), monitor
end

function M.show(name)
    local workspace, monitor = active(name)
    if not monitor then return end
    local selector = "special:" .. name
    if workspace and workspace.addressable_name == selector then return end
    -- Do not open an empty overlay. Launch the app with its separate shortcut.
    if #hl.get_windows({ workspace = selector, mapped = true }) == 0 then return end
    hl.dispatch(hl.dsp.workspace.toggle_special(name))
end

function M.hide(name)
    local workspace, monitor = active(name)
    if monitor and workspace and workspace.addressable_name == "special:" .. name then
        monitor:set_special_workspace(nil)
    end
end

function M.toggle(name)
    local workspace = active(name)
    if workspace and workspace.addressable_name == "special:" .. name then
        M.hide(name)
    else
        M.show(name)
    end
end

return M
