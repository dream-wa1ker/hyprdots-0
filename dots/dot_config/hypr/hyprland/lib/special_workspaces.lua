-- Work around Hyprland 0.57.2 leaving special workspaces open after silent moves.
-- The native misc.close_special_on_empty option remains the global control.
local M = {}
local installed, pending = false, nil

function M.close_empty()
    if hl.get_config("misc.close_special_on_empty") ~= true then return end
    for _, monitor in ipairs(hl.get_monitors()) do
        local workspace = hl.get_active_special_workspace(monitor)
        if workspace and workspace.special and workspace.addressable_name then
            local windows = hl.get_windows({ workspace = workspace.addressable_name, mapped = true })
            if #windows == 0 then monitor:set_special_workspace(nil) end
        end
    end
end

function M.install()
    if installed then return end
    installed = true
    local function schedule()
        if pending then return end
        -- Events can precede the final workspace bookkeeping. Check next loop.
        pending = hl.timer(function()
            pending = nil
            M.close_empty()
        end, { timeout = 1, type = "oneshot" })
    end
    hl.on("window.move_to_workspace", schedule)
    hl.on("window.close", schedule)
end

return M
