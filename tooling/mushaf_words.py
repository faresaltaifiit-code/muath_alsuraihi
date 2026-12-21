"""Packs the outlines of the words of every Mushaf page, exact to the digit.

The outlines come as text (`<page>.json.gz`), three decimals a number. Packed,
each number is a whole one of thousandths, told by its distance from the point
before it, and laid out so that gzip finds what repeats: 176 MB become 53.

A packed page is gzip of, with 32 bit little endian lengths:
    length, JSON: version, status, page, sourceHash, words (their keys)
    length, one byte a command: 0 m, 1 l, 2 c, 3 z, 4 the word ends
    length, the numbers: the distances of all x then all y, zigzag, 24 bits;
    first the high bytes of all, then the middle ones, then the low ones

    python tooling/mushaf_words.py <folder of json.gz> <output folder> [hashes.json]
"""
import gzip
import hashlib
import json
import struct
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

KINDS = 'mlcz'
SIZES = (2, 2, 6, 0)


def pack(page):
    commands, axes = bytearray(), ([], [])
    at = [0, 0]
    for word in page['words']:
        for kind, *numbers in word['commands']:
            commands.append(KINDS.index(kind))
            if len(numbers) != SIZES[commands[-1]]:
                raise ValueError(word['key'])
            for i, number in enumerate(numbers):
                whole = round(number * 1000)
                if whole / 1000 != number:
                    raise ValueError(f'{number} has more than three decimals')
                step = whole - at[i % 2]
                axes[i % 2].append(step * 2 if step >= 0 else -step * 2 - 1)
                at[i % 2] = whole
        commands.append(4)
    steps = axes[0] + axes[1]
    if max(steps) >> 24:
        raise ValueError('a distance is too long')
    head = json.dumps({**page, 'version': 2, 'words': [w['key'] for w in page['words']]},
                      separators=(',', ':')).encode()
    numbers = b''.join(bytes(s >> shift & 255 for s in steps) for shift in (16, 8, 0))
    return gzip.compress(b''.join(struct.pack('<I', len(part)) + part
                                  for part in (head, bytes(commands), numbers)), 9, mtime=0)


def unpack(data):
    data, parts, at = gzip.decompress(data), [], 0
    while at < len(data):
        size, = struct.unpack_from('<I', data, at)
        parts.append(data[at + 4:at + 4 + size])
        at += 4 + size
    head, commands, numbers = parts
    page, count = json.loads(head), len(numbers) // 3
    axes = []
    for start, end in ((0, count // 2), (count // 2, count)):
        axis, total = [], 0
        for i in range(start, end):
            step = numbers[i] << 16 | numbers[count + i] << 8 | numbers[2 * count + i]
            total += -(step + 1 >> 1) if step & 1 else step >> 1
            axis.append(total / 1000)
        axes.append(axis)
    points, words, current = iter(zip(*axes)), [], []
    for command in commands:
        if command == 4:
            words.append({'key': page['words'][len(words)], 'commands': current})
            current = []
        else:
            current.append([KINDS[command],
                            *(v for _ in range(SIZES[command] // 2) for v in next(points))])
    return {**page, 'version': 1, 'words': words}


def convert(job):
    source, target = job
    page = json.loads(gzip.decompress(source.read_bytes()))
    data = pack(page)
    if unpack(data) != page:
        raise ValueError(f'{source} did not come back the same')
    target.write_bytes(data)
    return target.name[:3], hashlib.sha256(data).hexdigest()


def main(source, output, hashes=None):
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    jobs = [(path, output / f'{path.name[:3]}.words.gz')
            for path in sorted(Path(source).glob('*.json.gz'))]
    with ProcessPoolExecutor(6) as pool:
        files = dict(pool.map(convert, jobs, chunksize=8))
    if hashes:
        path = Path(hashes)
        old = json.loads(path.read_text(encoding='utf-8'))
        path.write_text(json.dumps({**old, 'version': 2, 'files': files},
                                   separators=(',', ':')), encoding='utf-8', newline='')
    print(len(files), 'pages, every number the same')


if __name__ == '__main__':
    main(*sys.argv[1:])
