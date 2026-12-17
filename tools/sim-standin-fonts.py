#!/usr/bin/env python3
# Point a Connect IQ device's simulator fonts at open Roboto TTFs (stand-ins
# for Garmin's bitmap font pack). Heights come from the SDK's Device Reference.
# Close, not exact: text widths differ a little from the real watch.
# Copy Roboto-{Regular,Bold,Black}.ttf and RobotoCondensed-{Regular,Bold}.ttf
# into ~/.Garmin/ConnectIQ/Fonts first. Keeps simulator.json.orig.
# Usage: sim-standin-fonts.py <sdk dir> <device>/simulator.json <device id> <ppi>
import html, json, re, shutil, sys
sdk, simjson, dev, ppi = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4])
t = re.sub(r'<[^>]+>', '|', open(f'{sdk}/doc/docs/Device_Reference/{dev}.html', encoding='utf-8').read())
t = re.sub(r'\|[\s|]*', '|', html.unescape(t))
heights = {}
for m in re.finditer(r'\|FONT_[A-Z_]+\|([^|]+)\|(\d+)\|([A-Z0-9_\-]+)', t):
    heights.setdefault('FNT_' + m.group(3), (m.group(1), int(m.group(2))))
    heights.setdefault(m.group(3), (m.group(1), int(m.group(2))))
import os
if not os.path.exists(simjson + '.orig'):
    shutil.copyfile(simjson, simjson + '.orig')
d = json.load(open(simjson + '.orig'))
for fs, fs0 in zip(d['fonts'], json.load(open(simjson + '.orig'))['fonts']):
    for f, f0 in zip(fs['fonts'], fs0['fonts']):
        name = f0['filename']
        face, h = heights.get(name, (None, None))
        if h is None:
            m = re.search(r'(\d+)[BM]?$', name)
            h = round(int(m.group(1)) / 0.711 * 1.172) if m else 30
        n = (face or name).upper()
        if 'BLACK' in n: ttf = 'Roboto-Black'
        elif 'CONDENSED' in n or 'CDPG' in n or '_BC_' in n: ttf = 'RobotoCondensed-Bold'
        else: ttf = 'Roboto-Bold' if re.search(r'\d+B$', name) else 'Roboto-Regular'
        em = h / 1.172
        asc = round(h * 1900 / 2400)
        f.clear()
        f.update({'name': f0['name'], 'filename': ttf, 'type': 'ttf', 'size': round(em * 72 / ppi, 4), 'height': h, 'ascent': asc, 'descent': h - asc})
json.dump(d, open(simjson, 'w'), indent=2)
print(sum(len(fs['fonts']) for fs in d['fonts']), 'fonts patched')
