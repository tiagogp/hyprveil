.pragma library

// Resolve by connector name, never array position or physical pixel geometry.
// A disconnected preferred display falls back to focus, then the first output.
function resolve(screens, preferred, focused) {
    var fallback = null;
    var focusedScreen = null;
    for (var i = 0; i < screens.length; i++) {
        var screen = screens[i];
        if (!screen) continue;
        if (!fallback) fallback = screen;
        if (preferred && preferred !== "focused" && screen.name === preferred)
            return screen;
        if (screen.name === focused) focusedScreen = screen;
    }
    return focusedScreen || fallback;
}
