#!/usr/bin/env python3
"""Render original Hyprveil vectors to small RGBA PNGs using only the stdlib.

No runtime font, SVG engine, shader or Python is needed in the initramfs.
The generated SVGs are editable design sources; --check detects stale outputs.
"""
import argparse
import binascii
import math
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parent
SCALE = 4
TEXT = (240, 239, 236, 255)
DIM = (169, 166, 161, 255)
FIELD = (224, 221, 215, 255)
INK = (21, 22, 25, 255)
# Plymouth always spends two seconds on the throbber: 60 frames are 30 per second.
FRAMES = 60
CELL = 8
DOT_ROWS = 17
FRAME_WIDTH, FRAME_HEIGHT = 288, 192


def chunk(kind, data):
    return struct.pack('!I', len(data)) + kind + data + struct.pack('!I', binascii.crc32(kind + data) & 0xffffffff)


def encode(width, height, raw):
    ihdr = struct.pack('!2I5B', width, height, 8, 6, 0, 0, 0)
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')


def pixels(data):
    """Image content without the compression, which differs between zlib builds."""
    if not data.startswith(b'\x89PNG'): return data.replace(b'\r\n', b'\n')
    size = struct.unpack('!I', data[33:37])[0]
    return data[:33] + zlib.decompress(data[41:41 + size])


class Canvas:
    def __init__(self, width, height):
        self.width, self.height = width, height
        self.w, self.h = width * SCALE, height * SCALE
        self.data = bytearray(self.w * self.h * 4)
        self.svg = []

    def paint(self, bounds, predicate, color):
        x0, y0, x1, y1 = bounds
        for y in range(max(0, math.floor(y0 * SCALE)), min(self.h, math.ceil(y1 * SCALE))):
            for x in range(max(0, math.floor(x0 * SCALE)), min(self.w, math.ceil(x1 * SCALE))):
                if predicate((x + .5) / SCALE, (y + .5) / SCALE):
                    i = (y * self.w + x) * 4
                    self.data[i:i + 4] = bytes(color)

    def rect(self, x, y, width, height, radius, color, rotation=0):
        cx, cy = x + width / 2, y + height / 2
        angle = math.radians(rotation)
        ca, sa = math.cos(angle), math.sin(angle)
        def inside(px, py):
            px, py = px - cx, py - cy
            px, py = ca * px + sa * py, -sa * px + ca * py
            dx = max(abs(px) - width / 2 + radius, 0)
            dy = max(abs(py) - height / 2 + radius, 0)
            return dx * dx + dy * dy <= radius * radius
        reach = math.hypot(width, height) / 2
        self.paint((cx - reach, cy - reach, cx + reach, cy + reach), inside, color)
        rgb = '#%02x%02x%02x' % color[:3]
        self.svg.append(f'<rect x="{x}" y="{y}" width="{width}" height="{height}" rx="{radius}" fill="{rgb}" opacity="{color[3]/255:.6f}" transform="rotate({rotation} {cx} {cy})"/>')

    def path(self, commands, color=TEXT, width=2.6, offset=(0, 0)):
        ox, oy = offset
        current = (ox, oy)
        points = []
        for command in commands:
            op, *v = command
            if op == 'M':
                current = (v[0] + ox, v[1] + oy)
                points.append(None)
                points.append(current)
            elif op == 'L':
                current = (v[0] + ox, v[1] + oy)
                points.append(current)
            elif op in ('Q', 'C'):
                start = current
                coords = [(v[i] + ox, v[i + 1] + oy) for i in range(0, len(v), 2)]
                for step in range(1, 17):
                    t = step / 16
                    if op == 'Q':
                        p = tuple((1-t)**2 * start[i] + 2*(1-t)*t*coords[0][i] + t*t*coords[1][i] for i in (0, 1))
                    else:
                        p = tuple((1-t)**3 * start[i] + 3*(1-t)**2*t*coords[0][i] + 3*(1-t)*t*t*coords[1][i] + t**3*coords[2][i] for i in (0, 1))
                    points.append(p)
                current = coords[-1]
        previous = None
        for p in points:
            if p is None:
                previous = None
                continue
            if previous is not None:
                ax, ay = previous
                bx, by = p
                dx, dy = bx - ax, by - ay
                length = dx*dx + dy*dy
                def inside(px, py):
                    t = max(0, min(1, ((px-ax)*dx + (py-ay)*dy) / length)) if length else 0
                    return (px-ax-t*dx)**2 + (py-ay-t*dy)**2 <= (width/2)**2
                self.paint((min(ax,bx)-width, min(ay,by)-width, max(ax,bx)+width, max(ay,by)+width), inside, color)
            previous = p
        d = ' '.join(c[0] + ' ' + ' '.join(str(n) for n in c[1:]) for c in commands)
        rgb = '#%02x%02x%02x' % color[:3]
        self.svg.append(f'<path d="{d}" transform="translate({ox} {oy})" fill="none" stroke="{rgb}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>')

    def png(self):
        # Average premultiplied color at transparent edges, then store straight RGBA.
        raw = bytearray()
        for y in range(self.height):
            raw.append(0)
            for x in range(self.width):
                rgba = [0,0,0,0]
                for sy in range(SCALE):
                    for sx in range(SCALE):
                        i = (((y*SCALE+sy)*self.w) + x*SCALE+sx)*4
                        a = self.data[i+3]
                        for c in range(3): rgba[c] += self.data[i+c]*a
                        rgba[3] += a
                alpha = rgba[3]
                raw.extend([round(rgba[c]/alpha) if alpha else 0 for c in range(3)] + [round(alpha/(SCALE*SCALE))])
        return encode(self.width, self.height, bytes(raw))

    def vector(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.width} {self.height}" width="{self.width}" height="{self.height}">\n' + '\n'.join(self.svg) + '\n</svg>\n').encode()


def mark_coverage(x, y):
    """How much of a dot at this point lies inside the enlarged two-bar mark."""
    total = 0
    for cx, cy, width, height in ((114, 68, 40, 108), (174, 85, 40, 74)):
        angle = math.radians(-10)
        px, py = x - cx, y - cy
        px, py = (math.cos(angle) * px + math.sin(angle) * py,
                  -math.sin(angle) * px + math.cos(angle) * py)
        dx = max(abs(px) - width / 2 + 13, 0)
        dy = max(abs(py) - height / 2 + 13, 0)
        total = max(total, min(1, max(0, (13 - math.hypot(dx, dy)) / CELL + .5)))
    return total


def veil(phase):
    """Dots as (x, y, radius, alpha): the mark on a cloth that moves in the wind.

    Everything is periodic in `phase`, so the loop has no seam however long the
    boot takes.
    """
    turn = 2 * math.pi
    dots = []
    for row in range(DOT_ROWS):
        for column in range(FRAME_WIDTH // CELL):
            x, y = (column + .5) * CELL, (row + .5) * CELL
            # The cloth hangs from the top: the lower the row, the wider the sway.
            sway = (3 + 11 * y / (DOT_ROWS * CELL)) * math.sin(turn * (phase - y / 190))
            mark = mark_coverage(x - sway, y)
            fold = .5 + .5 * math.sin(turn * (phase - x / 150 - y / 260))
            edge = math.hypot((x - FRAME_WIDTH / 2) / (FRAME_WIDTH / 2), (y - 68) / 74)
            cloth = max(0, 1 - edge ** 2) * (.06 + .30 * fold ** 3)
            alpha = max(cloth, mark * (.62 + .38 * fold))
            if alpha > .02:
                dots.append((x, y, 1.3 + 1.6 * mark * (.8 + .2 * fold), alpha))
    return dots


def dots_png(dots):
    rows = [bytearray(FRAME_WIDTH * 4 + 1) for _ in range(FRAME_HEIGHT)]
    for x, y, radius, alpha in dots:
        for py in range(int(y - radius - 1), int(y + radius + 2)):
            for px in range(int(x - radius - 1), int(x + radius + 2)):
                cover = min(1, max(0, radius + .5 - math.hypot(px + .5 - x, py + .5 - y)))
                if cover:
                    rows[py][px * 4 + 1:px * 4 + 5] = bytes(TEXT[:3] + (round(255 * alpha * cover),))
    return encode(FRAME_WIDTH, FRAME_HEIGHT, b''.join(rows))


def dots_vector(dots):
    circles = '\n'.join(f'<circle cx="{x}" cy="{y}" r="{r:.2f}" opacity="{a:.2f}"/>' for x, y, r, a in dots)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {FRAME_WIDTH} {FRAME_HEIGHT}" fill="#f0efec">\n'
            f'{circles}\n</svg>\n').encode()


def assets():
    generated = {}
    logo = Canvas(240, 80)
    # Same two -10 degree marks as config/quickshell/BrandMark.qml.
    logo.rect(27, 23, 12, 32, 4, TEXT, -10)
    logo.rect(45, 33, 12, 22, 4, TEXT, -10)
    glyphs = {
        'h': [('M',0,0),('L',0,30),('M',0,17),('C',0,8,14,8,14,18),('L',14,30)],
        'y': [('M',0,10),('L',7,30),('M',15,10),('L',6,37),('Q',4,42,0,39)],
        'p': [('M',0,10),('L',0,40),('M',0,17),('C',0,7,15,7,15,20),('C',15,33,0,33,0,23)],
        'r': [('M',0,10),('L',0,30),('M',0,17),('Q',3,7,12,11)],
        'v': [('M',0,10),('L',7.5,30),('L',15,10)],
        'e': [('M',15,26),('C',10,34,0,30,0,20),('C',0,7,16,7,15,20),('L',0,20)],
        'i': [('M',0,12),('L',0,30),('M',0,3),('L',0,3.2)],
        'l': [('M',0,0),('L',0,26),('Q',0,30,4,30)],
    }
    widths = {'h':14,'y':15,'p':15,'r':12,'v':15,'e':15,'i':0,'l':4}
    x = 79
    for letter in 'hyprveil':
        logo.path(glyphs[letter], offset=(x,21))
        x += widths[letter] + 5
    generated['logo.svg'] = logo.vector()
    # The dots draw the mark, so the still image holds only the word. Plymouth
    # places the animation by its center and this image by its own fraction;
    # the empty space above the word keeps both together on every screen size.
    word = Canvas(160, 172)
    x = 17
    for letter in 'hyprveil':
        word.path(glyphs[letter], offset=(x, 122))
        x += widths[letter] + 5
    generated['watermark.png'] = word.png()
    for frame in range(FRAMES):
        dots = veil(frame / FRAMES)
        generated[f'throbber-{frame:04d}.png'] = dots_png(dots)
        if frame == 0: generated['indicator.svg'] = dots_vector(dots)
    entry = Canvas(288, 40)
    entry.rect(0, 0, 288, 40, 7, FIELD)
    generated['entry.png'] = entry.png()
    generated['entry.svg'] = entry.vector()
    bullet = Canvas(14, 14)
    bullet.rect(4, 4, 6, 6, 3, INK)
    generated['bullet.png'] = bullet.png()
    lock = Canvas(32, 40)
    lock.path([('M',9,19),('L',9,13),('C',9,4,23,4,23,13),('L',23,19)], DIM, 2)
    lock.rect(5, 17, 22, 18, 3, DIM)
    lock.rect(14.5, 23, 3, 7, 1.5, INK)
    generated['lock.png'] = lock.png()
    generated['lock.svg'] = lock.vector()
    # Native keyboard/capslock hints remain available during encrypted prompts.
    keyboard = Canvas(24, 16)
    keyboard.rect(0, 0, 24, 16, 2, DIM)
    for row in range(2):
        for col in range(5): keyboard.rect(3+col*4, 3+row*4, 2, 2, .25, INK)
    keyboard.rect(6, 11, 12, 2, .5, INK)
    generated['keyboard.png'] = keyboard.png()
    caps = Canvas(16, 16)
    caps.path([('M',3,8),('L',8,3),('L',13,8),('M',8,3),('L',8,11),('M',4,14),('L',12,14)], DIM, 1.5)
    generated['capslock.png'] = caps.png()
    return generated


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--output', type=Path, default=ROOT)
    args = parser.parse_args()
    output = assets()
    if args.check:
        stale = [name for name, data in output.items() if not (args.output/name).is_file() or pixels((args.output/name).read_bytes()) != pixels(data)]
        if stale: parser.exit(1, 'Stale Plymouth assets: ' + ', '.join(stale) + '\n')
        print(f'OK: {len(output)} deterministic Plymouth assets match vector source')
    else:
        args.output.mkdir(parents=True, exist_ok=True)
        for name, data in output.items(): (args.output/name).write_bytes(data)
        print(f'Generated {len(output)} original Plymouth assets ({sum(map(len, output.values()))} bytes)')


if __name__ == '__main__':
    main()
