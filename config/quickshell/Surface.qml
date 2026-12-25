// The glass surface every panel, card, and pill is built from.
//
// Elevation is one property rather than three, because surface alpha, hairline
// opacity, and shadow have to move TOGETHER — tiering alpha alone is why nothing
// read as layered before. Setting `elevation: 2` picks all three from the token
// scale, so a card cannot end up with a tier-1 border and a tier-3 shadow.
//
// See docs/CONFIGURATION.md for the ramp and the contrast budget behind tier 0.
import QtQuick
import QtQuick.Effects
import "Services" as Services

Rectangle {
    id: root

    // 0 = flat panel fill, 1 = raised card, 2 = window/dialog, 3 = overlay.
    property int elevation: 0
    // The neutral the alpha is applied to. Panels sit on the base, cards on the
    // surface above it.
    property color tint: Tokens.surface

    // Escape hatch for surfaces whose legibility floor is not the tier's.
    // Deliberately alpha only: the border and shadow still come
    // from the tier, because the point of elevation is that a surface cannot
    // end up with a tier-1 border and a tier-3 shadow. Negative = use the tier.
    property real alphaOverride: -1

    // The terminal's material: Tokens.glass at exactly Glass.alpha over the
    // compositor's blur, dithered when terminal-dither.sh is loaded. That shader
    // finds the pixels by color and alpha, so nothing may be drawn beneath a
    // glass surface: no shadow here, and Reveal cuts its scrim around the card.
    property bool glass: false

    // 0 gone, 1 whole: a glass surface forms out of dots from `origin`. The layer
    // only exists on the way, so text at rest is drawn straight to the window.
    property real arrival: 1
    property point origin: Qt.point(0, 0)
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software
    opacity: gpu ? 1 : Math.min(1, arrival * 2)

    readonly property real _alpha: alphaOverride >= 0 ? alphaOverride : [
        Tokens.elev0Alpha, Tokens.elev1Alpha, Tokens.elev2Alpha, Tokens.elev3Alpha
    ][elevation]
    readonly property real _border: [
        Tokens.elev0Border, Tokens.elev1Border, Tokens.elev2Border, Tokens.elev3Border
    ][elevation]

    color: glass ? Qt.alpha(Tokens.glass, Services.Glass.alpha) : Qt.rgba(tint.r, tint.g, tint.b, _alpha)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, _border)
    radius: Tokens.radiusMd
    antialiasing: true

    // Inner cards (tiers 0/1) do not allocate an offscreen texture just for a
    // shadow. Keep one subtle shadow on floating windows/overlays, while the
    // compositor owns the background blur for the entire shell surface.
    // The Qt Quick software backend cannot draw MultiEffect. Keep the panel
    // visible there by drawing the rectangle and its contents directly.
    layer.enabled: root.gpu && (root.glass ? root.arrival < 1 : root.elevation >= 2)
    layer.effect: root.glass ? forming : lifted
    Component {
        id: forming
        Dissolve { reveal: root.arrival; from: root.origin }
    }
    Component {
        id: lifted
        MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, [
                0, Tokens.elev1ShadowAlpha, Tokens.elev2ShadowAlpha, Tokens.elev3ShadowAlpha
            ][root.elevation])
            shadowVerticalOffset: [
                0, Tokens.elev1ShadowY, Tokens.elev2ShadowY, Tokens.elev3ShadowY
            ][root.elevation]
            shadowBlur: [
                0, Tokens.elev1ShadowBlur, Tokens.elev2ShadowBlur, Tokens.elev3ShadowBlur
            ][root.elevation] / 32.0
        }
    }
}
