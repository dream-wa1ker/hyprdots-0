# hyprdots

My Arch Linux desktop, built around **Hyprland, Noctalia, Lua, and chezmoi**. Hyprland handles windows and input, Noctalia provides the shell, and the configs are split into files I can find and change without digging through the whole setup.

![Desktop overview](assets/desktop.png)

This is my daily configuration. Some paths and application choices are personal, so read the scripts and preview `chezmoi diff` before applying it to another machine. Run the installer as your normal user.

Last checked against the local setup on **10 December 2026**, with **Hyprland 0.57.2** and **Noctalia 5.7.0** installed. Screenshots show earlier states of the desktop, mostly Nord. The existing images are kept as placeholders until I replace them.

## Contents

- [Features](#features)
- [Installation](#installation)
- [First login](#first-login)
- [Profiles and theming](#profiles-and-theming)
- [Hyprland](#hyprland)
- [Keybindings](#keybindings)
- [Noctalia](#noctalia)
- [Terminals](#terminals)
- [Neovim](#neovim)
- [Fish and Starship](#fish-and-starship)
- [Music](#music)
- [Other tools](#other-tools)
- [Dotfiles workflow](#dotfiles-workflow)
- [Repository layout](#repository-layout)
- [Troubleshooting](#troubleshooting)
- [Current limits](#current-limits)
- [Security](#security)

## Features

- Lua-based Hyprland config with core defaults, personal overrides, and shared libraries.
- Application records shared by launch shortcuts and floating-window rules.
- Binding IDs for remapping, disabling, or replacing shortcuts without copying every field.
- Workspace groups, special workspaces, placement presets, and four layouts.
- Stable forward/backward window cycling, raise-on-focus, and modifier gestures for the scratchpad.
- Noctalia panels for wallpapers, notes, focus timing, recording, OCR, and other desktop controls.
- Four profiles: **Malachite**, **Nord**, **Black**, and **Foresto**; `profiles/.current` selects the default.
- Profile switching with locking, palette verification, file snapshots, and recovery.
- Kitty and Foot, Fish with Starship, and Neovim built on LazyVim.
- MPD/rmpc configuration on the client side, CAVA, and desktop media controls.
- chezmoi deployment, package manifests, staged installation, and tested configuration recovery.

## Installation

### Requirements

- Arch Linux, or a compatible Arch-based system with pacman and systemd.
- A normal user with sudo access and working package mirrors.
- The repository cloned at **`~/.dotfiles`**. Custom XDG config/state locations are rejected because the saved configuration targets the standard home paths. Existing chezmoi configuration must use TOML; alternate JSON/YAML files are detected before installation and left untouched.

The installer requires **Hyprland 0.57.2+**, **Noctalia 5.7.0+**, **Yazi 26.9.1+**, and **Python 3.11+**. They are included in the package manifest alongside the desktop, development tools, preview/search tools, and enabled plugins' repository dependencies.

### Clone and check

```bash
git clone https://github.com/cobra-r9/hyprdots-0.git ~/.dotfiles
cd ~/.dotfiles
less install.sh
cat packages/arch-desktop.txt packages/aur-optional.txt
bash install.sh --check
```

`--check` is read-only. It reports missing installed packages, checks application versions, and validates the selected profile's plugin list. Missing packages produce a nonzero result; this is expected before installation.

### Install

```bash
bash install.sh
# Or choose a profile explicitly:
bash install.sh --profile malachite
# Include reviewed optional AUR integrations using an existing yay or paru:
bash install.sh --with-aur
```

Without `--profile`, the installer uses `profiles/.current`. It performs a full `pacman -Syu --needed` transaction, then prepares a private staging copy and previews chezmoi changes. Home paths are personalized in staging. Declining configuration deployment leaves the checkout unchanged; earlier package upgrades remain installed.

After approval, backups must complete before configuration is applied. Backups include existing files, symlinks, directory permissions, planned source edits, and the chezmoi configuration. A failed apply, validation, or source commit restores those files and removes newly deployed managed files. Success commits the personalized source and sets chezmoi's source directory without discarding unrelated settings.

| Option | Effect |
| --- | --- |
| `--check` | Read-only package, version, and profile checks |
| `--profile NAME` | Install the named profile |
| `--with-aur` | Install the optional AUR manifest through existing yay/paru |
| `--yes` | Accept installer and package-manager prompts; sudo authentication may still be required |
| `--no-services` | Skip all system and user service changes |
| `--tty-autostart` | Opt in to local Fish login startup on tty1 |

The optional AUR manifest includes Bibata/appearance packages, mpvpaper, and Spicetify. Missing optional commands are reported. Android's embedded preview additionally needs a dedicated V4L2 loopback device configured for the machine; standalone ADB/scrcpy controls are installed without loading kernel modules or changing user groups.

Service setup runs after config validation. An active iwd/networkd backend is preserved, and an active TLP/tuned power manager is preserved. PipeWire user units and the configured MPD user service are offered when the user service manager is available. A running system MPD service prevents starting a conflicting user instance. No compositor reload is issued by the installer.

Private recovery directories live at `~/.local/state/hyprdots/install-backup-*/`, containing `manifest.json` and file copies. To restore a chosen backup manually:

```bash
python3 ~/.dotfiles/scripts/install-support.py restore "$HOME" /path/to/install-backup
```

The installer is covered by `python3 -B tests/installer.py`: 21 cases use real chezmoi with temporary homes and mocked package/service commands, covering successful deployment, reruns, recovery, source preservation, private state permissions, service conflicts, plugin failures, guarded TTY startup, and a real MPD process isolated on a private Unix socket. The complete current source was also staged for an alternate home and passed Lua/TOML/Fish syntax checks. A fresh physical/virtual Arch installation has not been performed by these tests.

File recovery does not downgrade packages or undo later service/account changes. Staging uses hardlinks where possible; atomic edits keep the checkout unchanged until deployment succeeds. Personalization still changes the local checkout after success, so avoid committing another machine's home paths back upstream.

## First login

1. Start Hyprland through a display manager or `start-hyprland` from a TTY.
2. Run `bash ~/.dotfiles/post-install.sh`. It reads the selected profile's plugin list, ensures the plugins are downloaded, waits for template metadata, and applies the profile through the verified switcher. Retry after resolving any reported plugin/download failure. `--yes` accepts its initial prompt.
3. Open Neovim and let its plugin manager finish. Add your own accounts and music library. Spotify must be launched once before Spicetify can patch its client; the optional theming hook expects an existing configured Spotify/Spicetify installation.
4. Press **Super + K** to open the live shortcut viewer.

Fish's guarded `conf.d/auto-Hypr.fish` starts Hyprland only after `--tty-autostart`, on a local interactive login on tty1, with no graphical session or SSH connection. Remove `~/.local/state/hyprdots/tty-autostart` to turn that opt-in off. `auto-Hypr.fish` at the old path remains a compatibility shim. Starship is initialized once through `conf.d/starship.fish`.

## Profiles and theming

Noctalia generates the application colors. Profiles store the shell settings used to select those colors and the wallpaper.

| Profile | Palette | Saved wallpaper |
| --- | --- | --- |
| `nord` | Built-in Nord | `nord/nord_alone_tree.png` |
| `black` | Monochrome wallpaper palette with pure-black dark surfaces | `black/deer.jpg` |
| `foresto` | Wallpaper-derived tonal-spot palette | `foresto/blush.jpg` |
| `malachite` | Wallpaper-derived tonal-spot palette | `malachite/blue-neon.jpg` |

Wallpaper paths are relative to `~/Pictures/Wallpapers/`.

**The selected default comes from `profiles/.current`**; pass `--profile NAME` to choose a different profile during installation. The profile name comes from the saved settings, not the inactive `theme.builtin = "Nord"` value: `theme.source = "wallpaper"` selects the wallpaper palette.

### Malachite

![Malachite screenshot placeholder](assets/desktop.png)

*Previous desktop image, kept here until I replace it with a Malachite screenshot.*

### Nord

![Nord profile](assets/profile-nord.png)

### Black

![Black profile](assets/profile-black.png)

The Black profile also has a Hyprland border override, applied when the generated primary color is white.

### Switch profiles

```bash
~/.dotfiles/scripts/profile-switch
~/.dotfiles/scripts/profile-switch nord
~/.dotfiles/scripts/profile-switch black
~/.dotfiles/scripts/profile-switch foresto
~/.dotfiles/scripts/profile-switch malachite
~/.dotfiles/scripts/profile-switch --list
```

The picker is bound to **Super + Alt + Space**.

The switcher takes a lock, validates the candidate, and snapshots the covered settings/theme files. It copies the profile into place, records `profiles/.current`, asks Noctalia to regenerate, and verifies the expected palette across required app outputs.

Those outputs must agree and settle for three seconds. A generation failure times out after 45 seconds and triggers recovery. On success it reloads/checks Hyprland, runs the optional profile hook, and captures selected live files with chezmoi. A later hook or capture failure is reported as a warning after activation.

Snapshots live in `~/.local/state/hyprdots/backups/switch-*/`, with a manifest and numbered file copies. Ten snapshots are retained. Coverage is defined in `scripts/profile-theme.py`. Snapshot discovery includes both the current and target profile outputs before mutation; existing discovered user files are captured after success. Yazi flavor/syntax/Git files are included in verification and settling checks. Discovery never executes template hooks. Obsidian vault files reached through the external `~/Workspace` symlink remain in snapshots but are regenerated from their saved template rather than imported into chezmoi. System browser policies under `/etc`, Papirus icon-tree mutations, desktop settings, Spotify application patching, compiled caches, and LibreOffice extension registration are not portable user-file backups: recovery asks Noctalia to regenerate/reapply the previous theme. These side effects cannot be promised byte-for-byte rollback.

**Changing wallpaper directly does not automatically save it into the profile or run `chezmoi add`.** Noctalia updates the live colors, but automatic wallpaper capture has not been installed. The saved profile can therefore differ from your current wallpaper.

Profiles are still complete shell-settings snapshots. Switching appearance can also change plugins and panel preferences. All four profiles now save the same 10 built-in and 22 community template selections as the live settings on 10 December, including Spicetify and Yazi. These lists are saved selections, not an automatic synchronization service.

## Hyprland

![Hyprland](assets/hyprland.png)

The entry point is `~/.config/hypr/hyprland.lua`. Shared settings load first, ordinary modules apply their matching custom overrides, custom functions are merged before bindings are built, and manual colors apply after Noctalia's generated theme.

### Layouts and workspaces

- Dwindle is the default; F12 cycles scrolling, dwindle, master, and monocle.
- Super + Space toggles dwindle and scrolling.
- Super + digit selects a slot in the current group of ten; 0 means slot 10.
- Ctrl + Super + digit selects a group while preserving the slot.
- Special workspaces hold scratch space, communication apps, and the system monitor.
- Super + Z enters placement mode for halves, quarters, centering, fill, and restore.
- Ctrl + Tab / Ctrl + Shift + Tab cycle grouped windows. Alt + Tab / Shift + Alt + Tab cycle and raise windows on the current workspace in a stable order, including inactive monocle tiles. Floating windows retain their layer above tiled windows.

### Focus and floating launch geometry

Alt + Tab cycles forward and Shift + Alt + Tab cycles backward on the focused window's workspace. The selector includes inactive monocle tiles and uses stable window IDs instead of stacking order, so raising a window does not intentionally reorder the cycle. Native focus rules still decide whether a target can receive focus. Fullscreen workspaces use the native cycling path.

The global focus handler also raises windows selected by other means. Set `raiseOnFocus = false` in `custom/variables.lua` to disable that automatic handler; Alt + Tab still explicitly raises its selected window.

Floating windows remain above tiled windows in Hyprland's renderer. A focused tiled window cannot be raised over a floating one by this configuration.

Super + Shift + T requests a floating Dolphin at 1000 × 600, position (100,100) relative to the monitor. The geometry helper emits only `move` for explicit coordinates: sending `center = false` alongside it cleared the position in Hyprland 0.57.2. Launch rules take priority over ordinary window rules.

### Touchpad and special workspaces

| Gesture | Action |
| --- | --- |
| Three fingers left/right | Change normal workspace |
| Three fingers up | Show the `special:special` scratchpad |
| Three fingers down | Hide that scratchpad |
| Shift + three fingers down | Send the focused window to the scratchpad without following it |
| Shift + three fingers up | Return the focused scratchpad window to the normal workspace underneath |
| Ctrl + three fingers up | Show the music workspace |
| Ctrl + three fingers down | Hide the music workspace |
| Three-finger pinch | Toggle fullscreen |
| Four fingers down | Run the configured sleep command |

Showing an already open scratchpad and hiding an already closed one do nothing. Shift + up acts only on a window in `special:special`; it returns the window to the normal workspace currently underneath, rather than remembering where the window originally came from. If other scratchpad windows remain, the scratchpad stays open.

The Shift gestures live in `custom/gestures.lua`; plain up/down live in `hyprland/gestures.lua`. The shared actions are in `hyprland/lib/scratchpad.lua`. These callbacks run after the gesture threshold; they do not provide the native special-workspace gesture's continuous animation.

**Empty-special behavior is global.** `misc.close_special_on_empty = true` applies to every special workspace. In the installed 0.57.2 build, silently moving the last window out left the empty workspace open. `lib/special_workspaces.lua` checks after window moves/closes and hides only empty active special workspaces across monitors. It respects that native setting, so setting it to false also disables the fallback.

### Customize

For ordinary personal changes, use `~/.config/hypr/custom/`. Core defaults remain editable under `hyprland/`; the recent shared Noctalia panel bindings live there. Do not hand-edit generated `noctalia.lua` for a lasting color change.

| File | Use |
| --- | --- |
| `custom/variables.lua` | Apps, geometry, opacity, gaps, rounding, cursor, shared settings |
| `custom/keybinds.lua` | Add, remap, replace, or disable bindings by ID |
| `custom/functions.lua` | Reusable callbacks |
| `custom/rules.lua` | Window, workspace, and layer rules |
| `custom/input.lua`, `custom/gestures.lua` | Input and gesture settings |
| `custom/decoration.lua`, `custom/animations.lua` | Window appearance and animations |
| `custom/execs.lua` | Session-start commands and event callbacks |
| `custom/colors.lua` | Colors applied after the generated theme |
| `hyprland/lib/` | Implementation of app records, geometry, and registration |

Keybindings no longer belong in `variables.lua`. To remap an existing binding, insert a partial record in the existing custom return table:

```lua
{ id = "terminal", key = "SUPER + ALT + Return" },
```

For a new command:

```lua
{
    id = "mySystemMonitor",
    key = "SUPER + ALT + Y",
    description = "Open system monitor",
    build_action = function()
        return hl.dsp.exec_cmd("kitty -e btop")
    end,
},
```

Keep the file's existing imports and entries. `build_action` constructs the dispatcher at load time; it does not execute the command then. Disable a default with `{ id = "mediaStop", enabled = false }`.

```bash
luac -p ~/.config/hypr/custom/keybinds.lua
hyprctl reload
hyprctl configerrors
hyprctl rollinglog
```

## Keybindings

![Hyprland keybinding cheatsheet](assets/keybindings.png)

The live viewer is the reference for what actually registered:

```bash
~/.dotfiles/scripts/keybinds.sh --list
```

| Keys | Action |
| --- | --- |
| Super | Launcher |
| Super + Enter | Default terminal |
| Super + B / E / T | Browser / editor / file manager |
| Super + K | Shortcut viewer |
| Super + V | Clipboard history |
| Super + Tab | Window switcher |
| Super + F | Pomodoro heatmap panel |
| Super + H | Notes |
| Super + W | Wallpaper hub |
| Super + Alt + W | Built-in wallpaper picker |
| Super + Shift + W | mpvpaper picker |
| Super + Alt + Shift + W | Wallhaven browser |
| Super + Shift + D | Android Connect |
| Super + ; | Media Downloader |
| Super + Alt + Space | Profile picker |
| Super + Alt + L | Toggle Noctalia light/dark mode |
| Super + M | Show / hide music workspace |
| Super + Alt + M | Toggle Noctalia media popout |
| Super + Ctrl + M | Launch Spotify and show music |
| Alt + Tab / Shift + Alt + Tab | Focus and raise next / previous window |
| Super + Shift + S | Region screenshot |
| Super + X | Region OCR |
| Super + G | Live annotation |
| Super + R / Shift + Super + R | Start recording / select region |
| Super + Alt + R | Stop recording |
| Super + L | Lock |
| Super + S / D / Y | Scratch / communication / system-monitor workspace |
| Super + Z | Placement mode |
| Super + Space / F12 | Toggle / cycle layouts |

Media Downloader is currently `SUPER + semicolon`, without Shift. On a US layout, a physical Super + colon combination would be `SUPER + SHIFT + semicolon`.

Modifier aliases share one collision identity. Press/release, press/long-press, and click/drag pairs can coexist, as can non-overlapping device-name include/exclude lists. Ordered key chords remain distinct. Wildcard modifiers and universal submaps are checked for overlap. Placement cancellation bindings retain priority. The first registered shortcut otherwise wins a collision. A remapped core binding can recover to its original key after other requested keys have registered, if that original key is free. Check the warning and live viewer after a conflicting remap.

## Noctalia

![Noctalia shell](assets/noctalia.png)

Noctalia provides the bar, launcher, control center, notifications, clipboard, lock screen, wallpaper controls, and desktop widgets. Its templates also carry colors into supported apps.

Authored support configuration is under `~/.config/noctalia/`. Persisted shell settings are in `~/.local/state/noctalia/settings.toml`. The latter can override values from the config directory.

### Light and dark mode

Super + Alt + L, defined in `custom/keybinds.lua`, runs `noctalia msg theme-mode-toggle`. Noctalia updates its live mode and enabled theme templates. This does not rewrite a saved profile or commit anything.

The profile verifier still supports explicit dark-mode snapshots only. Saving light-mode live settings over a profile will cause profile preflight to reject it until light-mode verification is implemented.

### Profile differences reviewed on 10 December

Template selections are aligned, but the remaining shell settings are intentionally separate snapshots:

- Shloka is intentionally exclusive to Malachite; the other three profiles retain their own desktop/lockscreen widgets.
- All four profiles show passive tray icons (`hide_passive = false`), including Spotify.
- All four profiles enable Android Connect and place its bar widget on their secondary bar. Foresto retains its different bar positions and default-bar panel anchoring.
- Black saves Media Downloader output to `~/Videos/Videos` and enables whole-playlist downloads; Foresto uses a top-center panel, while the other snapshots use bottom-center.
- Desktop/lockscreen widget layouts differ. Malachite uses a Nord lockscreen image; this is a saved choice, not a missing file. All saved wallpaper paths currently exist.
- No configured plugin-backed widget references a disabled plugin. All 22 selected community templates have local metadata, and their static output paths have no duplicates. Dynamic hook destinations and concurrent runtime behavior were not exercised.
- Profile rollback/capture discovers selected built-in, community, and user template outputs from local metadata, including Yazi, Spicetify, Eza, Lazygit, Tmux, and other enabled user-file outputs. Reviewed hook-edited configuration files are included. Missing metadata or unknown dynamic output resolvers fail discovery instead of silently omitting files. Post-install plugin setup follows the selected profile, including Malachite-only Shloka.

### Current plugins

| Plugin | Purpose |
| --- | --- |
| `fel/ocr` | Screen text recognition |
| `yuuto/arch-updater` | Arch package updates |
| `jamesfeeder/special-workspaces` | Special-workspace indicators |
| `andrewdems/vpn-manager` | NetworkManager and VPN controls |
| `h-jangra/region-recorder` | Region and fullscreen recording |
| `noctalia/notes` | Notes panel |
| `aristides/udiskie` | Removable-media integration |
| `demencia89/androidconnect` | Android device integration |
| `cero800/arch-audit` | Arch package security information |
| `omerfuyar/media-downloader` | Media downloads |
| `adam-gassem/pomodoro-heatmap` | Focus timer and activity heatmap |
| `noctalia/mpvpaper` | Animated wallpaper picker |
| `noctalia/wallhaven` | Wallhaven wallpaper browser |
| `ashur-d/wallpaper-widget` | Wallpaper hub |
| `ankitkumar/shloka` | Gita / Shloka widget |


`post-install.sh` has not caught up with that list. It still references the old Pomodoro and deprecated keymap plugin, and omits newer panels. Review/update its list before using it on another installation.

```bash
noctalia msg plugins list
noctalia msg plugins enable noctalia/wallhaven
noctalia config validate
```

The Super + K viewer uses the repository script and Fuzzel. It does not depend on the old keymap plugin.

### Theme integrations

Starship is selected as a **community** template. Fastfetch's installed hook requires strict JSON, so the current `config.jsonc` intentionally has no comments or trailing commas.

The custom Obsidian template targets the configured vault explicitly. Its input uses resolved paths rather than `/home/$USER/`, which Noctalia treated literally. If you move the vault, update the template output path and the profile script's vault setting together.

## Terminals

### Kitty

![Kitty terminal](assets/kitty.png)

Kitty is the default, with Fish, Noctalia colors, tabs, splits, and a search helper. Alt + Enter opens a tab, Alt + H/V opens splits, Alt + arrows moves between panes, and Ctrl + F searches output.

Edit behavior in `kitty.conf`; the included `themes/noctalia.conf` is generated.

### Foot

![Foot terminal](assets/foot.png)

Foot is the alternative, with matching colors and built-in search. It uses Ctrl + C for copy and Ctrl + Shift + C for the interrupt character. Its palette is included from `themes/noctalia`.

Changing `apps.terminal` in the Hyprland variables overrides also changes how terminal-wrapped applications launch.

## Neovim

![Neovim](assets/neovim.png)

Neovim uses LazyVim and a generated Base16 palette. Plugin settings live in `lua/plugins/`; options, keymaps, and autocommands live in `lua/config/`.

Custom additions include save/quit mappings, man-page pickers with section filters, and starter templates for C and assembly. clangd and LuaLS start normally; Bash and Python servers are configured for on-demand activation. Conform selects clang-format, shfmt, and Black for their corresponding file types.

`lua/matugen.lua` is generated by Noctalia. Its name does not require a separate Matugen daemon. Put persistent editor changes in authored config rather than that generated palette.

## Fish and Starship

![Fish and Starship](assets/fish.png)

Fish has Starship initialization, eza-based listings, navigation aliases, Git shortcuts, and chezmoi helpers.

`dotsadd` means `chezmoi add`. `dotsapply` means `chezmoi apply`. Neither commits or pushes changes. Keep prompt layout outside Starship's generated palette block.

Some navigation aliases point to my own Workspace paths. Change them for your machine.

## Music

### Spotify workspace

Spotify runs through the separately installed `spotify-launcher`, with Spicetify managed separately. Windows matching its `Spotify`/`spotify` class open floating in `special:music`. The open-event handler reveals music after a new Spotify window maps, since special-workspace rules otherwise route silently.

Super + M toggles music; Super + Alt + M toggles the Noctalia media popout. Ctrl + three-finger up shows it; Ctrl + three-finger down hides it. These controls do not launch Spotify or open an empty overlay. Super + Ctrl + M launches Spotify and reveals music, including an already-running instance.

The current floating rectangle is 1168 × 810 at monitor-local (726,365), also recorded as the launch defaults in `custom/variables.lua`. Showing and hiding music keeps the existing window alive and preserves later manual size/position changes. Those later changes are not saved across closing Spotify or rebooting.

The global empty-special handler hides music when its final window closes or leaves; other music windows keep it open. Routing is in `custom/rules.lua`, shortcuts in `custom/keybinds.lua` and `custom/gestures.lua`, and automatic reveal in `custom/execs.lua`.

### rmpc and MPD

![rmpc music client](assets/rmpc.png)

rmpc connects to MPD at `127.0.0.1:6600` and includes lyrics, notifications, album art, and an embedded visualizer. It currently selects its own **Nord** theme; it does not follow the desktop profile.

The managed `mpd/mpd.conf` supplies a per-user server on loopback port 6600, PulseAudio/PipeWire output, and a matching visualizer FIFO under `~/.local/state/mpd/`. The installer creates its private state/playlists directories and offers the user service. Add music to `~/Music` or edit `music_directory`; an existing system MPD instance needs to be resolved separately before enabling the user service.

### CAVA

![CAVA visualizer](assets/cava.png)

Standalone CAVA has its own config, generated colors, and additional shaders. It is separate from rmpc's embedded visualizer.

## Other tools

### Yazi

Yazi is also configured under `~/.config/yazi/`, with a personal home dashboard, Git indicators, Yatline, pane borders, content search, media previews, and a hex-preview fallback. Its plugin sources and pinned dependencies are included in chezmoi. The main Hyprland file-manager shortcut still launches Dolphin.

Yazi and its dashboard, search, and preview dependencies are included in the standard Arch package manifest. The hex preview uses `xxd` from `vim`. Configuration/plugin files are captured in chezmoi; the dashboard history database stays local. The `noctalia-theme` plugin reads the generated flavor at startup and on native theme events, updating Yatline and content-search colors. A user template in `~/.config/noctalia/yazi.toml` generates native Git indicator colors. The dashboard reads that same flavor when opened or refreshed with `r`. Start a new Yazi session once after installing the plugin; later theme changes update its bars/search automatically.

### Capture tools

![Screenshot and capture tools](assets/capture.png)

The capture setup uses grim, slurp, Swappy, recording tools, and Tesseract, alongside Noctalia's capture/plugin commands. Confirm the relevant plugin and executable are present when a shortcut does nothing.

### Quick notes

![Noctalia quick notes panel](assets/notes.png)

Super + H opens the notes panel. The configured notes directory can be changed to another folder or an Obsidian vault.

### File manager and browser

![Dolphin file manager](assets/dolphin.png)

Dolphin is the file manager. Install Konsole separately if you want its embedded terminal integration.

![Chromium browser](assets/chromium.png)

Chromium is the default browser. Changing the Hyprland app record changes its launch shortcut, not every desktop URL association.

## Dotfiles workflow

chezmoi deploys `dots/` into your home directory. `.chezmoiroot` selects that source tree; attributes such as `dot_`, `executable_`, `private_`, and `literal_` control deployed names and permissions.

```bash
chezmoi source-path
chezmoi diff
chezmoi status
```

For a live edit:

```bash
$EDITOR ~/.config/hypr/custom/keybinds.lua
hyprctl reload
hyprctl configerrors
chezmoi add ~/.config/hypr/custom/keybinds.lua
git -C ~/.dotfiles diff -- dots/dot_config/hypr/custom/keybinds.lua
git -C ~/.dotfiles add dots/dot_config/hypr/custom/keybinds.lua
git -C ~/.dotfiles commit -m "Update Hyprland keybindings"
```

`chezmoi apply` deploys source to live files. `chezmoi add` captures live files into source. Git records the source separately. Review generated theme changes before staging them with an unrelated edit.

`scripts/import-wallpapers.sh [directory]` copies new wallpapers into the source collection without replacing existing names. It does not update a changed image that keeps the same filename.

## Repository layout

```text
~/.dotfiles/
├── .chezmoiroot
├── install.sh
├── post-install.sh
├── packages/
│   ├── arch-desktop.txt
│   └── aur-optional.txt
├── profiles/
│   ├── .current
│   ├── nord/
│   ├── black/
│   ├── foresto/
│   └── malachite/
├── scripts/
│   ├── profile-switch
│   ├── profile-theme.py
│   ├── profile-init
│   ├── keybinds.sh
│   └── import-wallpapers.sh
├── tests/
│   ├── profile-switch.py
│   └── window-cycle.lua
├── dots/
│   ├── dot_config/hypr/
│   ├── dot_config/noctalia/
│   ├── dot_config/nvim/
│   ├── dot_config/fish/
│   ├── dot_config/kitty/
│   ├── dot_config/foot/
│   ├── dot_config/yazi/
│   ├── dot_local/state/private_noctalia/settings.toml
│   └── Pictures/Wallpapers/
└── assets/
```

## Troubleshooting

| Problem | Check |
| --- | --- |
| Installer cannot find a package | Name and enabled repositories; AUR entries belong in the optional manifest |
| Hyprland will not start | Installed version, live Lua entry point, and the startup log if using the TTY helper |
| Missing Noctalia panel | Run its command directly, list enabled plugins, and inspect Noctalia's log |
| Stale app colors | Generated output, the app's include/config, template-hook errors, and reload behavior |
| Profile switch fails | The verifier's specific error and snapshot location; check its supported palette/mode limits |
| Another switch is running | Let it finish; the lock file's existence alone is not a stuck lock |
| Font fallback | Use `fc-match` for the font named in the app config |
| Keyring asks for a password | Starting GNOME Keyring does not configure PAM to unlock it during TTY login |

```bash
hyprctl configerrors
hyprctl rollinglog
noctalia config validate
noctalia msg plugins list
tail -n 100 ~/.cache/noctalia/noctalia.log
systemctl --user status mpd.service
python3 ~/.dotfiles/tests/profile-switch.py
lua ~/.dotfiles/tests/window-cycle.lua
```

The profile test uses mocks and temporary files; it does not change the running desktop. Nord, Black, and Foresto were tested live during the earlier switcher update. Malachite was checked against its saved, managed, and live wallpaper settings during this documentation update; the switcher was not rerun.

## Current limits

- Profile verification supports explicit dark mode, wallpaper palettes using one palette image across configured monitors, and the built-in Nord anchors. Other modes and palette sources need verifier support first.
- Profiles still replace full shell settings. Direct wallpaper changes do not automatically update profiles or chezmoi.
- Power-saver restoration across reloads and PiP restoration after monitor changes still need work.
- Collision detection handles modifier aliases, activation phases, submap overlap, and literal device-name include/exclude lists. Layout-dependent keycode/keysym aliases and overlapping device tags still require runtime knowledge.
- Installation still needs working package mirrors, sudo authorization, and a graphical login for post-install plugin/theme setup. Hardware-specific Android loopback setup and account authentication remain manual.
- KDE file-picker routing and its backend are managed. ydotool is not required by the current Hyprland bindings and is not provisioned by this installer.

### Review notes — 7 December 2026

The review covered all 39 Lua files in the live Hyprland directory and compared them with chezmoi source. Syntax checks passed, Hyprland reported no config errors, and the live registry contained 181 bindings with no exact duplicate registrations. The profile-switch and window-cycle regression checks passed. The new gesture actions and global empty-special handling were tested live during their implementation; physical touchpad recognition and multi-monitor hardware behavior still need testing on those devices.

These defects remain open; this documentation pass does not mark them fixed:

| Area | Finding |
| --- | --- |
| Collision aliases | Fixed 10 December: native modifier aliases normalize together, while ordered chords and sided modifiers retain their distinctions. |
| Collision flags | Fixed 10 December: activation phases and literal device-name filters are considered; wildcard modifiers and universal submaps are checked for overlap. Offline coverage is in `tests/keybinds.lua`. |
| Power-saver restoration | Restore uses values from `variables.lua` and forces animations on, rather than restoring the runtime state before activation. Reload resets visuals while leaving the marker file. |
| Shell paths | `vars.shell` permits an executable path, but power saver passes it to `pkill/pgrep -x`, which match process names. A path such as `/usr/bin/noctalia` does not identify the `noctalia` process. |
| PiP restoration | PiP restores saved absolute position/size without the monitor-aware clamping used by placement restoration. Display changes can make the restored window inaccessible. |
| Terminal-editor geometry | Floating launch by app ID can use an editor's geometry, but F11 later resolves only the window class. A terminal-hosted editor shares Kitty's class and loses its editor-specific geometry on that path. |
| Cycle ID comparison | Fixed 10 December: all IDs use length followed by lexical ordering, including address fallbacks, without numeric conversion. |

Workspace arithmetic was also fixed on 10 December: non-positive or invalid workspace IDs use workspace 1 as the group/slot reference. Numbered workspace behavior is unchanged. Offline regression coverage lives in `tests/window-cycle.lua` and `tests/workspace-arithmetic.lua`; both accept an optional config directory to check the deployed copy.

The power-saver and PiP findings were already deferred; they remain pending. The registry tests reproduced the alias and press/release cases in isolation; a temporary inactive native submap confirmed that SUPER and MOD4 resolve to the same modifier mask, then its bindings were removed. The terminal-editor and ID-order cases were checked with isolated Lua reproductions.

Noctalia validation passed with two stale-plugin-settings warnings: old keymap settings in persisted state and old Pomodoro settings in `~/.config/noctalia/config.toml`. These are cleanup items, not a Hyprland startup failure. Earlier live tests confirmed the 0.57.2 empty-special silent-move discrepancy; the global fallback handles that case.

## Security

Review scripts, plugins, and AUR build files before enabling them. Commands in startup files and shortcuts run with your user's permissions.

Noctalia settings may contain account or plugin data. Review diffs before sharing or committing them; use `noctalia config export merged --credentials omit` when collecting diagnostics.

Installer archives and profile snapshots are recovery aids, not full system backups.

---

The [wiki](https://github.com/cobra-r9/hyprdots-0/wiki) covers the configuration in more detail and is maintained as a separate Git repository. Updating its local checkout and publishing it are separate steps.

If you spot a discrepancy, open an issue with the relevant config and logs. Suggestions, new profiles, and focused pull requests are welcome.
