"""Lets the Tilawa engine (MIT, 2.4.0) hand the app the sounds it heard.

The engine scores every sound in every 40 ms, but tells the app only its own
conclusions. This adds one event, `sounds`, that TasmeeJudge reads; nothing
else in the engine changes.

    python patch_engine.py <tilawa-embedded.js> <output>
    python patch_engine.py --verify <built app folder>
"""
import hashlib, sys
from pathlib import Path

ORIGINAL = '29f2fc940fa6114b18471bf2773885d682f600d2e86cfd83c7b3e11e47e536e1'
START = 'const step = (e) => {'
CALL = 'return emit([...out, ...checker.push(e, out)]);'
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


def patch(text):
    assert text.count(START) == 1 and text.count(CALL) == 1
    return text.replace(START, SOUNDS + START).replace(CALL, 'return emit([...sounds(e), ...out, ...checker.push(e, out)]);')


if __name__ == '__main__':
    if sys.argv[1] == '--verify':
        engines = list(Path(sys.argv[2]).rglob('tilawa-embedded.js'))
        if not engines or any(b'type: "sounds"' not in e.read_bytes() for e in engines):
            sys.exit('The app does not carry the patched Tasmee engine.')
        print('PATCHED TASMEE ENGINE VERIFIED')
        sys.exit()
    raw = open(sys.argv[1], 'rb').read()
    if hashlib.sha256(raw).hexdigest() != ORIGINAL:
        sys.exit('Not the engine this patch was written for (2.4.0).')
    open(sys.argv[2], 'wb').write(patch(raw.decode('utf-8')).encode('utf-8'))
