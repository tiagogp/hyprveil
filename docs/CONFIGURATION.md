# Configuration and persistent state

Hyprveil separates managed configuration from user choices. Files below
`~/.config` are template-owned and replaced as whole trees during an upgrade;
choices below `$XDG_STATE_HOME/hyprveil` are never part of that replacement.
Normally, `$XDG_STATE_HOME` is `~/.local/state`.

## Managed configuration

| Area | Primary files | Reload |
|---|---|---|
| Hyprland | `~/.config/hypr/*.conf` | `hyprctl reload` |
| Hardware | `~/.config/hypr/profiles/active.conf` | `hyprctl reload` |
| Motion | `~/.config/hypr/motion/active.conf` | selector reloads automatically |
| Quickshell | `~/.config/quickshell` | watches files; restart with `notification-daemon.sh restart` after whole-tree deploys |
| Legacy Waybar | `~/.config/waybar/config.jsonc`, `style.css` | restart Waybar only when using it manually |
| Notification fallbacks | `~/.config/swaync` or `~/.config/mako` | `notification-daemon.sh restart` |
| Wallpaper | `~/.config/hypr/hyprpaper.conf` | restart Hyprpaper, then restore |
| Launcher and terminal | `~/.config/rofi`, `~/.config/kitty` | reopen the application |
| GTK and Qt | `~/.config/gtk-*`, `~/.config/qt*ct` | reopen applications |

Edit the repository copy when a customization should survive a future deployment.
The main customization points are `neutrals.conf`, `colors.conf`, `variables.conf`,
`monitors.conf`, `animations.conf`, `keybindings.conf`, `autostart.conf`,
Quickshell QML, and the fallback Waybar/SwayNC/Mako styles.
Applications that cannot import Hyprland variables no longer mirror colors by
hand: they are generated from the single source of truth by `accent.sh render`
(see below). Kitty tab/session helpers live in `config/kitty/hyprveil-session.sh`.

## Tokens and accents

### Ateliê desktop

The default shell uses graphite frosted surfaces, JetBrains Mono text, Funnel
Display titles, and compact padding. Hyprland owns the blur (size 8, two passes);
inner cards do not allocate their own shadow textures. Kitty keeps its text
opaque over a background opacity of 0.74 and 12/16px window padding.

Open Quick Settings → Preferences → Barra superior → Estilo to choose **Ilhas**
(three separated surfaces) or **Inteira** (one bar). Both modes keep the clock
at the horizontal center of the output, independent of side content. Narrow
outputs reduce secondary controls instead of pushing the clock off-center.
The transparent gaps between islands pass pointer input through to the desktop.

The choice is stored as `bar.layout` (`islands` or `continuous`) in
`$XDG_STATE_HOME/hyprveil/settings.json`. Existing settings gain this key without
resetting the dock, workspaces, scenes, or other choices. It can also be set
through the settings owner:

```bash
~/.config/hypr/scripts/settings-store.sh set '{"bar":{"layout":"continuous"}}'
~/.config/hypr/scripts/settings-store.sh set '{"bar":{"layout":"islands"}}'
```

The preferred popup monitor applies to the launcher, control center, calendar,
preferences, and other modal surfaces. If that display is disconnected, popups
fall back to the focused output, then the first available output. Geometry uses
logical screen dimensions so mixed scaling does not apply the scale twice.

### Glass: blur, opacity and dither

The terminal and the shell's bar, dock, dialogs, panels, notifications and OSD
share one dark glass: `$bg-glass` at `$glass-alpha` over the compositor's live blur.
Settings > Aparência > Vidro, or `glass.sh`, chooses what happens behind it:

```bash
~/.config/hypr/scripts/glass.sh blur none|light|medium|strong
~/.config/hypr/scripts/glass.sh opacity 50-100
~/.config/hypr/scripts/glass.sh dither off|default
~/.config/hypr/scripts/glass.sh dither custom STRENGTH DOT BAR
```

`STRENGTH` is 5 to 100 percent, `DOT` the cell size in pixels (1 to 8) and `BAR`
the size on the bar and dock (0 to 8, 0 for none). The default is 45, 3 and 3,
over strong blur.
The lock, resting and login screens follow the same choice.

The dither is a Bayer 4x4 pattern with square cells and a few tones, drawn on
the blurred backdrop and never on text. A broad diagonal light is added to it, so
a plain wallpaper shows a gradient instead of an even grid of dots. It is on by default; the first use
downloads Hyprland's own surface shader once, checks its hash and patches it, so
it works only on the upstream 0.56.2 build; any other build is refused and left
untouched. The choice is applied on every login and reload. An older
`exec = …/terminal-dither.sh apply` line in `local.conf` is no longer needed, and
follows the same choice.

`opacity` is 80 percent by default. The focused terminal is ten points more solid
than that, and falls back to the chosen value when another window takes the focus;
Hyprland does it through the window rule in `glass.conf`. Other apps go from 100 to
95 percent. Open terminals follow a new value at once.

The shader recognises the glass by its exact color and opacity, which
`tests/glass-smoke.sh` keeps equal in `neutrals.conf`, `tokens.conf`, Kitty and
the shell. If your own `kitty.conf` changes them, add `include dither-tonal.conf`.

### Quicker first launch

The first launch of an app reads it from the disk, on any system; later ones find it
in memory. `warm-apps.py` does that reading for the dock's apps a few seconds after
login, at idle priority. It opens nothing and uses only the file cache, which Linux
gives back on demand: at most a quarter of the free memory, and nothing below 1.5 GB
free. Turn it off in Settings > Barra e dock, or with
`settings-store.sh set '{"dock":{"preload":false}}'`.

### Connectivity and session experience

The shell targets the [Quickshell 0.3.2 Networking API](https://quickshell.org/docs/v0.3.2/types/Quickshell.Networking/)
and [Bluetooth API](https://quickshell.org/docs/v0.3.2/types/Quickshell.Bluetooth/).
Use a build providing both modules; package installation alone does not prove
module compatibility. `tests/qml-load-smoke.sh --require-runtime` checks loading
in a disposable Wayland test session and fails rather than skipping when its
runtime is absent.

Wi-Fi uses NetworkManager through Quickshell. The panel selects the adapter,
scans while visible, reconnects saved networks, and accepts WPA/WPA2/SAE personal
passwords directly through the native API. Secrets never travel in subprocess
arguments or Hyprveil settings. Hidden, enterprise and other advanced profiles
open `nm-connection-editor`. NetworkManager remains responsible for storing
connection credentials. Installing Hyprveil does not switch the system's network
manager or enable radios behind the user's back.

Bluetooth uses BlueZ for state, adapter selection, bounded discovery and
connecting/disconnecting paired devices. Forgetting asks for confirmation.
Authenticated pairing opens the current Blueman manager and its own PIN agent;
choose the adapter/device there. This external authentication window keeps
Blueman's native appearance. Closing Quick Settings stops only discovery started
by Hyprveil. Timers run during operations, with no periodic shell polling.

Stage 2 installs `NetworkManager`, `nm-connection-editor`, `bluez` and `blueman`.
Run `~/.config/hypr/scripts/doctor.sh` or refresh Integrações to distinguish
missing tools, stopped services and absent adapters. A hardware rfkill switch
still needs to be released physically.

Tap **Super** or press **Super+Space** to toggle the native search. If Quickshell
does not answer within two seconds, the helper opens Rofi. **Super+Shift+Space**
opens Rofi explicitly. Login to the Hyprland session shows one brief Hyprveil
signature; hot reloads do not repeat it and reduced motion suppresses it.
This signature is drawn after the compositor starts, rather than during firmware
or kernel boot. The separate optional [Plymouth boot theme](BOOT.md) covers the
initramfs stage before login.

### Living veils

The picker offers four veils (Terracota, Maré, Musgo, Orquídea): folds of light in
ordered dots that move slowly and follow the pointer. Each is also a still picture in
`~/.config/hypr/wallpapers`, which is what shows without a GPU, on the login screen and
with movement off. **Movimento** in the picker (`wallpaper.live`) keeps a veil still. It
also stops on battery, in calm mode, with reduced motion and under a fullscreen window.
The lock and the resting screen show the same veil, darkened.

In the wallpaper picker, choose Desktop or Lock screen before selecting an image.
The lock choice lives in `lock.wallpaperPath`; an empty string follows the desktop.
Images that disappear fall back to the desktop/bundled image. This controls the
session lock and the optional [Hyprveil login](LOGIN.md), not another greeter. PAM authentication remains
owned by the existing lock stack; IPC acknowledges a lock only after the
compositor reports the session secure.

A resting screen (clock over the blurred wallpaper) appears before the lock, after 5
minutes on desktops and 3 on battery. Change or disable it under Ajustes > Energia;
it is skipped when set later than the lock.

See [connectivity acceptance checks](CONNECTIVITY-TESTING.md) for the boundary
between mocked behavior tests and real hardware validation.

### Rendering sources

`config/hypr/tokens.conf` is the shared scale for radii, spacing, type, alpha,
shadow, and timing values. After changing tokens, render the generated files:

```bash
HYPRVEIL_CONFIG_HOME="$PWD/config" ./config/hypr/scripts/theme.sh render
```

`config/hypr/neutrals.conf` is the single source of truth for every non-accent
color; `colors.conf` sources it and adds the accent design defaults. Edit a
neutral there, not in the individual consumers. Wallpaper-derived accents are
managed by `config/hypr/scripts/accent.sh`, which renders both the accent family
and the neutral palette into every consumer that cannot read a Hyprland variable
— Quickshell, Kitty, Rofi, wlogout, GTK, Qt, SwayNC, Mako, **starship, and
hyprlock** — so a palette change is one edit plus one render:

```bash
HYPRVEIL_CONFIG_HOME="$PWD/config" ./config/hypr/scripts/accent.sh render
```

`accent.sh check` renders every consumer into a scratch copy and diffs it against
the committed output, so an edit without a following `render` fails locally
instead of shipping a stale file.

For a manual accent without a wallpaper to derive from, `accent.sh preset list`
prints the curated set (`config/hypr/scripts/data/accent-presets.json`) and
`accent.sh preset <name>` applies one — it renders through the same path as
`accent.sh set`. The neutral palette never moves for a preset, only the accent
family; see [CONTRIBUTING.md](../CONTRIBUTING.md) for how to add one.

## Per-app toolkit fixes

GTK and Qt styling should stay global by default. Add a per-app GTK, Qt, or
window-rule fix only when a confirmed visual defect is recorded with the
application name, toolkit/version where known, Fedora version, display scale, and
the before/after behavior. Keep those fixes narrowly scoped to the affected class,
title, or app stylesheet, and document the reason next to the rule.

## Text rendering

`~/.config/hypr/scripts/font-rendering.sh smooth|sharp` (Settings > Aparência >
Texto) is the one switch for how letters are drawn. The installer, `hyprveil
update` and every login apply the saved choice, so nothing has to be set by hand.

| Mode | Edges | Stems | Best for |
|---|---|---|---|
| `smooth` (default) | grayscale | reinforced by FreeType | any panel, scale or rotation |
| `sharp` | RGB subpixels | as drawn | a 1x LCD with RGB stripes |

It writes `fontconfig/rendering.conf`, the `gtk-xft-rgba` lines,
`hypr/font-rendering.conf`, `environment.d/60-hyprveil-fonts.conf` and, when
Flatpak is installed, a user override that lets sandboxed apps read
`~/.config/fontconfig` (read-only). In a session it also sets GNOME's
antialiasing key and the X resources, including the DPI X11 apps need on a scaled
monitor. Uninstalling removes the environment file and the Flatpak override.

Open apps keep the old rendering until they are restarted.

## State inventory

| State file | Owner | Recovery behavior |
|---|---|---|
| `hardware-profile.conf` | `scripts/06-select-profile.sh` | invalid file is preserved before reselection |
| `notification-backend` | `scripts/07-select-notification-backend.sh` | invalid file is preserved before reselection |
| `package-sources.tsv` | installer/dependency report | regenerated by repository probes |
| `dock-pins.json` | `dock-manager.sh` | invalid file is preserved; empty dock restored |
| `wallpapers.json` | `wallpaper.sh` | invalid file is preserved; bundled fallback restored |
| `motion-profile` | `motion-profile.sh` | invalid file is preserved; `standard` restored |
| `font-rendering` | `font-rendering.sh` | invalid value falls back to `smooth` |
| `glass` | `glass.sh` | invalid value falls back to medium blur |
| `settings.json` | `settings-store.sh` | additive defaults preserve saved choices; invalid JSON is backed up |
| `kitty-sessions/*.conf` | `kitty/hyprveil-session.sh` | explicit user snapshots; not read by the shell |
| `backups/` | installer and manual backup | retained until the user removes it |

All JSON state is schema-checked. Dock and wallpaper writes use a temporary file,
an atomic rename, and a lock where concurrent writers are possible. State files
containing user choices use private permissions.

## Optional dependencies

The template remains usable when optional commands are absent:

| Package/command | Feature disabled when absent |
|---|---|
| BlueZ / `bluetoothctl` | Bluetooth status is hidden |
| Blueman / `blueman-manager` | graphical Bluetooth manager |
| Playerctl / `playerctl` | media label, controls, and media keys |
| Brightnessctl | brightness keys on laptops |
| Rofimoji | emoji picker |
| Tesseract | region OCR |
| Btop | task-manager shortcut |
| Firefox, Code, Nautilus | corresponding application shortcut |

Run `./scripts/09-dependency-report.sh` for installed and repository availability.
The Quickshell/SwayNC/Mako choice is a backend selection, not an optional missing
daemon: exactly one selected backend is required, with Quickshell as the default.

## Keybindings

The complete source is `config/hypr/keybindings.conf`; the user-facing table is in
[docs/QUICK-SETTINGS.md](QUICK-SETTINGS.md#keybind-cheatsheet). Important management
bindings are:

- `SUPER+slash`: the on-screen cheatsheet, rendered from `keybindings.conf`
  itself — a bind you add shows up there without editing anything else
- `SUPER+N`: Quickshell or SwayNC notification center; Mako shows a fallback notice
- `SUPER+SHIFT+W`: wallpaper picker
- `SUPER+L`: lock; `SUPER+SHIFT+L`: suspend through the hardware wrapper
- `SUPER+Escape`: power menu
- `SUPER+SHIFT+Q`: exit Hyprland, including a nested validation session

After changing a binding, run `hyprctl reload` and inspect `hyprctl configerrors`.
See [HARDWARE.md](HARDWARE.md) for profile behavior and
[QUICK-SETTINGS.md](QUICK-SETTINGS.md) for shell panel interfaces.
