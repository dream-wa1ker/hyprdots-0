#!/usr/bin/env bash
# Arch desktop deployment. Run from ~/.dotfiles as a normal user.
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
SOURCE_ROOT="$ROOT/dots"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/hyprdots"
SUPPORT="$ROOT/scripts/install-support.py"
MIN_HYPRLAND=0.57.2
MIN_NOCTALIA=5.7.0
MIN_YAZI=26.9.1
ASSUME_YES=0 WITH_AUR=0 SKIP_SERVICES=0 CHECK_ONLY=0 TTY_AUTOSTART=0
PROFILE='' STAGE='' BACKUP='' ARMED=0
WARNINGS=()
usage() {
    cat <<'EOF'
Usage: bash install.sh [--check] [--profile NAME] [--with-aur] [--yes]
                       [--no-services] [--tty-autostart]
  --check          Read-only repository/dependency/version checks; no installation.
  --profile NAME   Use this saved profile; default: profiles/.current.
  --with-aur       Install the optional manifest using an existing yay/paru.
  --yes            Accept installer and package-manager prompts.
  --no-services    Skip all system and user service changes.
  --tty-autostart  Opt in to starting Hyprland on a local Fish login on tty1.
The installer performs a full Arch upgrade. Config/source changes are staged,
backed up, and restored if deployment fails. Package upgrades are not rolled back.
EOF
}
log() { printf '[install] %s\n' "$*"; }
warn() { printf '[install] warning: %s\n' "$*" >&2; WARNINGS+=("$*"); }
die() { printf '[install] error: %s\n' "$*" >&2; exit 1; }
ask_yes() {
    local answer=''
    if ((ASSUME_YES)); then return 0; fi
    read -r -p "$* [y/N] " answer || true
    [[ "$answer" =~ ^([yY]|[yY][eE][sS])$ ]]
}
cleanup() {
    local status=$?
    trap - EXIT
    if ((ARMED)); then
        printf '[install] Deployment failed; restoring backed-up configuration.\n' >&2
        python3 "$SUPPORT" restore "$HOME" "$BACKUP" ||
            printf '[install] Recovery incomplete. Keep backup: %s\n' "$BACKUP" >&2
    fi
    if [[ -n "$STAGE" && -d "$STAGE" ]]; then rm -rf -- "$STAGE"; fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'printf "[install] Failed at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR
while (($#)); do
    case "$1" in
        --yes|-y) ASSUME_YES=1 ;;
        --with-aur) WITH_AUR=1 ;;
        --no-services) SKIP_SERVICES=1 ;;
        --check) CHECK_ONLY=1 ;;
        --tty-autostart) TTY_AUTOSTART=1 ;;
        --profile) (($# >= 2)) || die '--profile needs a name'; PROFILE=$2; shift ;;
        --help|-h) usage; exit 0 ;;
        *) die "Unknown argument: $1" ;;
    esac
    shift
done
((EUID != 0)) || die 'Run as your normal user; sudo is used only where needed.'
[[ -f /etc/arch-release ]] || die 'This installer requires Arch Linux or an Arch-based system.'
[[ "$ROOT" == "$(realpath -m -- "$HOME/.dotfiles")" ]] || die 'Clone the repository at ~/.dotfiles.'
[[ -z "${XDG_CONFIG_HOME:-}" || "$XDG_CONFIG_HOME" == "$HOME/.config" ]] ||
    die 'These dotfiles target ~/.config; custom XDG_CONFIG_HOME is not supported.'
[[ -z "${XDG_STATE_HOME:-}" || "$XDG_STATE_HOME" == "$HOME/.local/state" ]] ||
    die 'These dotfiles target ~/.local/state; custom XDG_STATE_HOME is not supported.'
[[ -f "$ROOT/.chezmoiroot" && "$(tr -d '[:space:]' <"$ROOT/.chezmoiroot")" == dots ]] || die 'Invalid .chezmoiroot.'
[[ -f "$SUPPORT" && -d "$SOURCE_ROOT/dot_config/hypr" ]] || die 'Incomplete checkout.'
for alternative in "$HOME/.config/chezmoi/chezmoi.yaml" "$HOME/.config/chezmoi/chezmoi.yml" "$HOME/.config/chezmoi/chezmoi.json"; do
    [[ ! -e "$alternative" ]] || die "Existing $alternative must be migrated to TOML first; it will not be overwritten."
done
if [[ -z "$PROFILE" ]]; then IFS= read -r PROFILE <"$ROOT/profiles/.current" || true; fi
[[ "$PROFILE" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ && -s "$ROOT/profiles/$PROFILE/noctalia/settings.toml" ]] || die 'Invalid or missing selected profile.'
[[ -d "$SOURCE_ROOT/Pictures/Wallpapers" ]] || die 'Wallpaper assets are missing.'
wallpaper=$(find "$SOURCE_ROOT/Pictures/Wallpapers" -type f -print -quit)
[[ -n "$wallpaper" ]] || die 'Import wallpapers into dots/Pictures/Wallpapers first.'
for command in pacman vercmp systemctl; do command -v "$command" >/dev/null || die "Missing command: $command"; done
read_manifest() {
    [[ -f "$1" ]] || die "Missing manifest: $1"
    awk '{sub(/#.*/, ""); gsub(/^[ \t]+|[ \t]+$/, ""); if(length) print}' "$1"
}
mapfile -t packages < <(read_manifest "$ROOT/packages/arch-desktop.txt")
((${#packages[@]})) || die 'Empty desktop package manifest.'
for package in "${packages[@]}"; do [[ "$package" =~ ^[a-zA-Z0-9@._+-]+$ ]] || die "Invalid package name: $package"; done
AUR_HELPER=''
if ((WITH_AUR)); then
    [[ -f "$ROOT/packages/aur-optional.txt" ]] || die 'Missing optional AUR manifest.'
    command -v yay >/dev/null && AUR_HELPER=yay
    if [[ -z "$AUR_HELPER" ]] && command -v paru >/dev/null; then AUR_HELPER=paru; fi
    [[ -n "$AUR_HELPER" ]] || die '--with-aur requires an existing yay or paru.'
fi
check_versions() {
    local package minimum version
    for entry in "hyprland:$MIN_HYPRLAND" "noctalia:$MIN_NOCTALIA" "yazi:$MIN_YAZI"; do
        package=${entry%%:*}; minimum=${entry#*:}
        version=$(pacman -Q "$package" 2>/dev/null | awk '{print $2}') || die "$package is not installed."
        version=${version#*:}; version=${version%-*}
        (($(vercmp "$version" "$minimum") >= 0)) || die "$package $version is older than required $minimum."
        log "$package $version (minimum $minimum)"
    done
    python3 -c 'import sys,tomllib; assert sys.version_info >= (3,11)' || die 'Python 3.11+ is required.'
}
if ((CHECK_ONLY)); then
    missing=()
    for package in "${packages[@]}"; do pacman -Q "$package" >/dev/null 2>&1 || missing+=("$package"); done
    if ((${#missing[@]})); then printf 'Missing packages: %s\n' "${missing[*]}"; fi
    check_versions
    python3 "$SUPPORT" plugins "$ROOT/profiles/$PROFILE/noctalia/settings.toml" >/dev/null
    log "Selected profile: $PROFILE"
    ((${#missing[@]} == 0)) || exit 1
    log 'Read-only checks passed.'; exit 0
fi
command -v sudo >/dev/null || die 'sudo is required.'
command -v flock >/dev/null || die 'flock from util-linux is required.'
mkdir -p -- "$STATE_DIR"
exec 9>"$STATE_DIR/install.lock"
flock -n 9 || die 'Another installer is running.'
log "Selected profile: $PROFILE; desktop packages: ${#packages[@]}"
ask_yes 'Upgrade the system and install desktop packages?' || { log 'Cancelled.'; exit 0; }
# Refresh, upgrade, and install together; never perform a partial-upgrade -Sy.
sudo -v
PACFLAGS=(); ((ASSUME_YES)) && PACFLAGS=(--noconfirm)
sudo pacman -Syu --needed "${PACFLAGS[@]}" -- "${packages[@]}"
if ((WITH_AUR)); then
    mapfile -t aur_packages < <(read_manifest "$ROOT/packages/aur-optional.txt")
    for package in "${aur_packages[@]}"; do [[ "$package" =~ ^[a-zA-Z0-9@._+-]+$ ]] || die "Invalid AUR package: $package"; done
    if ((${#aur_packages[@]})) && ask_yes 'Install the optional AUR packages?'; then
        "$AUR_HELPER" -S --needed "${PACFLAGS[@]}" -- "${aur_packages[@]}" || warn 'Some optional AUR packages failed.'
    fi
fi
check_versions
STAGE=$(mktemp -d "$STATE_DIR/install-stage-XXXXXX")
python3 "$SUPPORT" prepare "$ROOT" "$PROFILE" "$STAGE"
CZ=(chezmoi --source "$STAGE/dots" --destination "$HOME" --no-pager)
[[ "$(realpath -- "$("${CZ[@]}" source-path)")" == "$(realpath -- "$STAGE/dots")" ]] || die 'Unexpected chezmoi source.'
# Validate staged syntax without executing Lua or Fish configuration.
while IFS= read -r -d '' file; do luac -p "$file"; done < <(find "$STAGE/dots" -type f -name '*.lua' -print0)
while IFS= read -r -d '' file; do fish --no-execute "$file"; done < <(find "$STAGE/dots" -type f -name '*.fish' -print0)
"${CZ[@]}" diff
"${CZ[@]}" status
ask_yes 'Apply this configuration?' || { log 'Configuration not applied; checkout unchanged.'; exit 0; }
# Back up target files, directory modes, symlinks, source edits and chezmoi settings.
"${CZ[@]}" managed --include=dirs,files,symlinks --path-style=absolute --nul-path-separator >"$STAGE/targets"
python3 "$SUPPORT" source-paths "$ROOT" "$STAGE" >>"$STAGE/targets"
CZ_CONFIG="$HOME/.config/chezmoi/chezmoi.toml"
printf '%s\0' "$CZ_CONFIG" "$STATE_DIR/tty-autostart" >>"$STAGE/targets"
BACKUP="$STATE_DIR/install-backup-$(date +%Y%m%d-%H%M%S)-${STAGE##*-}"
python3 "$SUPPORT" backup "$HOME" "$BACKUP" "$STAGE/targets"
ARMED=1
"${CZ[@]}" apply --verbose
noctalia config validate
python3 "$SUPPORT" commit "$ROOT" "$STAGE"
python3 "$SUPPORT" set-source "$CZ_CONFIG" "$SOURCE_ROOT"
if ((TTY_AUTOSTART)); then : >"$STATE_DIR/tty-autostart"; fi
ARMED=0
log "Configuration deployed. Recovery files: $BACKUP"
xdg-user-dirs-update || warn 'Could not update XDG user directories.'
mkdir -p -- "$HOME/Pictures/Screenshots" "$HOME/Videos/Recordings" "$HOME/Documents/Notes" \
    "$HOME/Music" "$HOME/.local/state/mpd/playlists" "$HOME/.local/share/mpd/lyrics"
chmod 700 "$HOME/.local/state/mpd"
fc-cache -f >/dev/null 2>&1 || warn 'Font cache refresh failed.'
# Service changes happen only after deployment/validation succeeds.
if ((!SKIP_SERVICES)); then
    enable_system() {
        local unit=$1
        if ! systemctl list-unit-files "$unit" --no-legend 2>/dev/null | awk '{print $1}' | grep -Fxq "$unit"; then
            warn "Unit unavailable: $unit"; return
        fi
        if ask_yes "Enable $unit at boot and start it now?"; then
            sudo systemctl enable --now "$unit" || warn "Could not enable $unit."
        fi
    }
    if systemctl is-active --quiet iwd.service || systemctl is-active --quiet systemd-networkd.service; then
        warn 'Existing network backend detected; NetworkManager was left untouched. Its VPN plugin needs NetworkManager.'
    else enable_system NetworkManager.service; fi
    enable_system bluetooth.service
    if systemctl is-active --quiet tlp.service || systemctl is-active --quiet tuned.service; then
        warn 'Existing power manager detected; power-profiles-daemon was left untouched.'
    else enable_system power-profiles-daemon.service; fi
    if systemctl --user show-environment >/dev/null 2>&1; then
        systemctl --user daemon-reload || warn 'Could not reload user units.'
        for unit in pipewire.socket pipewire-pulse.socket wireplumber.service; do
            systemctl --user enable --now "$unit" || warn "Could not enable $unit."
        done
        if systemctl is-active --quiet mpd.service; then
            warn 'System MPD is active; the MPD user service was not started to avoid a port conflict.'
        elif ask_yes 'Enable the configured MPD user service?'; then
            systemctl --user enable --now mpd.service || warn 'Could not enable MPD.'
        fi
    else warn 'No user service manager available; enable audio/MPD after logging in.'; fi
fi
fish_path=$(command -v fish)
if [[ "$(getent passwd "$(id -un)" | cut -d: -f7)" != "$fish_path" ]] && ask_yes 'Set Fish as your login shell?'; then
    if grep -Fxq "$fish_path" /etc/shells; then
        sudo chsh -s "$fish_path" "$(id -un)" || warn 'Could not set the login shell.'
    else warn 'Fish is missing from /etc/shells; check the package installation.'; fi
fi
for optional in mpvpaper spicetify; do command -v "$optional" >/dev/null || warn "Optional command missing: $optional (see AUR manifest)."; done
if [[ ! -e /dev/video10 ]]; then warn 'Android embedded preview needs a separately configured V4L2 loopback device; standalone scrcpy remains available.'; fi
log 'Installation finished. Start/restart Hyprland, then run: bash ~/.dotfiles/post-install.sh'
log 'No running compositor was explicitly reloaded.'
if ((${#WARNINGS[@]})); then printf 'Warnings:\n'; printf '  - %s\n' "${WARNINGS[@]}"; fi
