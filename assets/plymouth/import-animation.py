#!/usr/bin/env python3
"""Turn the three videos of the boot animation into the pictures Linux can show.

    import-animation.py ENTER.mp4 LOOP.mp4 LEAVE.mp4

Needs ffmpeg and Pillow, and only when the animation changes: the results are in
the repository. The videos are 1920x1080 at 60 frames per second. The boot shows
every other frame of the first two; the login screen shows the end of the loop and
every frame of the third.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
BOOT, LOGIN = HERE / 'hyprveil-atelie', HERE.parent / 'login/intro'
BACKGROUND = (21, 22, 25)
GREY = 110  # the darkest tone the mark itself has; anything darker is see-through
FRAME, LEAVE = (734, 320, 1186, 760), (716, 300, 1204, 780)  # both centred on 960, 540


def frames(video, folder):
    folder.mkdir()
    subprocess.run(['ffmpeg', '-v', 'error', '-i', str(video), str(folder / '%04d.png')], check=True)
    return sorted(folder.glob('*.png'))


def ramp(paths):
    """The whole animation is one ramp of warm greys: a single palette fits it."""
    total = [[0, 0, 0, 0] for _ in range(256)]
    for path in paths:
        image = Image.open(path).convert('RGB').crop(FRAME)
        for count, color in image.getcolors(1 << 20):
            slot = total[round(sum(color) / 3)]
            slot[3] += count
            for c in range(3): slot[c] += color[c] * count
    known = {i: [round(v / t[3]) for v in t[:3]] for i, t in enumerate(total) if t[3]}
    return [v for i in range(256) for v in known[min(known, key=lambda k: abs(k - i))]]


def opaque(path, palette):
    index = Image.open(path).convert('RGB').crop(FRAME).convert('L', (1 / 3, 1 / 3, 1 / 3, .5))
    out = Image.frombytes('P', index.size, index.tobytes())
    out.putpalette(palette)
    return out


def clear(path):
    """The same picture without its background, to dissolve over a wallpaper."""
    image = Image.open(path).convert('RGB').crop(LEAVE)
    out = []
    for color in image.get_flattened_data():
        alpha = min(1, max(0, (sum(color) / 3 - sum(BACKGROUND) / 3) / (GREY - sum(BACKGROUND) / 3)))
        if alpha < .012:
            out.append((0, 0, 0, 0))
        else:
            out.append(tuple(min(255, max(0, round(b + (c - b) / alpha))) for c, b in zip(color, BACKGROUND)) + (round(255 * alpha),))
    result = Image.new('RGBA', image.size)
    result.putdata(out)
    return result


def main():
    if len(sys.argv) != 4: sys.exit(__doc__)
    with tempfile.TemporaryDirectory() as work:
        enter, loop, leave = (frames(v, Path(work) / n) for v, n in zip(sys.argv[1:], ('enter', 'loop', 'leave')))
        # Nothing is visible at first; the boot has been dark long enough already.
        while Image.open(enter[2]).convert('L').getextrema()[1] < 30: enter = enter[2:]
        palette = ramp(loop[::20])
        LOGIN.mkdir(parents=True, exist_ok=True)
        for old in [*BOOT.glob('enter-*.png'), *BOOT.glob('loop-*.png'), *LOGIN.glob('*.png')]: old.unlink()
        for n, path in enumerate(enter[::2]): opaque(path, palette).save(BOOT / f'enter-{n}.png', optimize=True)
        for n, path in enumerate(loop[::2]): opaque(path, palette).save(BOOT / f'loop-{n}.png', optimize=True)
        for n, path in enumerate(leave): clear(path).save(LOGIN / f'leave-{n}.png', optimize=True)


if __name__ == '__main__':
    main()
