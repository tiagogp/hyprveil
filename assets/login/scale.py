#!/usr/bin/env python3
"""Pick the login screen's scale from each monitor's real pixel density.

Hyprland's own "auto" trusts the size a panel reports and doubles small virtual
screens. This only enlarges a dense panel, only by a factor that divides it
evenly, and never leaves less room than the layout needs. Any doubt keeps 1.
"""
import json
import subprocess


def pick(width, height, millimetres):
    if millimetres < 100 or width / (millimetres / 25.4) < 130:
        return 1
    for scale in (2, 1.6, 1.5, 1.25):
        if min(width, height) / scale >= 900 and all(abs(v / scale - round(v / scale)) < 1e-6 for v in (width, height)):
            return scale
    return 1


def main():
    monitors = json.loads(subprocess.check_output(["hyprctl", "monitors", "-j"], timeout=5))
    for m in monitors:
        scale = pick(m["width"], m["height"], m.get("physicalWidth") or 0)
        if scale != 1:
            subprocess.run(["hyprctl", "keyword", "monitor", f"{m['name']},preferred,auto,{scale}"], timeout=5, check=False)


if __name__ == "__main__":
    main()
