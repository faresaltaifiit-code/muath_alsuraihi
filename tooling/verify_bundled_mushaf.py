from pathlib import Path
import hashlib
import json
import sys

manifest = json.loads(Path("tooling/mushaf_manifest.json").read_text(encoding="utf-8"))
assert len(manifest) == 604
assert {x["page"] for x in manifest} == set(range(1,605))

folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("assets/mushaf-vector")
assert len(list(folder.glob("*.ai"))) == 604

for item in manifest:
    page = folder / f'{item["page"]:03}.ai'
    assert page.is_file(), page
    assert hashlib.sha256(page.read_bytes()).hexdigest() == item["sha256"], page

print("MUSHAF INTEGRITY: 604/604 PASSED")

# Verify all appearance files (including their reconstructed PDF hashes).
import struct
import zlib
appearance_manifest = json.loads(Path("tooling/mushaf_appearance_manifest.json").read_text(encoding="utf-8"))
assert len(appearance_manifest) == 2416
assert {(x["page"], x["theme"]) for x in appearance_manifest} == {(p, t) for p in range(1,605) for t in ("emerald", "black", "gray", "brown")}
assert len(list(folder.glob("*.mud"))) == 2416
for item in appearance_manifest:
    page = folder / f'{item["page"]:03}.ai'
    base = page.read_bytes()
    delta = (folder / f'{item["page"]:03}.{item["theme"]}.mud').read_bytes()
    assert hashlib.sha256(delta).hexdigest() == item["delta_sha256"]
    assert delta[:4] == b"MUD1" and hashlib.sha256(base).digest() == delta[12:44]
    size, patch_size = struct.unpack(">II", delta[4:12])
    assert 0 < size <= 4*1024*1024 and 0 < patch_size <= 1024*1024
    patch = zlib.decompress(delta[76:])
    assert len(patch) == patch_size
    pos = 0
    result = bytearray()
    while pos < len(patch):
        op = patch[pos]; pos += 1
        if op == 0:
            offset, length = struct.unpack(">II", patch[pos:pos+8]); pos += 8
            assert length > 0 and offset+length <= len(base)
            result += base[offset:offset+length]
        elif op == 1:
            length = struct.unpack(">I", patch[pos:pos+4])[0]; pos += 4
            assert length > 0 and pos+length <= len(patch)
            result += patch[pos:pos+length]; pos += length
        else:
            raise ValueError("Invalid MUD operation")
        assert len(result) <= size
    assert len(result) == size and hashlib.sha256(result).digest() == delta[44:76]
    assert hashlib.sha256(result).hexdigest() == item["pdf_sha256"]
print("MUSHAF APPEARANCE INTEGRITY: 2416/2416 PASSED")
