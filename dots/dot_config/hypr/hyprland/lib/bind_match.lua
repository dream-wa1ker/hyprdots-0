-- Static shortcut matching for Hyprland 0.57.2 (keybinds/Bind.cpp, Resolver.cpp).
-- Does not resolve layout-dependent keycode/keysym equivalence or device tags.
local M = {}
local aliases = {
    shift = "shift", caps = "caps", ctrl = "ctrl", control = "ctrl",
    alt = "alt", mod1 = "alt", mod2 = "mod2", mod3 = "mod3",
    super = "super", win = "super", logo = "super", mod4 = "super",
    meta = "super", mod5 = "mod5",
}
local sided = {
    shift_l = "shift", shift_r = "shift", control_l = "ctrl", control_r = "ctrl",
    alt_l = "alt", alt_r = "alt", super_l = "super", super_r = "super",
}
local function encode(values)
    local out = {}
    for _, value in ipairs(values) do out[#out + 1] = #value .. ":" .. value end
    return table.concat(out)
end
local function sorted(set)
    local result = {}; for value in pairs(set) do result[#result + 1] = value end
    table.sort(result); return result
end
local function parse(key)
    if type(key) ~= "string" then return nil, "key must be a string" end
    local result = { mods = {}, sides = {}, keys = {} }
    local seen, finished = {}, false
    for part in (key .. "+"):gmatch("(.-)%+") do
        local raw = part:match("^%s*(.-)%s*$")
        local token = raw:lower()
        if token == "" then return nil, "key contains an empty component" end
        if seen[token] then return nil, "key contains a repeated component" end
        seen[token] = true
        if token == "ctrl_l" then token = "control_l" end
        if token == "ctrl_r" then token = "control_r" end
        local mod = aliases[token] or sided[token]
        if mod then
            if finished then return nil, "modifiers cannot appear after keys" end
            result.mods[mod] = true
            if sided[token] then
                result.sides[mod] = result.sides[mod] or {}
                result.sides[mod][token] = true
                result.trigger = token
            end
        else
            finished = true
            -- External event names (including switch names) are case-sensitive.
            if raw:match("^switch:") or raw:match("^mouse:") then token = raw end
            local code = token:match("^code:(%d+)$")
            if code then token = "code:" .. (code:gsub("^0+", ""):gsub("^$", "0")) end
            result.keys[#result.keys + 1] = token
            result.trigger = token
        end
    end
    local sides = {}
    for _, mod in ipairs(sorted(result.sides)) do
        sides[#sides + 1] = mod .. "=" .. encode(sorted(result.sides[mod]))
    end
    result.modkey = encode(sorted(result.mods))
    result.chord = encode(result.keys)
    result.identity = encode({ result.modkey, encode(sides), result.chord, result.trigger or "" })
    return result
end
function M.key(key)
    local parsed, err = parse(key)
    if not parsed then return nil, err end
    return parsed.identity
end
function M.scope(scope)
    if scope == nil or scope == "" or scope == "default" or scope == "reset" then return "default" end
    return scope
end
local function phase(options)
    if options.click then return "click" end
    if options.drag then return "drag" end
    if options.release then return "release" end
    if options.long_press then return "long_press" end
    return "press"
end
local function device(options)
    local spec = options.device
    local set = {}; for _, name in ipairs(spec and spec.list or {}) do set[name] = true end
    -- No device table means unrestricted; an empty inclusive list matches nothing.
    return spec ~= nil and spec.inclusive ~= false, set
end
function M.identity(entry)
    local options = entry.options or {}
    local inclusive, devices = device(options)
    return encode({ M.scope(entry.submap), assert(M.key(entry.key)), phase(options),
        tostring(options.ignore_mods == true), tostring(options.submap_universal == true),
        tostring(inclusive), encode(sorted(devices)) })
end
local function device_overlap(a, b)
    local ai, aset = device(a)
    local bi, bset = device(b)
    if not ai and not bi then return true end
    if ai and bi then
        for name in pairs(aset) do if bset[name] then return true end end
        return false
    end
    local included, excluded = ai and aset or bset, ai and bset or aset
    for name in pairs(included) do if not excluded[name] then return true end end
    return false
end
local function phase_overlap(a, b)
    if a == b then return true end
    -- Plain release runs alongside either click or drag; click and drag are exclusive.
    return a == "release" and (b == "click" or b == "drag")
        or b == "release" and (a == "click" or a == "drag")
end
function M.overlap(a, b)
    local ao, bo = a.options or {}, b.options or {}
    if M.scope(a.submap) ~= M.scope(b.submap)
        and not (ao.submap_universal or bo.submap_universal) then return false end
    if not phase_overlap(phase(ao), phase(bo)) or not device_overlap(ao, bo) then return false end
    local x, y = parse(a.key), parse(b.key)
    if not (x and y) then return false end
    -- catchall is a native fallback, not a competitor to each explicit key.
    if x.chord ~= y.chord or x.trigger ~= y.trigger then return false end
    if x.modkey ~= y.modkey and not (ao.ignore_mods or bo.ignore_mods) then return false end
    for mod, constraint in pairs(x.sides) do
        if y.sides[mod] and encode(sorted(constraint)) ~= encode(sorted(y.sides[mod])) then return false end
    end
    return true
end
return M
