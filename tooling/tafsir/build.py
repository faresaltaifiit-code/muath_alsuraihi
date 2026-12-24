"""Packs the two books that explain the Quran for the app, word for word.

المختصر في تفسير القرآن الكريم (arabic_mokhtasar) explains each ayah, and
السراج في بيان غريب القرآن (arabic_seraj) the unusual words in it. Both come
from QuranEnc.com as they are; nothing in them is changed.

Every term of the second book is found in the ayah by its letters, and its
place on the page comes from the outlines of the words. The words are counted
as Tanzil's Uthmani text divides them, without the basmala before a surah.
A word that has no outline lies in the room between its neighbours.

    python tooling/tafsir/build.py --download <folder>
    python tooling/tafsir/build.py <folder>
"""
import gzip
import json
import re
import sys
import time
import unicodedata
import urllib.request
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path
from statistics import median

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'assets'
TAFSIR, WORDS = 'arabic_mokhtasar', 'arabic_seraj'
LETTER = 6.6  # The usual width of a letter, in PDF points.


def download(folder):
    folder.mkdir(parents=True, exist_ok=True)

    def fetch(job):
        key, surah = job
        path = folder / f'{key}_{surah}.json'
        for attempt in range(4):
            if path.exists():
                return
            try:
                request = urllib.request.Request(
                    f'https://quranenc.com/api/v1/translation/sura/{key}/{surah}',
                    headers={'User-Agent': 'Mozilla/5.0'})
                data = json.load(urllib.request.urlopen(request, timeout=40))
                assert data['result']
                path.write_text(json.dumps(data, ensure_ascii=False), encoding='utf-8')
            except OSError:
                time.sleep(2)
        raise SystemExit(f'{key} {surah} did not arrive')

    with ThreadPoolExecutor(3) as pool:
        list(pool.map(fetch, [(k, s) for k in (TAFSIR, WORDS) for s in range(1, 115)]))


def book(folder, key):
    return {(surah, int(row['aya'])): row['translation'].strip()
            for surah in range(1, 115)
            for row in json.loads((folder / f'{key}_{surah}.json').read_text('utf-8'))['result']}


def quran(name):
    rows = (line.split('|', 2) for line in
            (ASSETS / 'data' / name).read_text('utf-8-sig').splitlines())
    found = {(int(r[0]), int(r[1])): [w for w in r[2].split()
                                      if any(unicodedata.category(c) == 'Lo' for c in w)]
             for r in rows if len(r) == 3 and r[0].isdigit()}
    return {k: v[4:] if k[1] == 1 and k[0] not in (1, 9) else v for k, v in found.items()}


# --- finding a term in its ayah ---------------------------------------------

def letters(word):
    word = re.sub('[\u0610-\u061a\u064b-\u065f\u0670\u0640\u06d6-\u06ed\u200c-\u200f]', '', word)
    for old, new in (('[أإآٱا]', 'ا'), ('[ىئ]', 'ي'), ('ؤ', 'و'), ('ء', ''), ('ة', 'ه'), ('ا+', 'ا')):
        word = re.sub(old, new, word)
    return word


def bones(word):
    """What is left when the spelling of hamza and of long vowels differs."""
    return re.sub(r'(.)\1+', r'\1', re.sub('[اويه]', '', letters(word))).replace('ص', 'س')


def align(plain, uthmani):
    """The number of the Uthmani word that holds each plain one."""
    numbers, at = [], 0
    for index, word in enumerate(uthmani):
        left = len(uthmani) - index - 1
        for size in range(1, 4):
            if len(plain) - at - size < left:
                raise ValueError(uthmani)
            if bones(''.join(plain[at:at + size])) == bones(word):
                break
        else:
            size = 1
        if size == 1 and plain[at] in ('يا', 'ها') and len(plain) - at > left + 1:
            size = 2
        numbers += [index + 1] * size
        at += size
    if at != len(plain):
        raise ValueError(uthmani)
    return numbers


def find(term, plain, numbers, after):
    words = [w for w in map(letters, re.sub(r'[^\u0600-\u06ff ]|[،؛]', ' ', term).split()) if w]
    whole, spelled = ''.join(words), [letters(w) for w in plain]
    hits = []
    for start in range(len(plain)):
        end, text = start, ''
        while end < len(plain) and len(text) < len(whole):
            text += spelled[end]
            end += 1
        if text == whole:
            hits.append((start, end - 1))
    if not hits:  # The open ta of the Mushaf, then hamza written another way.
        open_ta = [letters(w.replace('ة', 'ت')) for w in term.split()]
        for same, wanted in ((lambda w: letters(w.replace('ة', 'ت')), open_ta),
                             (bones, [bones(w) for w in term.split()]),
                             (bones, [bones(w.replace('ة', 'ت')) for w in term.split()])):
            hits = [(i, i + len(wanted) - 1) for i in range(len(plain) - len(wanted) + 1)
                    if [same(w) for w in plain[i:i + len(wanted)]] == wanted]
            if hits:
                break
    if not hits:
        raise ValueError(term)
    places = [(numbers[a], numbers[b]) for a, b in hits]
    # The book follows the ayah. A repeated word is the next one in it.
    return next((p for p in places if p[0] > after), places[0])


# --- the place of the words on the page --------------------------------------

def turns(a, b, c, d):
    """The furthest points of a curve, on one axis."""
    p, q, r = -a + 3 * b - 3 * c + d, 2 * (a - 2 * b + c), b - a
    if abs(p) < 1e-9:
        at = [-r / q] if abs(q) > 1e-9 else []
    else:
        root = q * q - 4 * p * r
        at = [] if root < 0 else [(-q + root ** .5) / (2 * p), (-q - root ** .5) / (2 * p)]
    return [a, d] + [(1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t * t * c + t ** 3 * d
                     for t in at if 0 < t < 1]


def outlines(page):
    sys.path.insert(0, str(ROOT / 'tooling'))
    from mushaf_words import unpack
    data = unpack((ASSETS / 'mushaf-review-words' / f'{page:03}.words.gz').read_bytes())
    found = {}
    for word in data['words']:
        xs, ys, at = [], [], (0, 0)
        for kind, *v in word['commands']:
            if kind == 'c':
                xs += turns(at[0], v[0], v[2], v[4])
                ys += turns(at[1], v[1], v[3], v[5])
                at = v[4:]
            elif kind in 'ml':
                at = v
                xs.append(v[0])
                ys.append(v[1])
        found[tuple(map(int, word['key'].split(':')))] = [min(xs), min(ys), max(xs), max(ys)]
    return page, found


class Page:
    def __init__(self, number, words, markers, cuts):
        self.number, self.words, self.markers, self.cuts = number, words, markers, cuts
        self.lines = {}
        for box in words.values():
            self.lines.setdefault(self.line(box), []).append(box)

    def line(self, box):
        x, y = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
        if not self.cuts:  # The two opening pages. Their lines are 22 apart.
            return round((y - 140) / 22)
        below = 0
        for cut in self.cuts:
            height = cut[1]
            for i in range(2, len(cut), 2):
                if cut[i] > x:
                    break
                height = cut[i + 1]
            if y < height:
                break
            below += 1
        return below

    def box(self, surah, ayah, word, text):
        """The room of a word without an outline, among those missing beside it."""
        key = lambda n: self.words.get((surah, ayah, n))
        first, last = word, word
        while first > 1 and not key(first - 1):
            first -= 1
        while last < len(text) and not key(last + 1):
            last += 1
        before = key(first - 1) or self.markers.get((surah, ayah - 1))
        after = key(last + 1) or self.markers[surah, ayah]
        wide = [len(letters(text[n - 1])) * LETTER for n in range(first, last + 1)]
        if before and self.line(before) == self.line(after):
            rooms = [(after[2], before[0], self.line(after))]
            split = len(wide)
        else:
            edges = self.sides()
            rooms = [(edges[0], before[0], self.line(before)) if before else (0, 0, None),
                     (after[2], edges[1], self.line(after))]
            # The line ends where the words fit the two rooms best.
            split = min(range(len(wide) + 1), key=lambda n: sum(
                abs(right - left - sum(part)) for (left, right, _), part in zip(rooms, (wide[:n], wide[n:]))))
        part = 0 if word - first < split else 1
        left, right, line = rooms[part]
        here = wide[:split] if part == 0 else wide[split:]
        at = word - first - (0 if part == 0 else split)
        scale = (right - left) / sum(here)
        if not 3 < scale * LETTER < 13:
            raise ValueError((self.number, surah, ayah, word, rooms))
        end = right - sum(here[:at]) * scale
        near = self.lines[line]
        return [end - here[at] * scale + .8, median(b[1] for b in near), end - .8, median(b[3] for b in near)]

    def sides(self):
        """How far the lines of the page reach."""
        boxes = [*self.words.values(), *self.markers.values()]
        return min(b[0] for b in boxes), max(b[2] for b in boxes)


def pages():
    source = (ROOT / 'lib/features/mushaf/data/mushaf_line_cuts.dart').read_text('utf-8')
    cuts = {int(p): [[int(v) / 100 for step in cut.split(' ') for v in step.split(',')]
                     for cut in text.split('|')]
            for p, text in re.findall(r"(\d+):\s*'([^']+)'", source)}
    markers = {}
    for page in json.loads((ASSETS / 'data/mushaf-marker-geometry.json').read_text('utf-8'))['pages']:
        height = page['media'][3]
        markers[page['page']] = {(s, a): [l, height - t, r, height - b]
                                 for s, a, l, b, r, t in page['markers']}
    with ProcessPoolExecutor(6) as pool:
        for number, words in pool.map(outlines, range(1, 605), chunksize=8):
            yield Page(number, words, markers[number], cuts.get(number))


def main(folder):
    tafsir, terms = book(folder, TAFSIR), book(folder, WORDS)
    plain, uthmani = quran('quran-simple-clean.txt'), quran('quran-uthmani.txt')
    assert len(tafsir) == len(terms) == len(plain) == len(uthmani) == 6236
    assert all(tafsir.values())
    plain[72, 16] = ['وألو', *plain[72, 16][2:]]  # Written as one word there.

    result, count, filled = {}, 0, []
    for page in pages():
        rows = []
        for surah, ayah in sorted(page.markers):
            after = 0
            for text in filter(str.strip, terms[surah, ayah].split('\n')):
                term = text.split(':', 1)[0]
                first, end = find(term, plain[surah, ayah],
                                  align(plain[surah, ayah], uthmani[surah, ayah]), after)
                after, boxes = end, []
                for word in range(first, end + 1):
                    box = page.words.get((surah, ayah, word))
                    if box is None:
                        box = page.box(surah, ayah, word, uthmani[surah, ayah])
                        filled.append((page.number, f'{surah}:{ayah}:{word}', uthmani[surah, ayah][word - 1],
                                       round((box[2] - box[0]) / len(letters(uthmani[surah, ayah][word - 1])), 1)))
                    if boxes and page.line(boxes[-1]) == page.line(box):
                        old = boxes[-1]
                        boxes[-1] = [min(old[0], box[0]), min(old[1], box[1]),
                                     max(old[2], box[2]), max(old[3], box[3])]
                    else:
                        boxes.append(box)
                rows.append([surah, ayah, text.strip(), *([round(v * 100) for v in b] for b in boxes)])
                count += 1
        if rows:
            result[page.number] = rows

    def write(name, data):
        packed = gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
        (ASSETS / 'data' / name).write_bytes(packed)
        print(name, len(packed))

    write('tafsir.json.gz', [[tafsir[s, a] for a in range(1, 287) if (s, a) in tafsir]
                             for s in range(1, 115)])
    write('word-meanings.json.gz', result)
    print(count, 'terms on', len(result), 'pages,', len(filled), 'words without an outline')
    print(*filled, sep='\n')


if __name__ == '__main__':
    if sys.argv[1] == '--download':
        download(Path(sys.argv[2]))
    else:
        main(Path(sys.argv[1]))
