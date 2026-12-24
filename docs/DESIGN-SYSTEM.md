# Design system

The rules behind Hyprveil's look. Values live in `config/hypr/tokens.conf`
(sizes) and `config/hypr/neutrals.conf` (colors); every surface reads them from
there, so changing a token moves the whole desktop. `tests/design-system-smoke.py`
rejects a component that leaves the scale.

## Corners

A corner says what a thing is, not how friendly it should look.

| Token | Value | Used by |
|---|---|---|
| `radius-lg` | 14 | dialogs, side panels, dock, OSD |
| `radius-md` | 10 | cards, menus, notifications, the bar, app windows |
| `radius-sm` | 7 | buttons, fields, list and sidebar rows, icon tiles |
| `radius-xs` | 4 | keycaps and other details inside a control |
| `radius-pill` | round | switch, slider, badge, dot, close button |

**Nested corners share a centre.** When a shape hugs its parent (8px or less
between them), its radius is the parent's minus the gap: a segment 2px inside a
7px track has a 5px corner. Use `Tokens.inner(outer, gap)`, never a second
literal. With more room between them, each keeps the step for its role.

## Heights and spacing

- `control-height` (34): everything you click or type in, so a line of mixed
  controls aligns.
- `row-height` (44): list and sidebar rows.
- Spacing is a 4px grid. The half-steps 2, 6 and 10 are only for padding inside a
  control.

## Material and layers

1. Wallpaper and windows.
2. Glass: `bg-glass` at `glass-alpha` over live blur, for the terminal, the bar,
   the dock and anything that floats. Nothing is drawn beneath it, or the dither
   is lost.
3. Cards: `Tokens.card`, a faint white veil on the glass, grouping related rows.
4. Controls: `Tokens.control`, a second veil on the card.

Veils instead of grays: they lift the color the wallpaper already gives the
glass, so a card keeps its hue and its contrast stays the same over any image.
The solid `bg-surface` and `bg-elevated` are for what must hide the content
behind it, such as an open dropdown.

Full-screen moments (lock, login, resting screen) share `Backdrop`, `BigClock`,
`Avatar` and `PasswordField`, so moving between them changes as little as possible.
Rounded images use `Clip`, never `ClippingRectangle` directly: Qt's software
renderer leaves the latter undrawn.

Each layer is lighter than the one below. Shadows separate only what floats.

## Color

One accent, taken from the wallpaper, and it means "selected" or "the main
action". There is one filled accent button per dialog. Warnings and errors use
their own colors; body text never uses `text-dim`.

## Text

Funnel Display for titles and the big clock (`Tokens.fontTitle`), JetBrains Mono for
everything else (`Tokens.fontUi`). Web pages and documents keep Geist. Hierarchy comes from weight
and brightness before size: a title is semibold, its description is one step
smaller and muted.

Window titles are `text-2xl` at medium weight with tight letters, group titles `text-lg`.
The launcher sets its search field like a title: no box, one line under it.

## Motion

Menus, panels and settings pages form out of ordered dots (`Surface.arrival`, `Turn`),
starting at the corner they belong to, in `durArrive`; they go back into them in
`durLeave`. The keyboard works from the first frame. With the dither off the same edge
passes as a soft fade. Everything else enters in `dur-3`, leaves in less time, and
starts from where the thing already is. Selections glide instead of jumping. All
durations go through `Motion.duration()`, which reduced motion turns to zero.

The lock and the login follow the boot animation instead: nothing starts at full speed
or stops dead, words and icons cross over, and `Glide` keeps its speed when its target
changes. Their timings live in those files, with `easeSoft` for the curves.

- Content arrives in sequence: `Cascade` gives every item of a dialog, panel or list
  its place on one clock, a few hundredths of a second apart, moving 16 px or less.
- A press gives way at once and springs back a little on release.
- The password field answers every key. While it checks, light passes through the dots
  as it crosses the mark at boot; a wrong password shakes it, a right one gets a check.
- The lock starts from the sharp wallpaper and returns to it, so locking and
  unlocking read as the desktop going out of focus and back.
- Nothing waits for an animation to be correct: timers, not animations, unlock the
  session and start it.
