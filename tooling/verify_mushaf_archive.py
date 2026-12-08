"""Verify the official Hafs vector archive without extracting or bundling it.

Usage: python tooling/verify_mushaf_archive.py PATH_TO_ARCHIVE
Published source and archive SHA-256: https://qurancomplex.gov.sa/mushaf-printing
"""

import argparse
import hashlib
from pathlib import Path
import re
import zipfile
import zlib

OFFICIAL_SHA256 = "c2fa8d93a7c4f689b58eb32756e1ae56cd1b7ce4826f63e09723be8b092224fb"
PATTERN = re.compile(r"(?:^|/)(\d{3})___Hafs39__DM\.ai$")


def digest_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    archive = parser.parse_args().archive
    if digest_file(archive) != OFFICIAL_SHA256:
        raise SystemExit("Archive SHA-256 does not match the official source.")
    repo = Path(__file__).resolve().parent.parent
    with zipfile.ZipFile(archive) as source:
        pages = {}
        for entry in source.infolist():
            match = PATTERN.search(entry.filename)
            if not match:
                continue
            number = int(match.group(1))
            if number in pages:
                raise SystemExit(f"Duplicate page: {number}")
            pages[number] = entry
        missing = set(range(1, 605)) - pages.keys()
        extra = pages.keys() - set(range(1, 605))
        if missing or extra:
            raise SystemExit(f"Invalid page set; missing={sorted(missing)}, extra={sorted(extra)}")
        for number in range(1, 605):
            current = repo / "assets" / "mushaf-vector" / f"{number:03}.aiz"
            original_hash = hashlib.sha256(source.read(pages[number])).hexdigest()
            if hashlib.sha256(zlib.decompress(current.read_bytes())).hexdigest() != original_hash:
                raise SystemExit(f"Bundled page {number} differs from the source.")
        print("Official archive SHA-256 and all 604 page names verified.")
        print("All 604 bundled original pages match the archive.")
        print(f"Vector bytes: {sum(entry.file_size for entry in pages.values())}")
        print(f"Compressed bytes: {sum(entry.compress_size for entry in pages.values())}")
        print("This check does not establish rights for recoloring or visual correctness.")


if __name__ == "__main__":
    main()
