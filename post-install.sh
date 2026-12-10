#!/usr/bin/env bash
# Finish profile/plugin/theme setup after logging in to Hyprland.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hyprdots"
ASSUME_YES=0
log() { printf '[post-install] %s\n' "$*"; }
die() { printf '[post-install] error: %s\n' "$*" >&2; exit 1; }
for arg in "$@"; do
    case "$arg" in
        --yes|-y) ASSUME_YES=1 ;;
        --help|-h) printf 'Usage: bash post-install.sh [--yes]\nRun inside Hyprland after install.sh; reads plugins from the selected profile.\n'; exit 0 ;;
        *) die "Unknown argument: $arg" ;;
    esac
done
((EUID != 0)) || die 'Run as your normal desktop user.'
[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" && -n "${WAYLAND_DISPLAY:-}" ]] || die 'Run this step inside your Hyprland session.'
for command in noctalia python3 flock; do command -v "$command" >/dev/null || die "Missing command: $command"; done
IFS= read -r profile <"$ROOT/profiles/.current" || true
[[ "${profile:-}" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ && -f "$ROOT/profiles/$profile/noctalia/settings.toml" ]] || die 'Invalid selected profile.'
listing=$(python3 "$ROOT/scripts/install-support.py" plugins "$ROOT/profiles/$profile/noctalia/settings.toml")
mapfile -t plugins <<<"$listing"
log "Profile $profile; plugins to enable:"
printf '  %s\n' "${plugins[@]}"
if ((!ASSUME_YES)); then
    read -r -p 'Enable these plugins and apply the selected profile? [y/N] ' answer || answer=''
    [[ "$answer" =~ ^([yY]|[yY][eE][sS])$ ]] || { log 'Cancelled.'; exit 0; }
fi
mkdir -p -- "$STATE_DIR"
exec 9>"$STATE_DIR/profile-switch.lock"
flock -n 9 || die 'A profile switch/setup is already running.'
ready=0
for ((attempt=0; attempt<30; attempt++)); do
    if noctalia msg plugins list >/dev/null 2>&1; then ready=1; break; fi
    sleep 1
done
((ready)) || die 'Noctalia is not running; start a Hyprland session and retry.'
failed=()
for plugin in "${plugins[@]}"; do
    enabled=0
    # Always ask the host to ensure the plugin: saved enabled flags do not prove
    # that a clean machine has downloaded/materialized the plugin yet.
    for ((attempt=1; attempt<=3; attempt++)); do
        if noctalia msg plugins enable "$plugin"; then enabled=1; break; fi
        if ((attempt<3)); then sleep 1; fi
    done
    if ((enabled)); then log "Ready: $plugin"; else failed+=("$plugin"); fi
done
if ((${#failed[@]})); then printf 'Failed plugins:\n' >&2; printf '  %s\n' "${failed[@]}" >&2; exit 1; fi
noctalia msg config-reload
noctalia msg templates-apply
# Metadata downloads may finish after the IPC acknowledgement. Discovery is read-only.
ready=0
for ((attempt=0; attempt<45; attempt++)); do
    if python3 "$ROOT/scripts/profile-theme.py" capture >/dev/null 2>&1; then ready=1; break; fi
    sleep 1
done
((ready)) || die 'Template metadata is incomplete; inspect Noctalia logs and retry.'
noctalia config validate
# profile-switch takes the same lock and provides palette verification/recovery.
flock -u 9
bash "$ROOT/scripts/profile-switch" "$profile"
noctalia config validate
log 'Selected plugins and profile are ready. Re-running this script is supported.'
