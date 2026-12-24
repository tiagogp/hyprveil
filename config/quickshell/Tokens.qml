// GENERATED from Tokens.qml.in by hypr/scripts/theme.sh — do not edit.
// Edit hypr/tokens.conf, then run `theme.sh render`. See docs/CONFIGURATION.md.
//
// This is the whole reason the shell is QML: every value below is a real
// property, so `radius: Tokens.radiusMd` is a live binding. There is no unit
// problem (tokens.conf stores 14, QML wants 14), and no stylesheet to discard
// when one declaration is wrong — the GTK failure modes the CSS consumers have
// to defend against simply do not exist here.
pragma Singleton

// QtQuick, not just Quickshell: the `color` properties in the neutrals block are
// a QtQuick type, and a Singleton without it fails to load.
import QtQuick
import Quickshell

Singleton {
    // ---------------------------------------------------------------------
    // Radius — one step per role: lg window, md card, sm control, xs detail.
    // Anything 8px or less from its parent's edge uses inner() instead.
    readonly property int radiusXs:   4
    readonly property int radiusSm:   7
    readonly property int radiusMd:   10
    readonly property int radiusLg:   14
    readonly property int radiusPill: 999
    function inner(outer: real, gap: real): real { return Math.max(2, outer - gap); }

    // ---------------------------------------------------------------------
    // Spacing — 4px grid with three half-steps. Half-steps are legal for
    // padding INSIDE a control; margins, gaps, and grid spacing use full steps.
    // ---------------------------------------------------------------------
    readonly property int spacingHair: 2
    readonly property int spacing1:    4
    readonly property int spacing1h:   6
    readonly property int spacing2:    8
    readonly property int spacing2h:   10
    readonly property int spacing3:    12
    readonly property int spacing4:    16
    readonly property int spacing5:    20
    readonly property int spacing6:    24
    readonly property int spacing8:    32
    readonly property int controlHeight: 34
    readonly property int rowHeight: 44

    // ---------------------------------------------------------------------
    // Type
    // ---------------------------------------------------------------------
    // Titles and the big clock.
    readonly property string fontTitle:   "Funnel Display"
    readonly property string fontUi:      "JetBrains Mono"
    readonly property string fontUiIcons: "Symbols Nerd Font"
    readonly property string fontMono:    "JetBrains Mono"

    readonly property int text2xs: 11
    readonly property int textXs:  12
    readonly property int textSm:  13
    readonly property int textMd:  14
    readonly property int textLg:  16
    readonly property int textXl:  20
    // Window titles. Funnel Display wants to sit tight at this size.
    readonly property int text2xl: 28

    // One-offs, named so they are not mistaken for scale steps.
    readonly property real textMono:   12.5
    readonly property int  textAvatar: 26
    readonly property int  textClock:  104

    readonly property int weightRegular:  400
    readonly property int weightMedium:   500
    readonly property int weightSemibold: 600
    readonly property int weightBold:     700

    // Icon glyph sizes are not type: a 16px icon and 16px text are different
    // optical systems, and coupling them means fixing one breaks the other.
    readonly property int iconSm:   15
    readonly property int iconMd:   18
    readonly property int iconLg:   24
    readonly property int iconXl:   32
    readonly property int iconHit:  40
    readonly property int iconRing: 56

    // ---------------------------------------------------------------------
    // Elevation — surface alpha, hairline opacity, and shadow move TOGETHER.
    // Tiering alpha alone is why nothing read as layered before.
    //
    // Body surfaces use graphite with brighter secondary text; see tokens.conf
    // for the worst-case alpha/contrast budget. Blur belongs to the compositor.
    readonly property real elev0Alpha:  0.78
    readonly property real elev0Border: 0.06

    readonly property real elev1Alpha:       0.84
    readonly property real elev1Border:      0.05
    readonly property int  elev1ShadowY:     4
    readonly property int  elev1ShadowBlur:  16
    readonly property real elev1ShadowAlpha: 0.18

    readonly property real elev2Alpha:       0.78
    readonly property real elev2Border:      0.08
    readonly property int  elev2ShadowY:     8
    readonly property int  elev2ShadowBlur:  28
    readonly property real elev2ShadowAlpha: 0.28

    readonly property real elev3Alpha:       0.82
    readonly property real elev3Border:      0.10
    readonly property int  elev3ShadowY:     10
    readonly property int  elev3ShadowBlur:  32
    readonly property real elev3ShadowAlpha: 0.32

    // Tokens.glass at this alpha is what the compositor dithers; see Surface.glass.
    readonly property real glassAlpha: 0.8

    readonly property int blurSize:   8
    readonly property int blurPasses: 2

    // The bar and dock only, and the WORST CASE for them: what a pure white
    // strip under the bar needs to hold muted text at 4.5:1. Accent.chromeAlpha
    // is the measured value for the current wallpaper and is usually glassier;
    // this is the fallback when nothing has been measured. See tokens.conf.
    readonly property real chromeAlpha: 0.80

    // ---------------------------------------------------------------------
    // Motion — milliseconds. Hyprland's deciseconds do not cross into QML.
    //
    // The easing curves are exposed as control-point lists because that is what
    // `easing.bezierCurve` takes; the CSS consumers get the same four numbers
    // wrapped in cubic-bezier() by the same renderer.
    // ---------------------------------------------------------------------
    // dur2h has no decisecond equivalent and so is QML/CSS only, like dur2. It
    // exists because the 150 -> 300 gap is exactly where panel and tile motion
    // wants to sit: 150 is too abrupt to read as travel, 300 too slow to repeat.
    readonly property int dur1:  100
    readonly property int dur2:  150
    readonly property int dur2h: 200
    readonly property int durModal: 220
    readonly property int dur3:  300
    readonly property int dur4:  400

    // Qt's easing.bezierCurve is not the four-number CSS/Hyprland cubic: it
    // wants control points in groups of six — two handles plus the segment's
    // endpoint — and the final point must be (1,1). tokens.conf stores the bare
    // four Hyprland's `bezier =` needs, so the closing `, 1, 1` is appended here
    // to make each a valid single-segment curve. Drop it and Qt rejects the
    // list silently and animates linearly instead — no warning, no easing.
    readonly property var easeOut:      [0.16, 1, 0.3, 1, 1, 1]
    readonly property var easeModal:    [0.28, 0.72, 0, 1, 1, 1]
    readonly property var easeStandard: [0.2, 0.8, 0.2, 1, 1, 1]
    readonly property var easeReduced:  [0.2, 0, 0, 1, 1, 1]
    // Material motion curves used by end4-pC's panel elements and effects.
    // https://github.com/pctrade/end4-pC/blob/main/modules/common/Appearance.qml
    readonly property var easePanelEnter: [0.05, 0.7, 0.1, 1, 1, 1]
    readonly property var easePanelExit: [0.3, 0, 0.8, 0.15, 1, 1]
    readonly property var easePanelResize: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
    readonly property var easeEffect: [0.34, 0.8, 0.34, 1, 1, 1]
    // The lock and the login: from rest, like the boot animation before them.
    readonly property var easeSoft: [0.25, 0.3, 0.1, 1, 1, 1]
    // Forming in dots, for menus and pages.
    readonly property int durArrive: 460
    readonly property int durLeave: 260
    // Kept for compatibility; the Ateliê value is a non-overshooting ease-out.
    readonly property var easeBloom:    [0.16, 1, 0.3, 1, 1, 1]

    // ---------------------------------------------------------------------
    // Neutrals — fixed by design; only the accent moves. Mirrors
    // hypr/colors.conf, which QML cannot read.
    // ---------------------------------------------------------------------
    readonly property color base:     "#1d1e21"
    readonly property color glass:    "#151619"
    readonly property color surface:  "#27282b"
    readonly property color elevated: "#303134"
    // What sits ON the glass is a veil, not a paint: it lifts whatever color the
    // wallpaper gives the glass, so a card never turns into a foreign gray.
    // base, surface and elevated stay for things that must hide what is behind.
    readonly property color card:         Qt.rgba(1, 1, 1, 0.045)
    readonly property color control:      Qt.rgba(1, 1, 1, 0.075)
    readonly property color controlHover: Qt.rgba(1, 1, 1, 0.125)
    readonly property color text:     "#f0efec"
    readonly property color muted:    "#d2cec8"
    // Decorative/lower-emphasis tier, never a substitute for body text.
    readonly property color dim:      "#a9a6a1"
    readonly property color hairline: "#49494d"
    readonly property color warning:  "#c29a5e"
    readonly property color error:    "#c4574a"
    readonly property color success:  "#7fb89f"

    // Chrome-specific tints/states, mirroring neutrals.conf's $chrome-tint /
    // $chrome-tint-media / $state-hover-surface. Previously hardcoded per
    // literal in Bar.qml/Dock.qml/Media.qml/DockTile.qml.
    readonly property color chromeTint:       "#242528"
    readonly property color chromeTintMedia:  "#292a2d"
    readonly property color stateHoverSurface: "#393a3d"
}
