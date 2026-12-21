"""Lets the Tilawa engine (MIT, 2.4.0) hand the app the sounds it heard.

The engine scores every sound in every 40 ms, but tells the app only its own
conclusions. This adds one event, `sounds`, that TasmeeJudge reads.

A free session finds the place anywhere in the Quran, but judges less well than
one that knows its passage. Here it becomes such a session once the place is
certain: it tells it in one event, `place`, and hears again all that was
recited, so that no word is lost and the microphone stays open.

    python patch_engine.py <tilawa-embedded.js> <output>
    python patch_engine.py --verify <built app folder>
"""
import hashlib, sys
from pathlib import Path

ORIGINAL = '29f2fc940fa6114b18471bf2773885d682f600d2e86cfd83c7b3e11e47e536e1'
START = 'const step = (e) => {'
CALL = 'return emit([...out, ...checker.push(e, out)]);'
FINISH = 'const finish2 = () => {'
END = 'return emit([...out, ...checker.end(out)]);'
SOUNDS = '''let soundsSent = false;
      // One letter a number: 100 times the negative log probability, up to 9.99.
      const sounds = (e) => {
        const h = e.heads;
        if (!passage || !h || !h.inter1 || h.vocab !== 38) return [];
        let text = "";
        for (let i = 0; i < h.nFrames * 38; i++) text += String.fromCharCode(256 + Math.max(0, Math.min(999, Math.round(h.inter1[i] * -100))));
        const event = { type: "sounds", start: h.startFrame, n: h.nFrames, frames: text };
        if (!soundsSent) {
          soundsSent = true;
          event.words = [];
          index.words.forEach((w, i) => {
            if (w.surah === passage.from.surah && w.ayah >= passage.from.ayah && w.ayah <= passage.to.ayah && w.end > w.start) event.words.push([w.ayah, w.word, index.wordForms[i]]);
          });
        }
        return [event];
      };
      '''


PLACE = r'''const kept = [];
      // The words up to [last] that were heard, found by laying the sounds over the text backwards from there.
      const recitedFrom = (last) => {
        const said = kept.flatMap((e) => e.phonemes).filter((p) => p.p !== "|").slice(-600).reverse();
        const text = [], wordOf = [];
        for (let i = last; i >= 0 && index.words[i].surah === index.words[last].surah && text.length < said.length * 1.4 + 20; i--) {
          const word = index.words[i];
          for (let c = word.end - 1; c >= word.start; c--) {
            text.push(index.phonemes[c]);
            wordOf.push(i);
          }
        }
        let row = [0, ...text.map((_, j) => -j - 1)];
        let best = 0, at = null;
        for (let i = 1; i <= said.length; i++) {
          const next = [-i];
          for (let j = 1; j <= text.length; j++) {
            next[j] = Math.max(row[j - 1] + (said[i - 1].p === text[j - 1] ? 1 : -1), row[j] - 1, next[j - 1] - 1);
            if (next[j] > best) {
              best = next[j];
              at = { word: wordOf[j - 1], frame: said[i - 1].start, length: j };
            }
          }
          row = next;
        }
        if (!at) return null;
        // A few sounds of the ayah before are chance.
        const ayah = index.words[at.word].ayah;
        let next = at.word;
        while (next < last && index.words[next].ayah === ayah) next++;
        const sounds = text.slice(0, at.length).filter((_, j) => index.words[wordOf[j]].ayah === ayah).length;
        if (sounds < 6 && next <= last && index.words[next].ayah !== ayah) at.word = next;
        return { ...at, text: text.slice(0, at.length).reverse().join("") };
      };
      // How many sounds more the likest other place misses, of those heard.
      const nearest = (from) => {
        const heard = kept.flatMap((e) => e.phonemes).filter((p) => p.p !== "|" && p.start >= from.frame).slice(-120).map((p) => p.p).join("");
        const text = index.phonemes, own = text.indexOf(from.text) + from.text.length - heard.length;
        const votes = /* @__PURE__ */ new Map();
        const lookup = gramLookup(index);
        for (let i = 0; i + 4 <= heard.length; i++) {
          for (const at of lookup(heard.slice(i, i + 4)) ?? []) {
            const place = Math.round((at - i) / 6);
            votes.set(place, (votes.get(place) ?? 0) + 1);
          }
        }
        const missed = (start) => {
          const there = text.slice(Math.max(0, start - 8), start + heard.length + 8);
          let row = new Array(there.length + 1).fill(0);
          for (let i = 1; i <= heard.length; i++) {
            const next = [i];
            for (let j = 1; j <= there.length; j++) next[j] = Math.min(row[j - 1] + (heard[i - 1] === there[j - 1] ? 0 : 1), row[j] + 1, next[j - 1] + 1);
            row = next;
          }
          return Math.min(...row);
        };
        // Little was heard, and not all of it fits.
        if (heard.length < 16 && missed(own) > 0) return 0;
        const others = [...votes].filter(([place]) => Math.abs(place * 6 - own) > heard.length / 2 + 12).sort((a, b) => b[1] - a[1]).slice(0, 16);
        return Math.min(...others.map(([place]) => missed(place * 6)), Infinity) - missed(own);
      };
      const placeIn = (events) => {
        const event = events.filter((e) => e.type === "position").at(-1);
        if (!event || event.state !== "locked" || event.hold || event.observed.length !== 1) return null;
        const { surah, ayah, word } = event.observed[0].word;
        const from = recitedFrom(index.words.findIndex((w) => w.surah === surah && w.ayah === ayah && w.word === word));
        if (!from) return null;
        // What stands in two places of the Quran tells neither: the next words will.
        // Nor may another place be nearly as like it, for some sounds are misheard.
        return nearest(from) < 3 ? null : from;
      };
      const search = (e) => {
        if (e) kept.push(e);
        const out = e ? tracker.push(trackerInput(e)) : tracker.end();
        const from = placeIn(out);
        if (!from) {
          // A minute is more than enough to know a place by.
          const now = kept.at(-1)?.posteriors?.startFrame ?? 0;
          while (kept.length > 1 && (kept[0].posteriors?.startFrame ?? now) < now - 1500) kept.shift();
          return emit(out);
        }
        const { surah, ayah, word } = index.words[from.word];
        const last = index.words.filter((w) => w.surah === surah && w.end > w.start).at(-1);
        passage = declare({ surah, fromAyah: ayah, toAyah: last.ayah });
        trackerOptions.mode = "memorization";
        trackerOptions.acquireMs = TRACKER_ACQUIRE_MS;
        trackerOptions.passage = checkerOptions.passage = passage;
        tracker = createTracker(index, trackerOptions);
        checker = createChecker(index, checkerOptions);
        // What was said before the recitation is no part of it, but for the basmala.
        const heard = kept.splice(0).filter((e) => ayah === 1 && word === 1 || !e.posteriors || e.posteriors.startFrame + e.posteriors.nFrames > from.frame - 25);
        return [...emit([{ type: "place", surah, ayah, word, to: last.ayah, timeMs: out.at(-1).timeMs }]), ...heard.flatMap(step)];
      };
      '''
# A search looks at what was heard every quarter of a second, not every second.
CELL = 'acquireMs: TRACKER_ACQUIRE_MS,'
SOONER = 'acquireMs: passage ? TRACKER_ACQUIRE_MS : 250,'
# The tables of the whole Quran are built with the engine, not while the reader waits.
INDEX = 'reference: loadReferenceIndex(r.value),'
READY = '''reference: ((index) => {
          gramLookup(index);
          lexicalWords(index).droppedSuffixes(0);
          parallelPaths(index);
          maddSites(index);
          formulaSlots(index);
          ayahOpenings(index);
          wordStartFn(index);
          return index;
        })(loadReferenceIndex(r.value)),'''
CHANGES = [
    (CELL, SOONER),
    (INDEX, READY),
    ('const tracker = createTracker(index, trackerOptions);', 'let tracker = createTracker(index, trackerOptions);'),
    ('const checker = createChecker(index, checkerOptions);', 'let checker = createChecker(index, checkerOptions);'),
    (CALL, 'return emit([...sounds(e), ...out, ...checker.push(e, out)]);'),
    (START, SOUNDS + PLACE + START + '\n        if (!passage) return search(e);'),
    (FINISH, FINISH + '\n        const found = passage ? [] : search(null);\n        if (!passage) return found;'),
    (END, 'return [...found, ...emit([...out, ...checker.end(out)])];'),
]


def patch(text):
    for old, new in CHANGES:
        assert text.count(old) == 1, old
        text = text.replace(old, new)
    return text


if __name__ == '__main__':
    if sys.argv[1] == '--verify':
        engines = list(Path(sys.argv[2]).rglob('tilawa-embedded.js'))
        if not engines or any(event not in e.read_bytes() for e in engines for event in (b'type: "sounds"', b'type: "place"')):
            sys.exit('The app does not carry the patched Tasmee engine.')
        print('PATCHED TASMEE ENGINE VERIFIED')
        sys.exit()
    raw = open(sys.argv[1], 'rb').read()
    if hashlib.sha256(raw).hexdigest() != ORIGINAL:
        sys.exit('Not the engine this patch was written for (2.4.0).')
    open(sys.argv[2], 'wb').write(patch(raw.decode('utf-8')).encode('utf-8'))
