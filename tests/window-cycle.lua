-- Run with: lua ~/.dotfiles/tests/window-cycle.lua
local directory = (arg[0]:match("^(.*[/])") or "./")
package.path = directory .. "../dots/dot_config/hypr/?.lua;" .. package.path
local cycle = require("hyprland.lib.window_cycle")
local workspace = { addressable_name = "1", tiled_layout = "dwindle" }
local other = { addressable_name = "special:other", tiled_layout = "monocle" }

local function window(id, floating, scope)
    return {
        stable_id = tostring(id), address = tostring(id), mapped = true,
        hidden = false, accepts_input = true, floating = floating or false,
        workspace = scope or workspace,
    }
end

local a, b, c = window(9), window(10, true), window(11)
local windows = { a, b, c }
local function step(current, backwards)
    local selected = cycle.next_window(windows, current, workspace, backwards)
    -- Raising changes the compositor list. Cycling must still visit every window.
    for i, win in ipairs(windows) do
        if win == selected then table.remove(windows, i); break end
    end
    windows[#windows + 1] = selected
    return selected
end
assert(step(a) == b and step(b) == c and step(c) == a)
assert(step(a, true) == c and step(c, true) == b and step(b, true) == a)
c.accepts_input = false
assert(step(b) == a, "ordinary input-blocked windows must be skipped")
workspace.tiled_layout = "monocle"
assert(step(b) == c, "inactive monocle tiles must remain selectable")
c.hidden = true
assert(step(b) == a, "hidden group members must not enter the cycle")
windows[#windows + 1] = window(12, false, other)
assert(#cycle.candidates(windows, workspace) == 2, "workspace scope must be preserved")
assert(cycle.next_window(windows, nil, workspace) == a)
assert(cycle.next_window(windows, nil, workspace, true) == b)
assert(cycle.next_window({}, a, workspace) == nil)
assert(cycle.next_window(windows, a, nil) == nil)
windows = { a }
assert(step(a) == a and step(a, true) == a, "single-window cycling must be harmless")
print("PASS: stable forward/reverse cycling, monocle, hidden/input-blocked windows, workspace scope, wrap")
