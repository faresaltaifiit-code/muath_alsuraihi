"""Verify Tilawa ref-v3 against the unchanged local Tanzil Uthmani text."""
import argparse
import hashlib
import json
import unicodedata
from collections import Counter
from pathlib import Path

REFERENCE_SHA256 = "9e9cdfa8e6cf394306b0980d9a0db33040aa187fbb1ad2c797271eaf555ed077"


def canonical(token):
    # Quranic annotation marks can differ between Tanzil editions.
    return unicodedata.normalize("NFC", token).translate(
        {code: None for code in range(0x06D6, 0x06EE)})


def words(text):
    # Keep letters and attached marks intact. Skip standalone stop signs.
    return [(index, canonical(token))
            for index, token in enumerate(text.split())
            if any(unicodedata.category(char).startswith("L") for char in token)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    args = parser.parse_args()
    quran = Path("assets/data/quran-uthmani.txt").read_bytes()
    reference = args.reference.read_bytes()
    if hashlib.sha256(reference).hexdigest() != REFERENCE_SHA256:
        raise ValueError("Unexpected Tilawa reference checksum")
    original = {(int(s), int(a)): text for s, a, text in
                (line.split("|", 2) for line in quran.decode("utf-8-sig").splitlines()
                 if line[:1].isdigit())}
    entries = {(row["s"], row["a"]): row["w"] for row in json.loads(reference)["ayahs"]}
    if len(original) != 6236 or original.keys() != entries.keys():
        raise ValueError("Unexpected Quran verse set")
    maps = {}
    mismatches = []
    counts = Counter()
    basmala = [token for _, token in words(original[1, 1])]
    # Tanzil attaches a shadda to the first ba in the Basmala before
    # At-Tin and Al-Qadr. It is still the same unnumbered prefix.
    basmala_variants = [basmala, [basmala[0].replace("ب", "بّ", 1), *basmala[1:]]]
    basmala_variants = [[canonical(token) for token in variant] for variant in basmala_variants]
    for (surah, ayah), text in original.items():
        display = words(text)
        expected = [canonical(token) for token in entries[surah, ayah]]
        if [token for _, token in display] != expected:
            if ayah == 1 and surah not in (1, 9) and [token for _, token in display[:4]] in basmala_variants:
                display = display[4:]
        key = f"{surah}:{ayah}"
        if [token for _, token in display] != expected:
            mismatches.append(key)
            continue
        counts["matched"] += 1
        indices = [index for index, _ in display]
        if indices != list(range(len(text.split()))) or len(indices) != len(expected):
            maps[key] = indices
    result = {"reference": "ref-v3", "quranSha256": hashlib.sha256(quran).hexdigest(),
              "checkedVerses": len(original), "maps": maps, "unverified": mismatches}
    Path("assets/data/tasmee-word-index.json").write_text(
        json.dumps(result, separators=(",", ":")) + chr(10), encoding="utf-8")
    print(f"Verified {counts['matched']}/{len(original)}; {len(mismatches)} excluded; {len(maps)} explicit maps")


if __name__ == "__main__":
    main()
