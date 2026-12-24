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

Geist for the interface, JetBrains Mono for the terminal. Hierarchy comes from weight
and brightness before size: a title is semibold, its description is one step
smaller and muted.

## Motion

Enter in `dur-3` with a fast start, leave in less time than it took to enter, and
start from where the thing already is. Selections glide instead of jumping. All
durations go through `Motion.duration()`, which reduced motion turns to zero.
