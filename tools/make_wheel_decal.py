#!/usr/bin/env python3
"""Redraws the amounts on the Lucky Wheel decal sheet of GTA V (prop_luckywheel_decal_d in vw_prop_vw_luckywheel.ytd).

Usage: python3 make_wheel_decal.py vw_prop_vw_luckywheel.ytd html/wheel_decal.png [--divide 10]

The digits are cut from the game's own sheet, so the new amounts keep the game's lettering. Needs Python 3, Pillow and numpy.
The output contains the game's artwork: keep it on your own server and out of public repositories.
"""
import re, struct, sys, zlib, argparse
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

W, H = 512, 256
# line positions on the sheet (top y of each amount, x range of the string) and the amount printed there
# The wheel crops the sheet per segment: the cash segments show the whole string ("$20,000"), the RP and chips segments only the digits after
# the dollar sign. So each string has a layout: 'cash' (only cash uses it: the whole string is centred), 'mixed' (cash and chips share it: the
# dollar sign stays where it was and the digits start where they did) and 'digits' (no cash uses it: no dollar sign, digits centred after it).
LEFT = [(115, 369, 427, 7500, 'mixed'), (134, 369, 427, 5000, 'mixed'), (153, 369, 427, 2500, 'mixed')]
RIGHT = [(115, 440, 507, 50000, 'cash'), (134, 440, 507, 40000, 'cash'), (153, 440, 507, 30000, 'cash'), (173, 440, 507, 25000, 'mixed'),
         (193, 440, 507, 20000, 'mixed'), (213, 440, 507, 15000, 'mixed'), (234, 440, 507, 10000, 'mixed')]

def load_sheet(path):
    d = open(path, 'rb').read()
    if d[:4] != b'RSC7': sys.exit('not a resource file')
    out = zlib.decompress(d[16:], -15)
    if b'prop_luckywheel_decal_d' not in out: sys.exit('prop_luckywheel_decal_d is not in this file')
    # the graphics data starts after the system pages; the decal is its first texture (512x256 DXT5)
    start = len(out) - 0x70000
    size = (W // 4) * (H // 4) * 16
    raw = out[start:start + size]
    hdr = b'DDS ' + struct.pack('<7I', 124, 0x1007 | 0x80000, H, W, 0, 0, 1) + b'\0' * 44 + struct.pack('<2I4s5I', 32, 4, b'DXT5', 0, 0, 0, 0, 0) + struct.pack('<5I', 0x1000, 0, 0, 0, 0)
    open('/tmp/_decal.dds', 'wb').write(hdr + raw)
    return np.array(Image.open('/tmp/_decal.dds').convert('RGBA'))

def glyphs_of(a, y0, x0, x1):
    band = a[y0 - 1:y0 + 18, x0 - 2:x1 + 3]
    cols = (band[:, :, 3] > 40).any(axis=0)
    out, i = [], 0
    while i < len(cols):
        if cols[i]:
            j = i
            while j < len(cols) and cols[j]: j += 1
            out.append((x0 - 2 + i, band[:, i:j].copy())); i = j
        else: i += 1
    return out

def fmt(v): return '$' + f'{v:,}'

def main():
    ap = argparse.ArgumentParser(); ap.add_argument('ytd'); ap.add_argument('out'); ap.add_argument('--divide', type=int, default=10)
    ap.add_argument('--check', action='store_true')
    o = ap.parse_args()
    a = load_sheet(o.ytd)
    lib, start = {}, {}
    for y0, x0, x1, v, kind in LEFT + RIGHT:
        text = fmt(v); gl = glyphs_of(a, y0, x0, x1)
        if len(gl) != len(text): sys.exit(f'could not split {text}: {len(gl)} glyphs')
        start[v] = (gl[0][0], gl[1][0]) # x of the dollar sign and of the first digit
        for ch, (gx, g) in zip(text, gl): lib.setdefault(ch, g)
    gap = 2
    res = a.copy()
    def put(x, y0, text):
        for c in text:
            g = lib[c]; res[y0 - 1:y0 + 18, x:x + g.shape[1]] = g; x += g.shape[1] + gap
    def width(text): return sum(lib[c].shape[1] for c in text) + gap * (len(text) - 1)
    for y0, x0, x1, v, kind in LEFT + RIGHT:
        new = v // o.divide
        if new * o.divide != v: sys.exit(f'{v} is not divisible by {o.divide}')
        digits = f'{new:,}'
        miss = [c for c in '$' + digits if c not in lib]
        if miss: sys.exit(f'${digits}: the sheet has no glyph for {miss}')
        res[y0 - 1:y0 + 18, x0 - 2:x1 + 3, 3] = 0 # clear the old string
        dollar_x, digit_x = start[v]
        if kind == 'cash':
            text = '$' + digits; put((x0 + x1) // 2 - width(text) // 2 + 1, y0, text)
        elif kind == 'mixed':
            put(dollar_x, y0, '$'); put(digit_x, y0, digits)
        else:
            put((digit_x + x1) // 2 - width(digits) // 2 + 1, y0, digits)
    Image.fromarray(res).save(o.out)
    print('written', o.out)
main()
