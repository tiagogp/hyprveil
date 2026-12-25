#!/usr/bin/env python3
"""Glide arrives, starts from rest, and keeps its speed when the target moves."""
import os
import shutil
import tempfile
import time
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
from PySide6.QtCore import QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent, QQmlEngine

shell = Path(__file__).resolve().parents[1] / "config/quickshell"
app = QGuiApplication([])
with tempfile.TemporaryDirectory(prefix="hyprveil-glide-") as folder:
    root = Path(folder)
    (root / "Services").mkdir()
    shutil.copy(shell / "Glide.qml", root / "Glide.qml")
    # The real one needs Quickshell; only the default duration matters here.
    (root / "Tokens.qml").write_text("pragma Singleton\nimport QtQml\nQtObject { readonly property int dur4: 500 }")
    (root / "qmldir").write_text("singleton Tokens 1.0 Tokens.qml\nGlide 1.0 Glide.qml\n")
    (root / "Services/qmldir").write_text("singleton Motion 1.0 Motion.qml\n")
    (root / "Services/Motion.qml").write_text(
        "pragma Singleton\nimport QtQml\nQtObject { property bool still: false; function duration(ms) { return still ? 0 : ms; } }")
    (root / "Main.qml").write_text("""import QtQuick
import "."
import "Services"
Item {
    property alias to: one.to
    property alias value: one.value
    property alias velocity: one.velocity
    property alias moving: one.running
    property alias bounce: one.bounce
    property bool still: false
    onStillChanged: Motion.still = still
    Glide { id: one; to: 10; response: 300 }
}""")
    engine = QQmlEngine()
    component = QQmlComponent(engine, QUrl.fromLocalFile(str(root / "Main.qml")))
    item = component.create()
    assert item, "\n".join(error.toString() for error in component.errors())
    get = item.property

    def run(until, limit=4):
        seen, end = [], time.monotonic() + limit
        while time.monotonic() < end and not until():
            app.processEvents()
            seen.append(get("value"))
            time.sleep(.002)
        assert until(), "still moving after %s s" % limit
        return seen

    assert get("value") == 10 and not get("moving"), "the first value must not be animated"
    item.setProperty("to", 110)
    seen = run(lambda: not get("moving"))
    assert get("value") == 110 and max(seen) <= 110.001, "it must arrive without passing the target"
    assert all(b >= a - 1e-6 for a, b in zip(seen, seen[1:])), "it must not go backwards"

    item.setProperty("to", 10)
    run(lambda: get("value") < 70)
    speed = get("velocity")
    item.setProperty("to", 110)
    assert speed < -50 and get("velocity") == speed, "a new target must not reset the speed"
    turned = min(run(lambda: not get("moving")))
    assert turned < 70 and get("value") == 110, "it must slow down before turning around"

    item.setProperty("bounce", .3)
    item.setProperty("to", 10)
    assert min(run(lambda: not get("moving"))) < 10, "bounce must pass the target a little"
    item.setProperty("still", True)
    item.setProperty("to", 50)
    assert get("value") == 50 and not get("moving"), "reduced motion must not move"
    item.deleteLater()
print("PASS: spring arrives, keeps its speed when retargeted, bounces on request and honours reduced motion")
