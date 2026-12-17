"""Reads the colour layers of one King Fahd Complex page font (COLR v0)."""
import gzip
import json
import os
import struct
import zipfile
from functools import lru_cache

PACK = os.path.join(os.environ['LOCALAPPDATA'],
                    'Pub/Cache/hosted/pub.dev/mushaf-0.2.1/assets/packs/hafs.zip')
ROOT = 'assets/quran/hafs_qcf4/'


class ColorFont:
    def __init__(self, data):
        self.d = data
        count = struct.unpack('>H', data[4:6])[0]
        self.t = {}
        for i in range(count):
            tag, _, offset, length = struct.unpack('>4sIII', data[12 + 16 * i:28 + 16 * i])
            self.t[tag.decode()] = (offset, length)
        head = self.t['head'][0]
        self.long = struct.unpack('>h', data[head + 50:head + 52])[0]
        self.glyphs = struct.unpack('>H', data[self.t['maxp'][0] + 4:self.t['maxp'][0] + 6])[0]
        self._cmap()
        self._colr()

    def _cmap(self):
        base = self.t['cmap'][0]
        d = self.d
        self.cmap = {}
        for i in range(struct.unpack('>H', d[base + 2:base + 4])[0]):
            o = base + struct.unpack('>I', d[base + 8 + 8 * i:base + 12 + 8 * i])[0]
            kind = struct.unpack('>H', d[o:o + 2])[0]
            if kind == 4:
                n = struct.unpack('>H', d[o + 6:o + 8])[0] // 2
                ends = struct.unpack(f'>{n}H', d[o + 14:o + 14 + 2 * n])
                p = o + 16 + 2 * n
                starts = struct.unpack(f'>{n}H', d[p:p + 2 * n])
                deltas = struct.unpack(f'>{n}h', d[p + 2 * n:p + 4 * n])
                q = p + 4 * n
                offsets = struct.unpack(f'>{n}H', d[q:q + 2 * n])
                for k in range(n):
                    for c in range(starts[k], min(ends[k], 0xFFFE) + 1):
                        if offsets[k]:
                            a = q + 2 * k + offsets[k] + 2 * (c - starts[k])
                            g = struct.unpack('>H', d[a:a + 2])[0]
                            g = (g + deltas[k]) & 0xFFFF if g else 0
                        else:
                            g = (c + deltas[k]) & 0xFFFF
                        if g:
                            self.cmap[c] = g
            elif kind == 12:
                for k in range(struct.unpack('>I', d[o + 12:o + 16])[0]):
                    a, b, g = struct.unpack('>III', d[o + 16 + 12 * k:o + 28 + 12 * k])
                    for c in range(a, b + 1):
                        self.cmap[c] = g + c - a

    def _colr(self):
        d = self.d
        o = self.t['COLR'][0]
        _, bases, base_at, layer_at, _ = struct.unpack('>HHIIH', d[o:o + 14])
        self.layers = {}
        for i in range(bases):
            g, first, n = struct.unpack('>HHH', d[o + base_at + 6 * i:o + base_at + 6 * i + 6])
            self.layers[g] = [struct.unpack('>HH', d[o + layer_at + 4 * k:o + layer_at + 4 * k + 4])
                              for k in range(first, first + n)]
        o = self.t['CPAL'][0]
        _, entries, _, _, first = struct.unpack('>HHHHI', d[o:o + 12])
        self.palette = []
        for k in range(entries):
            b, g, r, a = d[o + first + 4 * k:o + first + 4 * k + 4]
            self.palette.append((r, g, b, a))

    @lru_cache(None)
    def outline(self, glyph):
        """Contours as lists of (x, y, on-curve)."""
        d = self.d
        loca = self.t['loca'][0]
        if self.long:
            a, b = struct.unpack('>II', d[loca + 4 * glyph:loca + 4 * glyph + 8])
        else:
            a, b = (2 * v for v in struct.unpack('>HH', d[loca + 2 * glyph:loca + 2 * glyph + 4]))
        if a == b:
            return []
        o = self.t['glyf'][0] + a
        contours = struct.unpack('>h', d[o:o + 2])[0]
        p = o + 10
        if contours < 0:
            out = []
            while True:
                flags, child = struct.unpack('>HH', d[p:p + 4])
                p += 4
                if flags & 1:
                    dx, dy = struct.unpack('>hh', d[p:p + 4]); p += 4
                else:
                    dx, dy = struct.unpack('>bb', d[p:p + 2]); p += 2
                m = [1, 0, 0, 1]
                if flags & 8:
                    m[0] = m[3] = struct.unpack('>h', d[p:p + 2])[0] / 16384; p += 2
                elif flags & 0x40:
                    m[0], m[3] = (v / 16384 for v in struct.unpack('>hh', d[p:p + 4])); p += 4
                elif flags & 0x80:
                    m = [v / 16384 for v in struct.unpack('>hhhh', d[p:p + 8])]; p += 8
                for c in self.outline(child):
                    out.append([(x * m[0] + y * m[2] + dx, x * m[1] + y * m[3] + dy, on) for x, y, on in c])
                if not flags & 0x20:
                    return out
        ends = struct.unpack(f'>{contours}H', d[p:p + 2 * contours])
        p += 2 * contours
        p += 2 + struct.unpack('>H', d[p:p + 2])[0]
        n = ends[-1] + 1
        flags = []
        while len(flags) < n:
            f = d[p]; p += 1
            flags.append(f)
            if f & 8:
                flags += [f] * d[p]; p += 1
        axes = []
        for short, same in ((2, 16), (4, 32)):
            v, out = 0, []
            for f in flags:
                if f & short:
                    v += d[p] if f & same else -d[p]; p += 1
                elif not f & same:
                    v += struct.unpack('>h', d[p:p + 2])[0]; p += 2
                out.append(v)
            axes.append(out)
        out, start = [], 0
        for e in ends:
            out.append([(axes[0][i], axes[1][i], flags[i] & 1) for i in range(start, e + 1)])
            start = e + 1
        return out

    def parts(self, text):
        """[(colour, contours)] of a word, in font units."""
        out = []
        for c in text:
            g = self.cmap.get(ord(c))
            if g is None:
                continue
            for layer, colour in self.layers.get(g, [(g, 0xFFFF)]):
                rgb = None if colour == 0xFFFF else self.palette[colour]
                out.append((rgb, self.outline(layer)))
        return out


def quads(contour):
    """A TrueType contour as a start and quadratic pieces (control, end)."""
    n = len(contour)
    first = next((i for i, p in enumerate(contour) if p[2]), None)
    if first is None:
        a, b = contour[0], contour[1]
        start = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        points = contour[1:] + contour[:1]
    else:
        start = contour[first][:2]
        points = contour[first + 1:] + contour[:first]
    out, control = [], None
    for x, y, on in points:
        if on:
            out.append((control or None, (x, y)))
            control = None
        else:
            if control:
                out.append((control, ((control[0] + x) / 2, (control[1] + y) / 2)))
            control = (x, y)
    out.append((control, start))
    return start, out


def bounds(parts):
    """The real extent of the ink, not of the curve handles."""
    xs, ys = [], []
    for _, contours in parts:
        for contour in contours:
            (x, y), pieces = quads(contour)
            xs.append(x)
            ys.append(y)
            for control, (ex, ey) in pieces:
                if control:
                    for t in (.15, .3, .4, .5, .6, .7, .85):
                        a, b, c = (1 - t) ** 2, 2 * t * (1 - t), t * t
                        xs.append(a * x + b * control[0] + c * ex)
                        ys.append(a * y + b * control[1] + c * ey)
                xs.append(ex)
                ys.append(ey)
                x, y = ex, ey
    return min(xs), min(ys), max(xs), max(ys)


_zip = None


def _pack():
    global _zip
    if _zip is None:
        _zip = zipfile.ZipFile(PACK)
    return _zip


@lru_cache(2)
def page_font(page):
    return ColorFont(gzip.decompress(_pack().read(f'{ROOT}fonts/QCF4{page:03}_COLOR-Regular.ttf.gz')))


@lru_cache(1)
def word_texts():
    """(surah, ayah, word) -> (text, id), and id -> page."""
    words = json.loads(gzip.decompress(_pack().read(ROOT + 'qpc-v4.json.gz'))).values()
    info = json.loads(gzip.decompress(_pack().read(ROOT + 'qpc_v4_ayah_info.json.gz')))
    info = info if isinstance(info, list) else list(info.values())
    if info and isinstance(info[0], list):
        info = [x for part in info for x in part]
    pages, rows = {}, {}
    for x in info:
        if x['line_type'] != 'ayah':
            continue
        for i in range(int(x['first_word_id']), int(x['last_word_id']) + 1):
            pages[i] = int(x['page_number'])
            rows[i] = int(x['line_number'])
    return {(int(w['surah']), int(w['ayah']), int(w['word'])): (w['text'], int(w['id'])) for w in words}, pages, rows
