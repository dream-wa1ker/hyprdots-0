-- ~/.config/hypr/hyprland/misc.lua
-- dream-wa1ker

hl.config({
    misc = {
        animate_manual_resizes       = false,
        animate_mouse_windowdragging = false,

        disable_hyprland_logo        = true,
        force_default_wallpaper      = 0,

        -- Global: hide any special workspace once its last window leaves.
        close_special_on_empty       = true,
        on_focus_under_fullscreen    = 2,
        allow_session_lock_restore   = true,
        middle_click_paste           = false,
        focus_on_activate            = true,
        session_lock_xray            = true,

        mouse_move_enables_dpms      = true,
        key_press_enables_dpms       = true,
    },

    debug = {
        error_position = 1,
    },
})
