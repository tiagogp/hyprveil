#!/usr/bin/env python3
"""Shell components stay on the shared radius scale, and nested corners fit."""
import re
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
shell = repo / "config/quickshell"
tokens = dict(re.findall(r"^\$([\w-]+)\s*= ([\d.]+)$", (repo / "config/hypr/tokens.conf").read_text(encoding="utf-8"), re.M))
steps = [int(tokens[f"radius-{name}"]) for name in ("xs", "sm", "md", "lg")]
assert steps == sorted(set(steps)), f"radius steps must grow: {steps}"

qml = (shell / "Tokens.qml").read_text(encoding="utf-8")
for name, token in {"radiusXs": "radius-xs", "radiusSm": "radius-sm", "radiusMd": "radius-md",
                    "radiusLg": "radius-lg", "controlHeight": "control-height", "rowHeight": "row-height"}.items():
    value = re.search(rf"int {name}:\s+(\d+)", qml).group(1)
    assert value == tokens[token], f"Tokens.qml is stale: {name} is {value}, tokens.conf says {tokens[token]}"

problems = []
for path in sorted(shell.rglob("*.qml")):
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        match = re.match(r"\s*(?:.*[{;]\s*)?radius:\s*([^;}]+)", line)
        if not match or line.lstrip().startswith("//"):
            continue
        value = match.group(1).strip()
        # Hairlines may round by a pixel or two; anything else names its role.
        if re.search(r"\b(?:[3-9]|\d{2,})\b", value) or "Tokens.spacing" in re.sub(r"Tokens\.inner\(.*\)", "", value):
            problems.append(f"{path.relative_to(repo).as_posix()}:{number}: radius: {value}")
assert not problems, "radius outside the scale:\n" + "\n".join(problems)

segmented = (shell / "Panel/Segmented.qml").read_text(encoding="utf-8")
assert segmented.count("Tokens.inner(root.radius, Tokens.spacingHair)") == 2, "segments no longer follow their track"
print("OK: corners follow the design system")
