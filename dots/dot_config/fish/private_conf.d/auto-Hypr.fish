# Opt in with install.sh --tty-autostart or create the marker below.
if status is-interactive; and status is-login
    set -l hyprdots_state "$HOME/.local/state/hyprdots"
    if set -q XDG_STATE_HOME
        set hyprdots_state "$XDG_STATE_HOME/hyprdots"
    end
    if test -f "$hyprdots_state/tty-autostart"; and not set -q SSH_CONNECTION; and not set -q SSH_TTY
        if test -z "$DISPLAY"; and test -z "$WAYLAND_DISPLAY"; and test (tty) = /dev/tty1
            if command -q start-hyprland
                mkdir -p "$HOME/.cache"
                exec start-hyprland >"$HOME/.cache/hyprland.log" 2>&1
            end
        end
    end
end
