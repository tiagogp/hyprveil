#!/usr/bin/env python3
"""Validate generated Plymouth assets/config without booting or touching /boot."""
from pathlib import Path
import binascii
import configparser
import struct
import re
import subprocess
import sys
import zlib

repo = Path(__file__).resolve().parent.parent
folder = repo / 'assets/plymouth/hyprveil-atelie'
config = configparser.ConfigParser()
config.read(folder / 'hyprveil-atelie.plymouth')
place = '/usr/share/plymouth/themes/hyprveil-atelie'
assert config['Plymouth Theme']['ModuleName'] == 'script'
assert config['script']['ImageDir'] == place
assert config['script']['ScriptFile'] == place + '/hyprveil-atelie.script'
script = (folder / 'hyprveil-atelie.script').read_text(encoding='utf-8')
# Without these an encrypted disk could not be unlocked, or an update would look stuck.
for name in ['DisplayPassword', 'DisplayQuestion', 'DisplayNormal', 'DisplayMessage', 'HideMessage', 'SystemUpdate', 'Refresh']:
    assert f'Plymouth.Set{name}Function(' in script, name
code = re.sub(r'"[^"]*"|#.*', '', script)
assert all(code.count(a) == code.count(b) for a, b in ('()', '{}', '[]')), 'unbalanced script'
for name in re.findall(r'Image\("([a-z]+\.png)"\)', script):
    assert (folder / name).is_file(), name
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
            assert (depth, comp, filtering, interlace) == (8, 0, 0, 0) and color in (3, 6)
        if kind == b'IDAT':
            packed.extend(block)
        offset += length + 12
        if kind == b'IEND':
            ended = True
            break
    assert ended and offset == len(data), path
    raw = zlib.decompress(packed)
    size = 4 if color == 6 else 1
    assert len(raw) == (width * size + 1) * height
    return width, height, raw


def constant(name): return int(re.search(rf'^{name} = (\d+);', script, re.M).group(1))


# Only names are read here: every picture is decoded once, by read_png.
def sequence(where, prefix, numbers, size):
    paths = [where / f'{prefix}-{n}.png' for n in numbers]
    assert sorted(where.glob(prefix + '-*.png')) == sorted(paths), prefix
    contents = []
    for path in paths:
        width, height, data = read_png(path)
        assert (width, height) == size, path
        contents.append(data)
    assert len(set(contents)) == len(contents), f'{prefix}: a repeated picture is a pause'
    return sum(path.stat().st_size for path in paths)


boot = sequence(folder, 'enter', range(constant('ENTER_FRAMES')), (452, 440))
boot += sequence(folder, 'loop', range(constant('LOOP_FRAMES')), (452, 440))
# They ride in the initramfs, which lives in a /boot of often 1 GiB.
assert boot < 8 * 1024 * 1024
# The login screen ends the animation with its own pictures and the loop's last ones.
carried = (repo / 'config/quickshell/BootIntro.qml').read_text(encoding='utf-8')
def qml(name): return int(re.search(rf'int {name}: (\d+)', carried).group(1))
sequence(repo / 'assets/login/intro', 'leave', range(qml('leaveFrames')), (488, 480))
assert qml('loopFirst') + qml('loopFrames') == constant('LOOP_FRAMES')
assert 'loop-{%d..%d}.png' % (qml('loopFirst'), constant('LOOP_FRAMES') - 1) in (repo / 'scripts/12-login-theme.sh').read_text(encoding='utf-8')
assert 'color: "#151619"' in carried and 'Screen.devicePixelRatio / 2160' in carried and 'Window.GetHeight() / 2160' in script
print(f'PASS: script theme, prompts, {constant("LOOP_FRAMES")}-picture loop without repeats and matching login ending; {boot} bytes of animation')
