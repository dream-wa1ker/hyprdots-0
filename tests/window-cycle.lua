-- Run with: lua ~/.dotfiles/tests/window-cycle.lua
local directory = (arg[0]:match("^(.*[/])") or "./")
local config = arg[1] or directory .. "../dots/dot_config/hypr"
package.path = config .. "/?.lua;" .. config .. "/?/init.lua;" .. package.path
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

-- Every permutation must produce the same ring across hexadecimal digit lengths.
-- Include values beyond exact floating-point integer precision and address fallback.
local ids = { "9", "a", "f", "10", "1a", "100", "20000000000000", "20000000000001" }
local ordered = {}
for _, id in ipairs(ids) do ordered[#ordered + 1] = window(id) end
local fallback = window("0x123456789abcdef0")
fallback.stable_id = nil
ordered[#ordered + 1] = fallback
local arrangements = 0
local function check_order(input)
    local actual = cycle.candidates(input, workspace)
    for i, win in ipairs(ordered) do
        assert(actual[i] == win, "hexadecimal/fallback ID order changed with input order")
        assert(cycle.next_window(input, win, workspace) == ordered[i % #ordered + 1])
        assert(cycle.next_window(input, win, workspace, true) == ordered[(i - 2) % #ordered + 1])
    end
    arrangements = arrangements + 1
end
-- Exhaust the six short-ID permutations; keep the large/fallback IDs shuffled too.
local function permute(input, index)
    if index > 6 then check_order(input); return end
    for i = index, 6 do
        input[index], input[i] = input[i], input[index]
        permute(input, index + 1)
        input[index], input[i] = input[i], input[index]
    end
end
workspace.tiled_layout = "dwindle"
local shuffled = { ordered[6], ordered[5], ordered[4], ordered[3], ordered[2], ordered[1],
    ordered[9], ordered[8], ordered[7] }
permute(shuffled, 1)
assert(arrangements == 720)
print("PASS: all 720 mixed hexadecimal ID permutations, large IDs, fallback addresses, forward/reverse wrap")
