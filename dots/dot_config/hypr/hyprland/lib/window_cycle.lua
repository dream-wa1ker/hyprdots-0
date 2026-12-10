-- Window cycling uses stable IDs, not z-order: raising must not change the ring.
-- Selection is pure; dispatch and error handling stay in hyprland.functions.
local M = {}

local function identity(win)
    return tostring(win.stable_id or win.address)
end

local function before(a, b)
    local x, y = identity(a), identity(b)
    -- Native stable IDs are unpadded hexadecimal strings. Length then lexical
    -- order preserves their numeric order without converting large IDs to numbers.
    -- Apply the same ordering to every ID (including fallback addresses): mixing
    -- numeric and lexical comparison can create cycles such as 9 < 10 < 1a < 9.
    if #x ~= #y then return #x < #y end
    return x < y
end

function M.candidates(windows, workspace)
    local selector = workspace and workspace.addressable_name
    if not selector then return {} end
    local result = {}
    -- Monocle deliberately blocks input to inactive tiles. Direct focus reveals them.
    for _, win in ipairs(windows) do
        if win.mapped and not win.hidden and win.workspace
            and (win.accepts_input or (workspace.tiled_layout == "monocle" and not win.floating))
            and win.workspace.addressable_name == selector then
            result[#result + 1] = win
        end
    end
    table.sort(result, before)
    return result
end

function M.next_window(windows, current, workspace, backwards)
    local candidates = M.candidates(windows, workspace)
    local count = #candidates
    if count == 0 then return nil end
    local index
    for i, win in ipairs(candidates) do
        if current and identity(win) == identity(current) then index = i; break end
    end
    if not index then return candidates[backwards and count or 1] end
    return candidates[(index - 1 + (backwards and -1 or 1)) % count + 1]
end

return M
