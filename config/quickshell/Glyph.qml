// A Nerd Font glyph.
//
// Icon sizes come from $icon-*, never from $text-*: a 16px icon and 16px text
// are different optical systems, and coupling them means fixing one breaks the
// other. That separation is the whole reason the two ramps exist.
//
// Every text in the shell uses CurveRendering: outlines are antialiased in
// grayscale by the GPU at whatever scale and sub-pixel position they land on.
// NativeRendering blits subpixel (RGB) glyphs, which showed as coloured, jagged
// edges on small numbers over translucent and animated surfaces.
import QtQuick

Text {
    property int size: Tokens.iconSm

    font.family: Tokens.fontUiIcons
    font.pixelSize: size
    color: Tokens.muted
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.CurveRendering
}
