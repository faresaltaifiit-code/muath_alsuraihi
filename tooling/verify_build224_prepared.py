"""Verify prepared Build 224 files without modifying or extracting assets."""
from pathlib import Path
import hashlib
import json
import struct
import zlib

root = Path(__file__).resolve().parents[2]
originals = root / 'mushaf-repo' / 'assets' / 'mushaf-vector'
compressed = root / 'mushaf-build224-compressed'
light = root / 'mushaf-build224-light-themes'
pages = json.loads((compressed / 'compression_manifest.json').read_text(encoding='utf-8'))['pages']
light_entries = json.loads((light / 'light_appearance_manifest.json').read_text(encoding='utf-8'))
old_entries = json.loads((root / 'mushaf-repo' / 'tooling' / 'mushaf_appearance_manifest.json').read_text(encoding='utf-8'))
entries = [e for e in old_entries if e['theme'] in ('emerald', 'black')] + light_entries
assert {p['page'] for p in pages} == set(range(1, 605)) and len(pages) == 604
assert {(e['page'], e['theme']) for e in entries} == {(p, t) for p in range(1, 605) for t in ('emerald', 'black', 'white', 'ivory')}
assert len(entries) == 2416
for item in pages:
    number = item['page']
    data = (compressed / 'pages' / item['file']).read_bytes()
    assert hashlib.sha256(data).hexdigest() == item['compressed_sha256']
    base = zlib.decompress(data)
    assert len(base) == item['original_bytes']
    assert hashlib.sha256(base).hexdigest() == item['original_sha256']
    original_path = originals / f'{number:03}.ai'
    if original_path.is_file():
        assert base == original_path.read_bytes()
    else:
        assert base == zlib.decompress((originals / f'{number:03}.aiz').read_bytes())
    for e in (x for x in entries if x['page'] == number):
        folder = light / 'pages' if e['theme'] in ('ivory', 'white') else originals
        delta = (folder / f'{number:03}.{e["theme"]}.mud').read_bytes()
        assert hashlib.sha256(delta).hexdigest() == e['delta_sha256']
        assert delta[:4] == b'MUD1' and delta[12:44] == hashlib.sha256(base).digest()
        size, patch_size = struct.unpack('>II', delta[4:12])
        patch = zlib.decompress(delta[76:])
        assert len(patch) == patch_size
        pos = 0
        result = bytearray()
        while pos < len(patch):
            op = patch[pos]; pos += 1
            if op == 0:
                offset, length = struct.unpack('>II', patch[pos:pos + 8]); pos += 8
                assert length > 0 and offset + length <= len(base)
                result.extend(base[offset:offset + length])
            elif op == 1:
                length = struct.unpack('>I', patch[pos:pos + 4])[0]; pos += 4
                assert length > 0 and pos + length <= len(patch)
                result.extend(patch[pos:pos + length]); pos += length
            else:
                raise ValueError(f'Unknown patch operation: {op}')
            assert len(result) <= size
        digest = hashlib.sha256(result).digest()
        assert len(result) == size and digest == delta[44:76]
        assert digest.hex() == e['pdf_sha256']
print('PAGES 604/604; APPEARANCES 2416/2416')
