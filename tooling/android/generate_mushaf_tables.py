"""Copies the verified page tables from the iOS sources for the Android viewer.

Run again whenever the Swift tables change. Nothing is computed here.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / 'packages' / 'mushaf_vector_view'
SWIFT = ROOT / 'ios' / 'Classes'
RAW = ROOT / 'android' / 'src' / 'main' / 'res' / 'raw'

delta = (SWIFT / 'MushafEmeraldDelta.swift').read_text(encoding='utf-8')
expected = re.findall(r'^\s*((?:black|emerald|ivory|white)-\d{3} [0-9a-f]{64})\s*$', delta, re.M)
originals = re.findall(r'^\s*(\d{3} \d+ [0-9a-f]{64})\s*$', delta, re.M)
assert len(expected) == len(set(expected)) == 604 * 4, len(expected)
assert len(originals) == 604, len(originals)

layout = (SWIFT / 'Mushaf225Layout.swift').read_text(encoding='utf-8')
number = r'(-?\d+\.\d+)'
rect = re.compile(rf'CGRect\(x: {number}, y: {number}, width: {number}, height: {number}\)')
rows = []
for page, rest in re.findall(r'^\s*(\d+): Mushaf225Layout\((.*)\),\s*$', layout, re.M):
    rects = rect.findall(rest)
    assert rest.count('CGRect') == len(rects) >= 3, page
    rows.append(' '.join([page, *(v for r in rects for v in r)]))
assert len(rows) == layout.count(': Mushaf225Layout(body:'), len(rows)

RAW.mkdir(parents=True, exist_ok=True)
for name, lines in (('mushaf_appearances', expected), ('mushaf_originals', originals), ('mushaf_layout', rows)):
    (RAW / f'{name}.txt').write_text('\n'.join(lines) + '\n', encoding='ascii', newline='\n')
print(len(expected), len(originals), len(rows))
