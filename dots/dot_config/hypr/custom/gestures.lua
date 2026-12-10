-- ~/.config/hypr/custom/gestures.lua
-- dream-wa1ker
--
-- PURPOSE   Touchpad gestures.
-- RETURNS   { config = { gestures = { ... } }, gestures = { { fingers = ..., direction = ..., action = ... } } }
-- LOADED    After hyprland/gestures.lua; gestures listed here are added to the defaults.
-- ACTIONS   "workspace", "special", "fullscreen", or a Lua function.
--           Finger counts used by default: 3 (workspaces, special, fullscreen), 4 (sleep).

local vars = require("hyprland.variables")
local scratchpad = require("hyprland.lib.scratchpad")
local special = require("hyprland.lib.special_workspace")

return {
    -- config = {
    --     gestures = { workspace_swipe_distance = 500 },
    -- },

    gestures = {
        {
            fingers = vars.gestureFingers,
            direction = "up",
            mods = "CTRL",
            action = function() special.show("music") end,
        },
        {
            fingers = vars.gestureFingers,
            direction = "down",
            mods = "CTRL",
            action = function() special.hide("music") end,
        },
        -- Send the focused window to the scratchpad without opening it.
        {
            fingers = vars.gestureFingers,
            direction = "down",
            mods = "SHIFT",
            action = scratchpad.send,
        },
        -- Return the focused scratchpad window to the normal workspace underneath.
        {
            fingers = vars.gestureFingers,
            direction = "up",
            mods = "SHIFT",
            action = scratchpad.restore,
        },
    },
}
