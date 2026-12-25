#!/usr/bin/env python3
"""Draw the still veils in config/hypr/wallpapers from the shell's own shader.

Needs PySide6 and a GPU. Run it again after changing veil.frag or the colors in
Services/Veils.qml.
"""
import re
import sys
from pathlib import Path

from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlComponent
from PySide6.QtQuick import QQuickView

ROOT = Path(__file__).resolve().parents[2]
SHADER = (ROOT / "config/quickshell/shaders/veil.frag.qsb").resolve(strict=True).as_uri()
COLORS = re.findall(r'(\w+): \{ name: "[^"]+", accent: "(#\w+)", deep: "(#\w+)"',
                    (ROOT / "config/quickshell/Services/Veils.qml").read_text(encoding="utf-8"))
QML = """import QtQuick
ShaderEffect {
    width: 2560; height: 1440
    property real time: 21
    property real glow: 0
    property real reveal: 1
    property real shine: 1
    property real dotted: 0
    property size grid: Qt.size(2560, 1440)
    property point pointer: Qt.point(0, 0)
    property color accent: "%s"
    property color deep: "%s"
    fragmentShader: "%s"
}"""

app = QGuiApplication(sys.argv)
for name, accent, deep in COLORS:
    view = QQuickView()
    part = QQmlComponent(view.engine())
    part.setData((QML % (accent, deep, SHADER)).encode(), QUrl())
    item = part.create()
    if item is None:
        sys.exit(part.errorString())
    item.setParentItem(view.contentItem())
    view.resize(2560, 1440)
    view.show()
    grabbed = item.grabToImage()
    done = []
    grabbed.ready.connect(lambda: done.append(1))
    QTimer.singleShot(8000, lambda: done.append(0))
    while not done:
        app.processEvents()
    target = ROOT / f"config/hypr/wallpapers/veu-{name}.jpg"
    if not done[0] or not grabbed.image().save(str(target), "JPG", 93):
        sys.exit(f"could not draw {name}")
    print(target.name, grabbed.image().size().toTuple())
    view.close()
