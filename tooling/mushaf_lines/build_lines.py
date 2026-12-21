"""Finds where the lines of every Mushaf page can be moved apart.

Only positions are written. The original pages are never changed. Every piece
of ink is given to one line (by the verified word outlines first), and the cut
between two lines never touches ink. A page that does not pass is listed.

Run from the repository root:  python -X utf8 tooling/mushaf_lines/build_lines.py [pages...]
"""
import gzip
import json
import re
import sys
import zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import fitz
import numpy as np

import color_font

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from mushaf_words import unpack  # noqa: E402

K = 4  # pixels for one PDF point
UNITS = 162.0  # font units for one PDF point
ROOT = Path(__file__).resolve().parents[2]


def table(path):
    text = (ROOT / path).read_text(encoding='utf-8')
    return {int(m[1]): tuple(float(v) for v in m[2].split(','))
            for m in re.finditer(r'(\d+): Rect\.fromLTRB\(([^)]*)\)', text)}


FIT = table('lib/features/mushaf/data/mushaf_safe_fit_bounds.dart')
MARKERS = {p['page']: p for p in json.loads(
    (ROOT / 'assets/data/mushaf-marker-geometry.json').read_text(encoding='utf-8'))['pages']}


def label(ink):
    """Connected pieces (8 neighbours), by joining runs of ink row by row."""
    parent = [0]

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    out = np.zeros(ink.shape, np.int32)
    before = []
    for y in range(ink.shape[0]):
        edge = np.flatnonzero(np.diff(np.concatenate(([0], ink[y].astype(np.int8), [0]))))
        runs = []
        for a, b in zip(edge[::2].tolist(), edge[1::2].tolist()):
            mine = 0
            for pa, pb, pl in before:
                if pa <= b and a <= pb:
                    r = find(pl)
                    if not mine:
                        mine = r
                    elif mine != r:
                        parent[r] = mine
            if not mine:
                parent.append(len(parent))
                mine = len(parent) - 1
            runs.append((a, b, mine))
            out[y, a:b] = mine
        before = runs
    roots = np.array([find(i) for i in range(len(parent))])
    _, flat = np.unique(roots[out], return_inverse=True)
    flat = flat.reshape(out.shape)
    return flat, int(flat.max())


def extent(commands):
    xs, ys = [], []
    x = y = 0
    for c in commands:
        if c[0] == 'c':
            for t in (.15, .3, .4, .5, .6, .7, .85):
                k = ((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3)
                xs.append(k[0] * x + k[1] * c[1] + k[2] * c[3] + k[3] * c[5])
                ys.append(k[0] * y + k[1] * c[2] + k[2] * c[4] + k[3] * c[6])
        if len(c) > 1:
            x, y = c[-2:]
            xs.append(x)
            ys.append(y)
    return min(xs), min(ys), max(xs), max(ys)


def read_words(page):
    raw = (ROOT / f'assets/mushaf-review-words/{page:03}.words.gz').read_bytes()
    found = [[tuple(int(v) for v in word['key'].split(':')), extent(word['commands']), word['commands']]
             for word in unpack(raw)['words']]
    found.sort(key=lambda w: w[0])
    return found


def draw(shapes, media, clip):
    """Draws filled shapes, each in a colour that names its line (1..15)."""
    sheet = fitz.open()
    page = sheet.new_page(width=media[0], height=media[1])
    out = [f'1 0 0 -1 0 {media[1]} cm']
    for line, path in shapes:
        out.append(f'{(line * 10 + 5) / 255:.5f} 0 0 rg {path}')
    xref = sheet.get_new_xref()
    sheet.update_object(xref, '<<>>')
    sheet.update_stream(xref, '\n'.join(out).encode())
    page.set_contents(xref)
    fitz.TOOLS.set_aa_level(0)
    pix = page.get_pixmap(matrix=fitz.Matrix(K, K), clip=clip, alpha=False)
    fitz.TOOLS.set_aa_level(8)
    got = np.frombuffer(pix.samples, np.uint8).reshape(pix.height, pix.width, 3)
    return np.where(got[:, :, 1] == 255, 0, got[:, :, 0] // 10).astype(int)


def outline(commands):
    return ' '.join('h' if c[0] == 'z' else ' '.join(f'{v:.3f}' for v in c[1:]) + ' ' + c[0]
                    for c in commands) + ' f*'


def glyph(contours, dx, dy):
    """A font outline in page points, placed at dx, dy."""
    out = []
    for contour in contours:
        start, pieces = color_font.quads(contour)
        x, y = start[0] / UNITS + dx, dy - start[1] / UNITS
        out.append(f'{x:.3f} {y:.3f} m')
        for control, end in pieces:
            ex, ey = end[0] / UNITS + dx, dy - end[1] / UNITS
            if control is None:
                out.append(f'{ex:.3f} {ey:.3f} l')
            else:
                cx, cy = control[0] / UNITS + dx, dy - control[1] / UNITS
                out.append(f'{x + 2 / 3 * (cx - x):.3f} {y + 2 / 3 * (cy - y):.3f} '
                           f'{ex + 2 / 3 * (cx - ex):.3f} {ey + 2 / 3 * (cy - ey):.3f} {ex:.3f} {ey:.3f} c')
            x, y = ex, ey
        out.append('h')
    return ' '.join(out) + ' f'


def refine(item, sheet, clip):
    """Moves a word to its exact place, at four times the detail."""
    global K
    x0, y0, x1, y1 = item['box']
    ax, ay = item['at']
    area = fitz.Rect(ax + x0 - 1.5, ay - y1 - 1.5, ax + x1 + 1.5, ay - y0 + 1.5) & sheet.rect
    rough, K = K, 16
    try:
        pix = sheet.get_pixmap(matrix=fitz.Matrix(K, K), clip=area, alpha=False)
        field = np.frombuffer(pix.samples, np.uint8).reshape(pix.height, pix.width, 3).max(axis=2) < 150
        shape = draw([(1, glyph([c for _, cs in item['parts'] for c in cs if not boxed(c)], ax, ay))],
                     (sheet.rect.width, sheet.rect.height), area)[:pix.height, :pix.width] > 0
        ys, xs = np.nonzero(shape)
        keep = slice(None, None, max(1, len(ys) // 6000))
        ys, xs = ys[keep], xs[keep]
        best = (-1, 0, 0)
        for dy in range(-14, 15):
            for dx in range(-14, 15):
                yy, xx = ys + dy, xs + dx
                ok = (yy >= 0) & (xx >= 0) & (yy < field.shape[0]) & (xx < field.shape[1])
                hit = field[yy[ok], xx[ok]].sum() / len(ys)
                if hit > best[0] + 1e-9:
                    best = (float(hit), dx, dy)
        return (ax + best[1] / K, ay + best[2] / K), best[0]
    finally:
        K = rough


def place_words(page, words, ink, clip, media, notes, sheet):
    """Puts the colour font's outline of every word exactly over the page.

    The font is the same drawing at another size, so a word needs only its
    place. Words without a stored outline are found by matching the ink.
    """
    texts, pages, rows = color_font.word_texts()
    font = color_font.page_font(page)
    stored = {w[0]: w for w in words}
    # The first two pages are printed larger.
    global UNITS
    ratios = []
    for key, box, _ in words:
        b = color_font.bounds(font.parts(texts[key][0]))
        ratios += [(b[2] - b[0]) / (box[2] - box[0]), (b[3] - b[1]) / (box[3] - box[1])]
    UNITS = float(np.median(ratios))
    keys = sorted(k for k, (_, i) in texts.items() if pages.get(i) == page)
    last = {}
    for k in texts:
        last[k[:2]] = max(last.get(k[:2], 0), k[2])
    placed, waiting = [], []
    for key in keys:
        if key[2] == last[key[:2]]:
            continue  # the verse sign
        text, i = texts[key]
        parts = font.parts(text)
        x0, y0, x1, y1 = (v / UNITS for v in color_font.bounds(parts))
        found = stored.get(key)
        item = {'key': key, 'row': rows[i], 'parts': parts, 'box': (x0, y0, x1, y1)}
        if found:
            a, b, c, d = found[1]
            if abs((c - a) - (x1 - x0)) < .35 and abs((d - b) - (y1 - y0)) < .35:
                item['at'] = ((a + c) / 2 - (x0 + x1) / 2, (b + d) / 2 + (y0 + y1) / 2)
                placed.append(item)
                continue
        waiting.append(item)
    base = {}
    for item in placed:
        base.setdefault(item['row'], []).append(item['at'][1])
    if waiting:
        taken = draw([(1, glyph([c for _, cs in i['parts'] for c in cs], *i['at'])) for i in placed], media, clip)
        rest = ink & (taken[:ink.shape[0], :ink.shape[1]] == 0)
        for item in waiting:
            level = np.median(base[item['row']]) if item['row'] in base else None
            x0, y0, x1, y1 = item['box']
            if level is None:
                notes.append(f"no level for {item['key']}")
                continue
            around = fitz.Rect(clip.x0, level - y1 - 3, clip.x1, level - y0 + 3) & clip
            shape = draw([(1, glyph([c for _, cs in item['parts'] for c in cs], clip.x0 + 3 - x0, level))], media,
                         fitz.Rect(clip.x0, around.y0, clip.x0 + x1 - x0 + 6, around.y1)) > 0
            oy = max(0, round((around.y0 - clip.y0) * K))
            field = rest[oy:oy + shape.shape[0]]
            shape = shape[:field.shape[0]]
            ys, xs = np.nonzero(shape)
            best = (-1, 0, 0)
            for dy in range(-6, 7):
                yy = ys + dy
                ok = (yy >= 0) & (yy < field.shape[0])
                for dx in range(-3 * K, field.shape[1] - int((x1 - x0 + 3) * K) + 4):
                    xx = xs[ok] + dx
                    inside = (xx >= 0) & (xx < field.shape[1])
                    hit = field[yy[ok][inside], xx[inside]].sum() / len(xs)
                    if hit > best[0]:
                        best = (float(hit), dx, dy)
            item['at'] = (clip.x0 + 3 - x0 + best[1] / K, level + best[2] / K)
            item['at'], sure = refine(item, sheet, clip)
            if sure < .93:
                notes.append(f"weak match {item['key']} {sure:.2f}")
            placed.append(item)
    return placed


def build(page):
    notes = []
    pdf = fitz.open(stream=zlib.decompress((ROOT / f'assets/mushaf-vector/{page:03}.aiz').read_bytes()),
                    filetype='pdf')
    sheet = pdf[0]
    media = (sheet.rect.width, sheet.rect.height)
    body = MARKERS[page].get('body')
    left, low, right, high = body if body else FIT[page]
    clip = fitz.Rect(left, media[1] - high, right, media[1] - low)
    pix = sheet.get_pixmap(matrix=fitz.Matrix(K, K), clip=clip, alpha=False)
    art = np.frombuffer(pix.samples, np.uint8).reshape(pix.height, pix.width, 3)
    ink = art.min(axis=2) < 246
    solid = art.max(axis=2) < 110
    labels, count = label(ink)
    height, width = ink.shape
    ox, oy = pix.x / K, pix.y / K

    words = read_words(page)
    placed = place_words(page, words, ink, clip, media, notes, sheet)
    stamped = draw([(i['row'], glyph([c for _, cs in i['parts'] for c in cs], *i['at'])) for i in placed],
                   media, clip)[:height, :width]
    stored = draw([(1, outline(w[2])) for w in words], media, clip)[:height, :width]
    numbers = sorted({i['row'] for i in placed})

    def middle(n):
        return float(np.median([i['at'][1] - (i['box'][1] + i['box'][3]) / 2 for i in placed if i['row'] == n]))
    middles = [middle(n) for n in numbers]

    yy, xx = np.nonzero(labels)
    ll = labels[yy, xx]
    size = np.bincount(ll, minlength=count + 1)
    top = np.full(count + 1, 10**6)
    bottom = np.zeros(count + 1, int)
    lx = top.copy()
    rx = bottom.copy()
    np.minimum.at(top, ll, yy)
    np.maximum.at(bottom, ll, yy + 1)
    np.minimum.at(lx, ll, xx)
    np.maximum.at(rx, ll, xx + 1)
    votes = np.zeros((count + 1, 17), int)
    np.add.at(votes, (ll, stamped[yy, xx]), 1)
    votes[:, 0] = 0

    # The page frame can show at the very edge. It belongs to no line.
    frame = (bottom - top) > 60 * K
    frame |= ((top == 0) | (bottom == height)) & (bottom - top < 4 * K) & (rx - lx > 60 * K)
    frame[0] = False

    # Its upright sides cross every cut, so they are drawn on between the lines.
    edge = ink[height // 10:height - height // 10].mean(axis=0) > .97
    near = 5 * K
    inner = [int(np.flatnonzero(edge[:near]).max()) + 1 if edge[:near].any() else 0,
             width - near + int(np.flatnonzero(edge[-near:]).min()) if edge[-near:].any() else width]
    sides = [round(inner[0] / K + ox, 2) if inner[0] else None,
             round(inner[1] / K + ox, 2) if inner[1] < width else None]

    # Titles and basmalas have a row number too, between or before the words.
    pitch = 27.2 if page > 2 else float(np.median(np.diff(middles)))
    total_rows = 15 if page > 2 else max(numbers)
    centres = np.interp(range(1, total_rows + 1), numbers, middles)
    for n in range(1, total_rows + 1):
        if n < numbers[0]:
            centres[n - 1] = middles[0] - pitch * (numbers[0] - n)
        if n > numbers[-1]:
            centres[n - 1] = middles[-1] + pitch * (n - numbers[-1])
    if np.diff(centres).min() < pitch * .7:
        notes.append('uneven rows')
    of_line = {n: n - 1 for n in range(1, total_rows + 1)}

    row = np.zeros(count + 1, int) - 1
    for i in range(1, count + 1):
        total = votes[i].sum()
        if total:
            best = int(votes[i].argmax())
            row[i] = of_line[best]
            other = total - votes[i][best]
            if other > 6:
                notes.append(f'joined ink {other} at {lx[i] / K + ox:.0f},{top[i] / K + oy:.0f}')
    # Large pieces without a word (verse signs, titles) sit on their own row.
    free = [i for i in range(1, count + 1) if row[i] < 0 and not frame[i]]
    for i in list(free):
        away = abs(centres - ((top[i] + bottom[i]) / 2 / K + oy))
        if size[i] > 9 * K * K and away.min() < pitch * .3:
            row[i] = int(away.argmin())
            free.remove(i)
    wordless = [n for n in range(total_rows) if n + 1 not in numbers]
    titles = {row[i]: (top[i], bottom[i]) for i in range(1, count + 1)
              if row[i] in wordless and rx[i] - lx[i] > 200 * K and bottom[i] - top[i] > 15 * K}
    spans = {}
    for i in range(1, count + 1):
        if row[i] in wordless:
            a, b = spans.get(row[i], (10**6, 0))
            spans[row[i]] = (min(a, lx[i]), max(b, rx[i]))
    for i in list(free):
        mid = (top[i] + bottom[i]) / 2
        y = mid / K + oy
        # The line over a place of prostration belongs to the words under it.
        if rx[i] - lx[i] > 25 * K and bottom[i] - top[i] < 3 * K and y < centres[-1]:
            row[i] = int(np.argmax(centres > y))
            free.remove(i)
            continue
        inside = [n for n, (a, b) in titles.items() if a - K <= mid <= b + K]
        # Every mark of a verse is known by now, so others are of a basmala.
        open_rows = [n for n in wordless if n not in titles and abs(centres[n] - y) < pitch * .8
                     and n in spans and spans[n][0] - 3 * K < (lx[i] + rx[i]) / 2 < spans[n][1] + 3 * K]
        if inside or open_rows:
            row[i] = inside[0] if inside else min(open_rows, key=lambda n: abs(centres[n] - y))
            free.remove(i)
    # Small marks follow the closest ink that already has a row.
    while free:
        owner = row[labels]
        left_over = []
        for i in free:
            reach = 9 * K
            y0, y1 = max(0, top[i] - reach), bottom[i] + reach
            x0, x1 = max(0, lx[i] - reach), rx[i] + reach
            near = owner[y0:y1, x0:x1]
            mine = labels[y0:y1, x0:x1] == i
            ky, kx = np.nonzero((near >= 0) & (labels[y0:y1, x0:x1] > 0))
            my, mx = np.nonzero(mine)
            best = {}
            if len(ky):
                for py, px in list(zip(my, mx))[::max(1, len(my) // 24)]:
                    d = (ky - py) ** 2 + (kx - px) ** 2
                    for r in np.unique(near[ky, kx]):
                        v = d[near[ky, kx] == r].min()
                        best[int(r)] = min(best.get(int(r), 1e9), float(v) ** .5 / K)
            if not best:
                left_over.append(i)
                continue
            order = sorted(best, key=best.get)
            row[i] = order[0]
            if len(order) > 1 and best[order[1]] - best[order[0]] < 1.5:
                notes.append(f'unsure piece {size[i]} at {lx[i] / K + ox:.0f},{top[i] / K + oy:.0f} '
                             f'{best[order[0]]:.1f}/{best[order[1]]:.1f}')
        if len(left_over) == len(free):
            for i in left_over:
                row[i] = int(np.argmin(abs(centres - ((top[i] + bottom[i]) / 2 / K + oy))))
                notes.append(f'far piece {size[i]} at {lx[i] / K + ox:.0f},{top[i] / K + oy:.0f}')
            left_over = []
        free = left_over

    # The lowest ink of the rows above and the highest ink of the rows below.
    of = row[labels]
    of[labels == 0] = -1
    # Two words of different lines that touch are told apart by their outlines.
    for i in np.flatnonzero((votes > 6).sum(axis=1) > 1):
        mask = labels == i
        of[mask & (stamped > 0)] = stamped[mask & (stamped > 0)] - 1
        spot = mask & (stamped == 0)
        of[spot] = -1
    counts = {'loose': int(sum(votes[i].sum() == 0 and not frame[i] for i in range(1, count + 1)))}
    cuts = []
    index = np.arange(height)[:, None]
    for i in range(total_rows - 1):
        above = np.where((of >= 0) & (of <= i), index + 1, 0).max(axis=0)
        below = np.where(of > i, index, height).min(axis=0)
        bad = int((above > below).sum())
        if bad:
            notes.append(f'cut {i + 1} crosses {bad} columns at {np.argmax(above > below) / K + ox:.0f}')
        cuts.append(corridor(above, below, (centres[i] + centres[i + 1]) / 2, ox, oy))
    covered = solid & (stamped > 0)
    written = np.isin(labels, [i for i in range(1, count + 1) if votes[i].sum()])
    quality = round(float(covered.sum() / max(1, (written & solid).sum())), 3)
    return {
        'page': page, 'units': UNITS, 'quality': quality,
        'tint': tints(placed), 'centres': [round(c, 2) for c in centres], 'cuts': cuts,
        'frame': sides, 'words': len(words), **counts, 'notes': notes,
    }


def boxed(contour):
    return 4 <= len(contour) <= 5 and all(p[2] for p in contour) and \
        all(a[0] == b[0] or a[1] == b[1] for a, b in zip(contour, contour[1:] + contour[:1]))


def tints(placed):
    """[[colour, row, x, y, contours]] of every coloured part, in font units."""
    out = []
    for item in placed:
        for colour, contours in item['parts']:
            # The font frames a few marks with a thin box, which is not ink.
            contours = [c for c in contours if not boxed(c)]
            if contours and colour and max(colour[:3]) > 20:
                out.append([list(colour[:3]), item['row'] - 1, round(item['at'][0], 3), round(item['at'][1], 3),
                            contours])
    return out


def corridor(above, below, middle, ox, oy):
    """A light staircase that stays between the two edges, in PDF points."""
    width = len(above)

    def widen(values, pick, reach):
        padded = np.pad(values, reach, mode='edge')
        return pick(np.stack([padded[i:i + width] for i in range(2 * reach + 1)]), axis=0)
    # Keep away from the sides of a letter too, as far as the lines allow.
    for reach in (1, 2, 3, 4):
        a, b = widen(above, np.max, reach), widen(below, np.min, reach)
        free = b - a >= 2 * reach
        if reach == 1:
            safe_above, safe_below = above.copy(), below.copy()
        safe_above[free], safe_below[free] = a[free], b[free]
    above, below = safe_above, safe_below
    target = (middle - oy) * K
    out = []
    start = 0
    while start < width:
        lo, hi = above[start], below[start]
        end = start + 1
        while end < width:
            a, b = max(lo, above[end]), min(hi, below[end])
            if b - a < min(7, hi - lo):
                break
            lo, hi = a, b
            end += 1
        room = min(3, (hi - lo) / 2)
        y = min(max(target, lo + room), hi - room)
        out.append((start, y))
        start = end
    points = []
    for x, y in out:
        points += [round(x / K + ox, 2), round(y / K + oy, 2)]
    return points


if __name__ == '__main__':
    wanted = [int(a) for a in sys.argv[1:]] or list(range(1, 605))
    with ProcessPoolExecutor() as pool:
        pages = list(pool.map(build, wanted, chunksize=4))
    import pickle
    (ROOT / 'build/lines.pkl').write_bytes(pickle.dumps(pages))
    from collections import Counter
    print('rows', Counter(len(p['centres']) for p in pages))
    q = sorted((p['quality'], p['page']) for p in pages)
    print('quality', q[:8], q[len(q) // 2])
    print('steps per cut', np.mean([len(c) / 2 for p in pages for c in p['cuts']]))
    bad = [p for p in pages if p['notes']]
    print('pages with notes', len(bad))
    for p in bad[:70]:
        print(p['page'], len(p['centres']), p['notes'][:6])
