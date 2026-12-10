-- Run with: lua ~/.dotfiles/tests/workspace-arithmetic.lua [config-directory]
-- Uses real wsaction code with fake dispatchers; never contacts Hyprland.
local directory = arg[0]:match("^(.*[/])") or "./"
local config = arg[1] or directory .. "../dots/dot_config/hypr"
package.path = config .. "/?.lua;" .. config .. "/?/init.lua;" .. package.path
local active, dispatched, calls
local function action(kind, spec) return { kind = kind, workspace = spec.workspace } end
hl = {
    on = function() end,
    get_active_workspace = function() return active end,
    dsp = {
        focus = function(spec) return action("focus", spec) end,
        window = { move = function(spec) return action("move", spec) end },
    },
    dispatch = function(spec)
        dispatched = spec
        calls = calls + 1
        return spec
    end,
}
local fn = require("hyprland.functions")
local checked = 0
local function check(id, reference)
    active = { id = id }
    for _, verb in ipairs({ "focus", "move" }) do
        for _, range in ipairs({ "", "group" }) do
            for index = 1, 10 do
                calls, dispatched = 0, nil
                local result = fn.wsaction(verb, range, index)()
                local expected
                if range == "group" then
                    expected = (index - 1) * 10 + (reference - 1) % 10 + 1
                else
                    expected = ((reference - 1) // 10) * 10 + index
                end
                assert(calls == 1 and dispatched == result, "must return exactly one dispatch")
                assert(result.kind == verb and result.workspace == expected,
                    ("id=%s %s/%s index=%d: expected %d, got %s")
                    :format(tostring(id), verb, range, index, expected, tostring(result.workspace)))
                assert(result.workspace > 0 and result.workspace % 1 == 0)
                checked = checked + 1
            end
        end
    end
end
-- Check all numbered slots/groups, including boundaries and the zero-key slot 10.
for id = 1, 300 do check(id, id) end
check(10000, 10000)
-- Named/special and malformed IDs must all use the same workspace-1 fallback.
for _, id in ipairs({ -1, -2, -99, -1000, -1337, 0, 1.5, "12", false,
    math.huge, -math.huge, 0/0 }) do check(id, 1) end
check(nil, 1)
active, calls = nil, 0
for _, verb in ipairs({ "focus", "move" }) do
    for _, range in ipairs({ "", "group" }) do
        assert(fn.wsaction(verb, range, 3)() == nil)
    end
end
assert(calls == 0, "no active workspace must not dispatch")
print(("PASS: %d workspace focus/move calculations, numbered boundaries, named/special/invalid IDs, no workspace")
    :format(checked))
