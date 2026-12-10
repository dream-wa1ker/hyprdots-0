-- Offline tests: lua ~/.dotfiles/tests/keybinds.lua [config-directory]
-- Fake registration only: no compositor IPC, commands, or user callbacks run.
local directory = arg[0]:match("^(.*[/])") or "./"
local config = arg[1] or directory .. "../dots/dot_config/hypr"
package.path = config .. "/?.lua;" .. config .. "/?/init.lua;" .. package.path
local registry = require("hyprland.lib.keybinds")
local match = require("hyprland.lib.bind_match")
local stdout, cases = print, 0
print = function() end -- Expected failures produce registry diagnostics.
local registered, scope, reject
local function reset()
    registered, scope, reject = {}, "default", nil
    hl = {
        bind = function(key, action, options)
            if reject and reject(key, action, options) then error("simulated native rejection") end
            local handle = { key = key, action = action, options = options, scope = scope }
            registered[#registered + 1] = handle
            return handle
        end,
        define_submap = function(name, callback)
            local previous = scope; scope = name; callback(); scope = previous
        end,
        notification = { create = function() end },
        on = function() end,
    }
end
local function binding(id, key, options, submap)
    return { id = id, key = key, options = options, submap = submap,
        action = function() error("a test executed a user action") end }
end
local function run(definitions, custom, count, problems)
    reset()
    local result = registry.register(definitions, function() return custom or {} end)
    assert(result.registered == count, ("case %d: expected %d registrations, got %d")
        :format(cases + 1, count, result.registered))
    assert((#result.problems > 0) == problems, "unexpected diagnostic count")
    cases = cases + 1
    return result
end
local function pair(a, b, overlaps)
    assert(match.overlap(a, b) == match.overlap(b, a), "overlap must be symmetric")
    assert(match.overlap(a, b) == overlaps, "unexpected matcher result")
    run({a, b}, nil, overlaps and 1 or 2, overlaps)
end
for _, alias in ipairs({ "SUPER", "MOD4", "WIN", "LOGO", "META" }) do
    pair(binding("a", "SUPER + A"), binding("b", alias .. " + a"), true)
end
for _, keys in ipairs({ { "CTRL", "CONTROL" }, { "ALT", "MOD1" },
    { "CTRL_L", "CONTROL_L" }, { "CTRL_R", "CONTROL_R" } }) do
    pair(binding("a", keys[1] .. " + A"), binding("b", keys[2] .. " + A"), true)
end
pair(binding("a", "CTRL + SUPER + A"), binding("b", "WIN + CONTROL + A"), true)
pair(binding("a", "SUPER + SUPER_L"), binding("b", "MOD4 + SUPER_L"), true)
pair(binding("a", "SUPER_L + A"), binding("b", "SUPER_R + A"), false)
pair(binding("a", "SUPER + A"), binding("b", "SUPER_L + A"), true)
pair(binding("a", "SUPER_L + SUPER_R + A"), binding("b", "SUPER_L + A"), false)
pair(binding("a", "SUPER + A + B"), binding("b", "SUPER + B + A"), false)
pair(binding("a", "SUPER + A + B"), binding("b", "MOD4 + a + b"), true)
pair(binding("a", "SUPER + A"), binding("b", "SUPER + A + B"), false)
pair(binding("a", "code:038"), binding("b", "code:38"), true)
pair(binding("a", "switch:on:Lid Switch"), binding("b", "switch:on:lid switch"), false)
for _, options in ipairs({ { release = true }, { long_press = true } }) do
    pair(binding("a", "SUPER + A"), binding("b", "SUPER + A", options), false)
    pair(binding("a", "SUPER + A", options), binding("b", "MOD4 + A", options), true)
end
for _, options in ipairs({ { repeating = true }, { locked = true }, { non_consuming = true },
    { transparent = true }, { auto_consuming = true }, { dont_inhibit = true } }) do
    pair(binding("a", "SUPER + A"), binding("b", "SUPER + A", options), true)
end
pair(binding("a", "mouse:272", { click = true }), binding("b", "mouse:272", { drag = true }), false)
pair(binding("a", "mouse:272", { release = true }), binding("b", "mouse:272", { click = true }), true)
pair(binding("a", "mouse:272", { release = true }), binding("b", "mouse:272", { drag = true }), true)
pair(binding("a", "mouse:272", { mouse = true }), binding("b", "mouse:272", { release = true }), false)
pair(binding("a", "SUPER + A"), binding("b", "SUPER + A", nil, "geometry"), false)
pair(binding("a", "SUPER + A", { submap_universal = true }), binding("b", "SUPER + A", nil, "geometry"), true)
pair(binding("a", "SUPER + A", nil, "geometry"), binding("b", "SUPER + A", { submap_universal = true }), true)
pair(binding("a", "A", { ignore_mods = true }), binding("b", "SUPER + A"), true)
pair(binding("a", "SUPER + A"), binding("b", "CTRL + A"), false)
pair(binding("a", "Escape", nil, "geometry"), binding("b", "catchall", nil, "geometry"), false)
local function device(inclusive, ...)
    return { device = { inclusive = inclusive, list = { ... } } }
end
pair(binding("a", "A", device(true, "keyboard-a")), binding("b", "A", device(true, "keyboard-b")), false)
pair(binding("a", "A", device(true, "keyboard-a")), binding("b", "A", device(false, "keyboard-a")), false)
pair(binding("a", "A", device(true, "keyboard-a", "keyboard-b")), binding("b", "A", device(false, "keyboard-a")), true)
pair(binding("a", "A", device(false, "keyboard-a")), binding("b", "A", device(false, "keyboard-b")), true)
pair(binding("a", "A", device(true)), binding("b", "A"), false)
pair(binding("a", "A", device(false)), binding("b", "A"), true)
pair(binding("a", "A", { device = { list = { "keyboard-a" } } }), binding("b", "A"), true)
-- Exhaust include/exclude combinations over three literal device names.
-- A fourth, unlisted device represents the complement of finite exclude lists.
local names = { "a", "b", "c", "unlisted" }
for maskA = 0, 7 do for maskB = 0, 7 do
    for _, inclusiveA in ipairs({ true, false }) do for _, inclusiveB in ipairs({ true, false }) do
        local listA, listB, expected = {}, {}, false
        for i = 1, 3 do
            if (maskA & (1 << (i - 1))) ~= 0 then listA[#listA + 1] = names[i] end
            if (maskB & (1 << (i - 1))) ~= 0 then listB[#listB + 1] = names[i] end
        end
        for i = 1, 4 do
            local listedA = i <= 3 and (maskA & (1 << (i - 1))) ~= 0
            local listedB = i <= 3 and (maskB & (1 << (i - 1))) ~= 0
            if (inclusiveA == listedA) and (inclusiveB == listedB) then expected = true end
        end
        pair(binding("a", "A", { device = { inclusive = inclusiveA, list = listA } }),
            binding("b", "A", { device = { inclusive = inclusiveB, list = listB } }), expected)
    end end
end end
-- Remap collision: original shortcut recovery must preserve custom behavior/flags.
local customAction = function() error("must not execute") end
local result = run({ binding("a", "SUPER + A"), binding("b", "SUPER + B") },
    { { id = "b", key = "MOD4 + A", action = customAction, options = { locked = true } } }, 2, true)
assert(result.handles.b.key == "SUPER + B" and result.handles.b.action == customAction)
assert(result.handles.b.options.locked == true)
-- Core ID overrides still merge; disabled bindings do not call builders.
local builds = 0
run({ { id = "disabled", key = "A", build_action = function() builds = builds + 1; return {} end } },
    { { id = "disabled", enabled = false } }, 0, false)
assert(builds == 0)
result = run({ binding("a", "SUPER + A") }, { { id = "a", key = "SUPER + Z", options = { release = true } } }, 1, false)
assert(result.handles.a.key == "SUPER + Z" and result.handles.a.options.release)
-- A bad native action or builder falls back without poisoning occupied shortcuts.
reset(); reject = function(_, action) return action == customAction end
result = registry.register({ binding("a", "A") }, function() return { { id = "a", action = customAction } } end)
assert(result.registered == 1 and result.handles.a.action ~= customAction)
cases = cases + 1
result = run({ binding("a", "A") }, { { id = "a", build_action = function() error("bad builder") end } }, 1, true)
assert(result.handles.a.key == "A")
-- Legacy anonymous overrides match exact phase/device/scope, not just the key.
local anonymous = binding(nil, "MOD4 + A", { release = true })
result = run({ binding("press", "SUPER + A"), binding("release", "SUPER + A", { release = true }) },
    { anonymous }, 2, false)
assert(result.handles.release.action == anonymous.action)
assert(result.handles.press.action ~= anonymous.action)
local anonymousDevice = binding(nil, "A", device(true, "b", "a"))
result = run({ binding("a", "A", device(true, "a", "b")) }, { anonymousDevice }, 1, false)
assert(result.handles.a.action == anonymousDevice.action)
-- Invalid patches retain core behavior. Modifiers must precede chord keys.
result = run({ binding("a", "A") }, { { id = "a", key = "A + SUPER" } }, 1, true)
assert(result.handles.a.key == "A")
-- Universal bindings cannot preempt protected placement exits in a later scope.
local exit = binding("geometry.cancel", "Escape", nil, "geometry"); exit.internal = true
result = run({ binding("universal", "Escape", { submap_universal = true }), exit }, nil, 1, true)
assert(result.handles["geometry.cancel"] and not result.handles.universal)
-- Load the actual catalog and overrides using construction-only fake dispatchers.
reset()
local function dispatcher()
    return setmetatable({}, { __index = function() return dispatcher() end,
        __call = function() return {} end })
end
hl.dsp = dispatcher()
local boot = require("core.bootstrap")
local vars = require("hyprland.variables")
require("hyprland.lib.apps").merge_overrides(vars, require("custom.variables"), boot.deep_merge)
boot.deep_merge(require("hyprland.functions"), require("custom.functions").functions)
result = require("hyprland.keybinds")
assert(#result.problems == 0 and result.registered > 150, "actual catalog failed registration")
assert(result.handles.musicWorkspace.key == "SUPER + M")
assert(result.handles.mediaPanel.key == "SUPER + ALT + M")
print = stdout
print(("PASS: %d collision/registry cases; actual catalog: %d bindings, no conflicts; no user callbacks executed")
    :format(cases, result.registered))
