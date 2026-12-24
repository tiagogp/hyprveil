#!/usr/bin/env python3
"""Validate generated Plymouth assets/config without booting or touching /boot."""
from pathlib import Path
import binascii
import configparser
import struct
import subprocess
import sys
import zlib

repo = Path(__file__).resolve().parent.parent
folder = repo / 'assets/plymouth/hyprveil-atelie'
config = configparser.ConfigParser()
config.read(folder / 'hyprveil-atelie.plymouth')
assert config['Plymouth Theme']['ModuleName'] == 'two-step'
assert config['two-step']['ImageDir'] == '/usr/share/plymouth/themes/hyprveil-atelie'
assert config['two-step']['BackgroundStartColor'] == config['two-step']['BackgroundEndColor'] == '0x151619'
assert float(config['two-step']['WatermarkHorizontalAlignment']) == .5
assert float(config['two-step']['DialogHorizontalAlignment']) == .5
for mode in ['boot-up', 'shutdown', 'reboot', 'updates', 'system-upgrade', 'firmware-upgrade', 'system-reset']:
    assert not config.getboolean(mode, 'UseEndAnimation')
    assert not config.getboolean(mode, 'SuppressMessages')
assert config.getboolean('boot-up', 'UseAnimation')
for mode in ['updates', 'system-upgrade', 'firmware-upgrade', 'system-reset']:
    assert config.getboolean(mode, 'UseProgressBar')
subprocess.run([sys.executable, str(folder / 'generate-assets.py'), '--check'], check=True)


def read_png(path):
    data = path.read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', path
    offset = 8
    packed = bytearray()
    width = height = 0
    ended = False
    while offset < len(data):
        length, = struct.unpack('!I', data[offset:offset+4])
        kind = data[offset+4:offset+8]
        block = data[offset+8:offset+8+length]
        crc, = struct.unpack('!I', data[offset+8+length:offset+12+length])
        assert crc == (binascii.crc32(kind + block) & 0xffffffff), path
        if kind == b'IHDR':
            width, height, depth, color, comp, filtering, interlace = struct.unpack('!IIBBBBB', block)
            assert (depth, color, comp, filtering, interlace) == (8, 6, 0, 0, 0)
        if kind == b'IDAT':
            packed.extend(block)
        offset += length + 12
        if kind == b'IEND':
            ended = True
            break
    assert ended and offset == len(data), path
    raw = zlib.decompress(packed)
    assert len(raw) == (width * 4 + 1) * height
    assert all(raw[y*(width*4+1)] == 0 for y in range(height))
    return width, height, raw

frames = sorted(folder.glob('throbber-*.png'))
assert [p.name for p in frames] == [f'throbber-{n:04d}.png' for n in range(60)]
contents = []
compressed = decoded = 0
# Directory enumeration order differs across filesystems. Compare animation
# frames in filename/timeline order, as Plymouth does, rather than disk order.
for path in sorted(folder.glob('*.png')):
    w, h, data = read_png(path)
    compressed += path.stat().st_size
    decoded += w * h * 4
    if path in frames:
        assert (w, h) == (288, 192)
        contents.append(data)
assert len(set(contents)) > 20, 'animation frames must differ'
assert contents[0] != contents[1], 'no duplicate pause at loop start'
def change(a, b): return sum(abs(x - y) for x, y in zip(a, b))
steps = [change(contents[n], contents[(n + 1) % 60]) for n in range(60)]
assert steps[-1] < 1.5 * max(steps[:-1]), 'the loop jumps when it starts over'
# The frames ride in the initramfs and are decoded into memory during boot.
assert compressed < 512 * 1024 and decoded < 16 * 1024 * 1024
for name in ['watermark', 'entry', 'bullet', 'lock', 'capslock', 'keyboard']:
    assert (folder / (name + '.png')).is_file()
# Stock two-step positions watermark within (screen-size minus asset-size).
# Keep logo and native prompt clear of each other even at 640x480.
logo_w, logo_h, word = read_png(folder / 'watermark.png')
inked = [y for y in range(logo_h) if any(word[y*(logo_w*4+1)+1+x*4+3] for x in range(logo_w))]
two_step = config['two-step']
place, dialog = float(two_step['VerticalAlignment']), float(two_step['DialogVerticalAlignment'])
assert place == float(two_step['WatermarkVerticalAlignment'])
for w, h in [(640,480),(800,600),(1280,720),(1920,1080),(3840,2160)]:
    x = (w - logo_w) * .5
    assert abs((x + logo_w/2) - w/2) < .01
    word_top = (h - logo_h)*place + inked[0]
    word_bottom = (h - logo_h)*place + inked[-1]
    frame_top = h*place - 192/2
    assert frame_top >= 0
    assert frame_top + 17*8 < word_top < word_bottom < frame_top + 192, 'the word left the animation'
    assert word_bottom < (h - 40)*dialog, 'the password field covers the word'
print(f'PASS: native theme configuration, 60-frame loop, PNG CRC/RGBA, deterministic assets and centered geometry; {compressed} bytes PNG, {decoded} bytes decoded')
