"""Lets the Tilawa engine (MIT, 2.4.0) hand the app the sounds it heard.

The engine scores every sound in every 40 ms, but tells the app only its own
conclusions. This adds one event, `sounds`, that TasmeeJudge reads.

A free session finds the place anywhere in the Quran, but judges less well than
one that knows its passage. Here it becomes such a session once the place is
certain: it tells it in one event, `place`, and hears again all that was
recited, so that no word is lost and the microphone stays open.

A quick reader is listened to more closely, see PACE.

A phone runs the engine without a compiler, so what would keep the reader
waiting there is laid out here once, or a little at a time.

    python patch_engine.py <tilawa-embedded.js> <output>
    python patch_engine.py --verify <built app folder>
"""
import hashlib, sys
from pathlib import Path

ORIGINAL = '29f2fc940fa6114b18471bf2773885d682f600d2e86cfd83c7b3e11e47e536e1'
START = 'const step = (e) => {'
FEED = 'const feed = (ready) => ready.flatMap(step);'
CALL = 'return emit([...out, ...checker.push(e, out)]);'
FINISH = 'const finish2 = () => {'
END = 'return emit([...out, ...checker.end(out)]);'
SOUNDS = '''let soundsSent = false;
      // One letter a number: 100 times the negative log probability, up to 9.99.
      const sounds = (e) => {
        const h = e.heads, p = e.posteriors;
        if (!passage || !h || !h.inter1 || h.vocab !== 38) return [];
        let text = "", top = "";
        for (let i = 0; i < h.nFrames * 38; i++) text += String.fromCharCode(256 + Math.max(0, Math.min(999, Math.round(h.inter1[i] * -100))));
        const event = { type: "sounds", start: h.startFrame, n: h.nFrames, frames: text };
        // The last layer's five likeliest sounds of the same moments, two letters each: which, and its chance in ten thousand.
        if (p && p.k === 5 && p.startFrame <= h.startFrame && p.startFrame + p.nFrames >= h.startFrame + h.nFrames) {
          for (let i = (h.startFrame - p.startFrame) * 5, end = i + h.nFrames * 5; i < end; i++) top += String.fromCharCode(256 + p.ids[i], 256 + Math.round(p.probs[i] * 1e4));
          event.top = top;
        }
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


PLACE = r'''// Where a word stands in the index, which holds them in the order of the Quran, and where the words of a surah begin and end.
      const wordAt = ({ surah, ayah, word }) => {
        let low = 0, high = index.words.length;
        while (low < high) {
          const middle = low + high >> 1, w = index.words[middle];
          if ((w.surah - surah || w.ayah - ayah || w.word - word) < 0) low = middle + 1;
          else high = middle;
        }
        return low;
      };
      const said = (at) => index.words[at].end > index.words[at].start;
      const firstOf = (surah, ayah = 1) => {
        let at = wordAt({ surah, ayah, word: 1 });
        while (!said(at)) at++;
        return at;
      };
      const lastOf = (surah) => {
        let at = wordAt({ surah: surah + 1, ayah: 0, word: 0 }) - 1;
        while (!said(at)) at--;
        return at;
      };
      // What is said before a recitation is like some ayahs: the reader seeks refuge in Allah, or opens with "Glory be to You, O Allah, and praise", and the basmala opens every surah but one, not Al-Fatihah alone.
      // Who ends may say "Allah the Almighty has spoken the truth".
      const CLOSING = "صaدaقaللAهuلعaظIم";
      const OPENING_PRAYER = "سuبحAنaكaللAهuممaوaبiحaمدiكaوaتaبAرaكaسمuكaوaتaعAلAجaددuكaوaلAءiلAهaغaيرuك";
      let opened = null;
      const openings = () => {
        if (opened) return opened;
        const basmala = index.phonemes.slice(0, index.words[firstOf(1, 2)].start), said = phrases.phrases.map(({ p }) => normalizePhonemesForReference(p, index));
        const surahs = Array.from({ length: 113 }, (_, i) => i + 2).filter((surah) => surah !== 9).map((surah) => {
          const { start } = index.words[firstOf(surah)];
          return basmala + index.phonemes.slice(start, start + 100);
        });
        return opened = { basmala, said: [...said, said[0] + basmala, OPENING_PRAYER, CLOSING], surahs };
      };
      // Where the last basmala [heard] begins and ends: its end is like the "Ha Mim" some surahs begin with.
      const basmalaIn = (heard) => {
        const { basmala } = openings();
        let row = Array.from({ length: basmala.length + 1 }, (_, j) => j), fewest = 3, after = 0;
        heard.forEach((p, i) => {
          const next = [0];
          for (let j = 1; j <= basmala.length; j++) next[j] = Math.min(row[j - 1] + (p.p === basmala[j - 1] ? 0 : 1), row[j] + 1, next[j - 1] + 1);
          row = next;
          const missed = row[basmala.length];
          if (missed <= fewest || missed <= 3 && i > after + 9) fewest = missed, after = i + 1;
        });
        return { begun: Math.max(0, after - basmala.length), after };
      };
      // The words up to [last] that were [heard], found by laying the sounds over the text backwards from there.
      const laidBack = (heard, last) => {
        const said = heard.slice(-600).reverse();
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
        // A few sounds of the ayah before are chance, unless there is no more of it, as at the beginning of Ya-Sin.
        const { surah, ayah } = index.words[at.word], next = wordAt({ surah, ayah: ayah + 1, word: 1 });
        const sounds = text.slice(0, at.length).filter((_, j) => index.words[wordOf[j]].ayah === ayah).length;
        if (next <= last && sounds < 6) {
          const all = index.words[next].start - index.words[firstOf(surah, ayah)].start;
          if (ayah > 1 ? sounds < all - 1 : all > 8) at.word = next;
        }
        return { ...at, last, text: text.slice(0, at.length).reverse().join("") };
      };
      // How many of the sounds [heard] are missed at [own], and at the likest place but there.
      const rivals = (heard, own) => {
        const text = index.phonemes;
        const votes = /* @__PURE__ */ new Map();
        const lookup = gramLookup(index);
        for (let i = 0; i + 4 <= heard.length; i++) {
          for (const at of lookup(heard.slice(i, i + 4)) ?? []) {
            const place = Math.round((at - i) / 6);
            votes.set(place, (votes.get(place) ?? 0) + 1);
          }
        }
        // The same stretch as who joins its ayahs reads it.
        const joined = (from, to) => {
          let read = "", at = from;
          for (let i = index.wordAt(from); i < index.words.length && index.words[i].end < to; i++) {
            const { start, end } = index.words[i], form = index.waslForms?.[i];
            if (!form || end <= from) continue;
            read += text.slice(at, Math.max(start, at)) + form;
            at = end;
          }
          return read + text.slice(at, to);
        };
        const missed = (start, least = 0, most = text.length) => {
          const from = Math.max(least, start - 8), to = Math.min(most, start + heard.length + 8), plain = text.slice(from, to), other = joined(from, to);
          return other === plain ? unlike(plain) : Math.min(unlike(plain), unlike(other));
        };
        const unlike = (there) => {
          let row = new Array(there.length + 1).fill(0);
          for (let i = 1; i <= heard.length; i++) {
            const next = [i];
            for (let j = 1; j <= there.length; j++) next[j] = Math.min(row[j - 1] + (heard[i - 1] === there[j - 1] ? 0 : 1), row[j] + 1, next[j - 1] + 1);
            row = next;
          }
          return Math.min(...row);
        };
        const others = [...votes].filter(([place]) => Math.abs(place * 6 - own) > heard.length / 2 + 12).sort((a, b) => b[1] - a[1]).slice(0, 16);
        return { unlike, here: missed(own), there: Math.min(...others.map(([place]) => missed(place * 6)), Infinity), within: (a, b) => Math.min(...[...votes].filter(([place]) => place * 6 > a - 12 && place * 6 < b).sort((a, b) => b[1] - a[1]).slice(0, 8).map(([place]) => missed(place * 6, a, b)), Infinity) };
      };
      // Looks for the place recited from anywhere in the Quran, by what [free] makes of the sounds.
      const seeker = (free, kept = []) => {
        const recitedFrom = (last) => laidBack(kept.flatMap((e) => e.phonemes).filter((p) => p.p !== "|"), last);
        const soundsFrom = (frame) => kept.flatMap((e) => e.phonemes).filter((p) => p.p !== "|" && p.start >= frame);
        // How many sounds more the likest other place misses, of those heard.
        const nearest = (from) => {
          const heard = soundsFrom(from.frame).slice(-120).map((p) => p.p).join("");
          const { here, there, unlike } = rivals(heard, index.phonemes.indexOf(from.text) + from.text.length - heard.length);
          // Little was heard, and not all of it fits.
          if (heard.length < 16 && here > 0) return 0;
          const { surah, ayah } = index.words[from.word], { said, surahs } = openings();
          return Math.min(there, ...said.map(unlike), ...surah === 1 && ayah === 1 ? surahs.map((opening) => unlike(opening.slice(0, heard.length + 8))) : []) - here;
        };
        const placeIn = (events) => {
          const event = events.filter((e) => e.type === "position").at(-1);
          if (!event || event.state !== "locked" || event.hold || event.observed.length !== 1) return null;
          const from = recitedFrom(wordAt(event.observed[0].word));
          if (!from) return null;
          // What stands in two places of the Quran tells neither: the next words will.
          // Nor may another place be nearly as like it, for some sounds are misheard.
          return nearest(from) < 3 ? null : from;
        };
        const push = (e, begins) => {
          if (e) kept.push(e);
          // A minute is more than enough to know a place by.
          const now = kept.at(-1)?.posteriors?.startFrame ?? 0;
          while (kept.length > 1 && (kept[0].posteriors?.startFrame ?? now) < now - 1500) kept.shift();
          const out = e ? free.push(trackerInput(e)) : free.end();
          const from = begins?.(soundsFrom(0)) ?? placeIn(out);
          return { out, from, kept };
        };
        return push;
      };
      // What was recited before its place was known. It is gone through a little with every sound that comes: the place is told at once, and nothing said meanwhile has to wait long.
      let waiting = [];
      const catchUp = (most) => {
        const out = [];
        while (waiting.length && most-- > 0) out.push(...follow(waiting.shift()));
        return out;
      };
      // From here on the session knows its passage: from the place found to the end of the surah. [heard] is what was recited of it. It comes [instead] of the one before where only a few words of that were read, taken for a recitation.
      const settleAt = (from, heard, timeMs, more = { instead: false }) => {
        const { surah, ayah, word } = index.words[from.word], to = index.words[lastOf(surah)].ayah;
        passage = declare({ surah, fromAyah: ayah, toAyah: to });
        trackerOptions.mode = "memorization";
        trackerOptions.acquireMs = TRACKER_ACQUIRE_MS;
        trackerOptions.passage = checkerOptions.passage = passage;
        tracker = createTracker(index, trackerOptions);
        checker = createChecker(index, checkerOptions);
        soundsSent = false;
        unsure = { at: from.word, read: 0 };
        beyond = edge = null;
        // He is in the midst of it.
        reached = from.word;
        aside.other = true;
        aside.end = Infinity;
        const fromMs = (heard.find((e) => e.posteriors)?.posteriors.startFrame ?? 0) * 40;
        waiting = [...heard, ...waiting];
        return emit([{ type: "place", surah, ayah, word, to, fromMs, timeMs, ...more }]);
      };
      // Of all that was kept, what was recited from a surah's first word on: after the last sound before it, be it of the basmala or of anything else.
      const since = (kept, sounds, k) => {
        const begun = Math.max(sounds[k].start - 10, k ? sounds[k - 1].end + 1 : 0);
        return kept.filter((e) => !e.posteriors || e.posteriors.startFrame + e.posteriors.nFrames > begun);
      };
      // Who recites seeks refuge in Allah too, before he begins and after a rest, and says the basmala first. Ayahs have words of both, "Say: I seek refuge" above all. So what is said after a rest is told only once it is no more like these than like what he is to recite, and where they were said to the end silence is told instead.
      const aside = { kept: [], heard: [], first: 0, end: -99, other: false, over: null, next: false };
      // The last word followed: none until he has begun.
      let reached = -1;
      // The fewest sounds of [heard] missed when all of them are laid under the start of [text], or [anywhere] in it, and the sound at which [text] was said to its end.
      const laid = (heard, text, anywhere = false) => {
        let row = Array.from({ length: text.length + 1 }, (_, j) => anywhere ? 0 : j), missed = Math.floor(text.length / 4) + 1, whole = 0;
        heard.forEach((p, i) => {
          const next = [i + 1];
          for (let j = 1; j <= text.length; j++) next[j] = Math.min(row[j - 1] + (p.p === text[j - 1] ? 0 : 1), row[j] + 1, next[j - 1] + 1);
          row = next;
          if (row[text.length] < missed && row[text.length] === Math.min(...row)) missed = row[text.length], whole = i + 1;
        });
        return { like: Math.min(...row), whole };
      };
      // How unlike it is to what he is to recite: the first words chosen, or those after the last one followed, a few of which he may say again.
      const unlikeOwn = (heard) => {
        const more = heard.length + 8, { start } = index.words[wordAt(passage.from)];
        if (reached < 0) return laid(heard, index.phonemes.slice(start, start + more)).like;
        return laid(heard, index.phonemes.slice(index.words[Math.max(0, reached - 4)].start, index.words[reached].end + more), true).like;
      };
      // The same moments as [e], silent from the frame [first] until the frame [last].
      const hushed = (e, last, first = -Infinity) => {
        const silent = (frame) => frame >= first && frame <= last;
        if ((e.posteriors ?? e.heads)?.startFrame > last) return e;
        const quiet = { ...e, phonemes: e.phonemes.filter((p) => !silent(p.start)) }, { posteriors: p, heads: h } = e;
        if (p) {
          const ids = Array.from(p.ids), probs = Array.from(p.probs);
          for (let t = 0; t < p.nFrames; t++) if (silent(p.startFrame + t)) for (let i = 0; i < p.k; i++) {
            const at = t * p.k + i;
            if (i && ids[at] === 0) ids[at] = p.ids[t * p.k];
            probs[at] = i ? 0 : 1;
            if (!i) ids[at] = 0;
          }
          quiet.posteriors = { ...p, ids, probs };
        }
        if (h?.inter1) quiet.heads = { ...h, inter1: Array.from(h.inter1, (v, i) => !silent(h.startFrame + Math.floor(i / h.vocab)) ? v : i % h.vocab ? -9.99 : 0) };
        return quiet;
      };
      // A moment as it was and as it is told, once [text] was said from the frame [first] until the frame [last]. The basmala may open another surah: who has begun is followed by what he really said, though the places told by it are none.
      const without = (text, [e, quiet], last, first) => {
        const silent = hushed(quiet, last, first);
        return [text === openings().basmala ? e : e === quiet ? silent : hushed(e, last, first), silent];
      };
      const listen = (e) => {
        const { heard, end: before } = aside, said = e.phonemes.filter((p) => p.p !== "|"), end = said.length ? said.at(-1).end : before;
        let cell = [e, e];
        // The last vowel of what was said to the end sounds where the next word is joined to it.
        const joined = (p, after) => !!p && /^[aiu]$/.test(p.p) && p.start - after < 8;
        if (aside.over && said.length) {
          if (joined(said[0], before)) cell = without(aside.over, cell, said.shift().start);
          aside.over = null;
        }
        // What began with anything else is none, until after a rest.
        if (aside.other && said.length && said[0].start - before > 7 && (reached >= 0 || unlikeOwn(heard) > heard.length / 4)) {
          aside.other = false;
          heard.length = 0;
        }
        aside.end = end;
        if (aside.other || !heard.length && !said.length) {
          const out = tell([cell]);
          // The first sounds tell whether he has begun.
          if (reached < 0 && heard.length < 40) heard.push(...said);
          if (reached < 0 && heard.length > 4 && unlikeOwn(heard) <= heard.length / 4) reached = wordAt(passage.from);
          return out;
        }
        // The last word before the rest may sound on into the same moments.
        if (!heard.length) aside.first = reached < 0 ? -Infinity : (before + said[0].start) / 2;
        aside.kept.push(cell);
        heard.push(...said);
        while (heard.length) {
          const { basmala, said: [refuge] } = openings();
          // Al-Fatihah begins with the basmala itself. Their very first sound is easily missed.
          const texts = [refuge, refuge.replace("مi", "سaمIعiلعaلIمiمi"), ...index.words[wordAt(passage.from)].start ? [basmala] : []];
          const fits = texts.flatMap((text) => [text, text.slice(1)].map((t) => ({ ...laid(heard, t), text }))), { whole, text } = fits.reduce((a, b) => b.whole > a.whole ? b : a);
          if (whole) {
            const { start, end } = heard.splice(0, whole).at(-1), vowel = joined(heard[0], end), last = vowel ? heard.shift().start : start;
            if (!heard.length && !vowel) aside.over = text;
            aside.next = true;
            aside.kept = aside.kept.map((cell) => without(text, cell, last, aside.first));
            // What came before it is no part of the recitation.
            if (reached < 0) {
              tracker = createTracker(index, trackerOptions);
              checker = createChecker(index, checkerOptions);
            }
            continue;
          }
          const n = heard.length, like = Math.min(...fits.map((f) => f.like)), own = unlikeOwn(heard);
          // The basmala is likely to follow the first of them.
          if (like <= 1 + n / 4 && (like < own || n < 4 && e.phonemes.length && (like === own || aside.next))) return e.phonemes.length ? emit([{ type: "opening" }]) : [];
          aside.other = true;
          aside.next = false;
          break;
        }
        return tell(aside.kept.splice(0));
      };
      // Each moment as it was, and as it is told.
      const tell = (cells) => cells.flatMap(([e, quiet]) => {
        if (!waiting.length) return follow(e, quiet);
        waiting.push(e);
        return [];
      });
      let seek = passage ? null : seeker(tracker);
      const search = (e) => {
        const { out, from, kept } = seek(e);
        if (!from) return emit(out);
        const { ayah, word } = index.words[from.word], sounds = kept.flatMap((e) => e.phonemes).filter((p) => p.p !== "|");
        seek = null;
        // What was said before the recitation is no part of it.
        const heard = ayah === 1 && word === 1 ? since(kept, sounds, sounds.findIndex((p) => p.start >= from.frame)) : kept.filter((e) => !e.posteriors || e.posteriors.startFrame + e.posteriors.nFrames > from.frame - 25);
        return settleAt(from, heard, out.at(-1).timeMs);
      };
      // Once the last words of a surah are read, the reader may go on to another. From there on the place is looked for again, beside the passage: read again, that is what is followed.
      let beyond = null, edge = null;
      // The next surah can begin with words of this one, as Al Imran does after Al-Baqarah. Once the last words are read, the reader is shown to have gone back only where what is heard is more like the words there than like anything that may be recited next.
      const shown = (e, out) => {
        if (!edge?.ended) return out;
        edge.since.push(...e.phonemes.filter((p) => p.p !== "|"));
        edge.since.splice(0, edge.since.length - 120);
        return out.map((v) => {
          if (v.type !== "position" || v.state !== "locked") return v;
          const at = wordAt(v.observed[0].word);
          if (at > edge.last - 3) {
            edge.since = [];
            edge.back = false;
            return v;
          }
          edge.back ||= wentBack(at);
          return edge.back ? v : { ...v, state: "ambiguous" };
        });
      };
      const wentBack = (at) => {
        const from = laidBack(edge.since, at);
        if (!from) return false;
        const heard = edge.since.filter((p) => p.start >= from.frame).map((p) => p.p), n = heard.length, text = index.phonemes, { end } = index.words[at];
        // Whether [there] can be laid under what was heard with at most [most] sounds missed.
        const fits = (there, most) => {
          let row = new Array(there.length + 1).fill(0);
          for (const p of heard) {
            const next = [row[0] + 1];
            for (let j = 1; j <= there.length; j++) next[j] = Math.min(row[j - 1] + (p === there[j - 1] ? 0 : 1), row[j] + 1, next[j - 1] + 1);
            row = next;
            if (Math.min(...row) > most) return false;
          }
          return true;
        };
        let here = 0;
        while (here <= n / 4 && !fits(text.slice(Math.max(0, end - n - 12), end + 8), here)) here++;
        if (here > n / 4) return false;
        const { said } = openings(), after = (first) => text.slice(index.words[first].start, index.words[first].start + n + 8);
        // Any other surah may follow, but not one that begins with as many words of this one.
        const next = n < 16 ? Array.from({ length: 114 }, (_, i) => firstOf(i + 1)).filter((first) => first !== edge.first) : edge.beside;
        return ![...said, ...next.map(after)].some((there) => fits(there, here + 1));
      };
      // A place found is not certain at once: words of the Quran are in what people say before they recite, too. Until a good part of it was read there, the reader may turn out to be elsewhere, and is looked for in what was [recent]ly said. The passage they chose themselves is never doubted.
      let unsure = null;
      const goneOn = (e, out) => {
        const words = index.words, { surah } = passage.to;
        edge ??= { first: firstOf(surah), last: lastOf(surah), beside: [surah + 1, surah - 1].filter((n) => n > 1 && n <= 114).map((n) => firstOf(n)), since: [], back: false, recent: [], lately: [], at: -1, astray: 0 };
        const { first, last, recent } = edge;
        if (words[last].ayah !== passage.to.ayah) return [];
        const event = out.filter((v) => v.type === "position").at(-1), locked = event?.state === "locked" ? event.observed.map((o) => wordAt(o.word)) : [], inside = locked.filter((at) => at >= first && at <= last);
        // The words it is laid under may be the last ones without being those that were said.
        edge.ended ||= inside.some((at) => at > last - 3) && event.observed[0].cost <= .4;
        if (e) recent.push(e);
        while (recent.length > (edge.ended && !unsure ? 0 : 400)) recent.shift();
        // How many sounds came since the reader last went on by a word or a few.
        const said = e ? e.phonemes.filter((p) => p.p !== "|") : [], lately = edge.lately = [...edge.lately, ...said].slice(-200);
        edge.astray += said.length;
        for (const at of inside.slice(0, 1)) {
          if (edge.at >= 0 && at > edge.at && at < edge.at + 9) edge.astray = 0;
          edge.at = at;
        }
        if (unsure) {
          for (const at of inside.slice(0, 1)) {
            if (at > unsure.at && at < unsure.at + 9) unsure.read += words[at].end - words[unsure.at].end;
            unsure.at = at;
          }
          if (unsure.read >= 120) {
            unsure = null;
            if (!edge.ended) beyond = null;
          }
        }
        // When the reader left this surah for what he says from [frame] on: at the basmala, if he said it first.
        const leftAt = (frame) => {
          const before = lately.filter((p) => p.start < frame).slice(-40), { begun, after } = basmalaIn(before);
          return (after && before.length - after < 6 ? before[begun].start : frame) * 40;
        };
        // How many sounds more the surah just read misses than that place.
        const better = ({ here, within }) => within(words[first].start, words[last].end) - here;
        // The surahs beside it are the likeliest: a few sounds of their start are enough, where those are not of this one too.
        const begins = (sounds) => {
          if (!e?.phonemes.length) return null;
          // Two surahs can begin with the same ayahs. While the end was not read, the ones after them tell.
          const long = edge.ended ? 60 : 130, all = sounds.slice(-long - 30), heard = all.slice(basmalaIn(all).after);
          for (const first of edge.beside) {
            const { start } = words[first], want = index.phonemes.slice(start, start + long), n = want.length;
            // For every length of the start: the fewest sounds missed, and the last place in what was said it can begin.
            let cost = Int16Array.from({ length: n + 1 }, (_, j) => j), from = new Int16Array(n + 1);
            heard.forEach((p, i) => {
              const costs = new Int16Array(n + 1), froms = new Int16Array(n + 1);
              froms[0] = i + 1;
              for (let j = 1; j <= n; j++) {
                costs[j] = cost[j - 1] + (p.p === want[j - 1] ? 0 : 1);
                froms[j] = from[j - 1];
                if (cost[j] + 1 < costs[j] || cost[j] + 1 === costs[j] && from[j] > froms[j]) costs[j] = cost[j] + 1, froms[j] = from[j];
                if (costs[j - 1] + 1 < costs[j] || costs[j - 1] + 1 === costs[j] && froms[j - 1] > froms[j]) costs[j] = costs[j - 1] + 1, froms[j] = froms[j - 1];
              }
              cost = costs;
              from = froms;
            });
            let best = 0;
            for (let j = 8; j <= n; j++) if (cost[j] <= j / 8 && (!best || j - cost[j] * 3 > best - cost[best] * 3)) best = j;
            if (!best) continue;
            const begun = heard.slice(from[best]), rival = rivals(begun.map((p) => p.p).join(""), start);
            const lead = begun.length < 16 ? 2 : begun.length < 24 ? 1 : 0;
            if (!edge.ended && (begun.length < 24 || better(rival) < Math.max(8, begun.length / 5))) continue;
            if (better(rival) >= 2 && rival.there - rival.here >= lead) return { word: first, frame: begun[0].start, last: first, beside: true };
          }
          return null;
        };
        // The end may be forgotten too. Then more of the next surah tells, and none of it may be like this one.
        if (!edge.ended && edge.at >= 0 && edge.astray >= 12) {
          const from = begins(lately);
          if (from) {
            const sounds = recent.flatMap((e) => e.phonemes).filter((p) => p.p !== "|");
            return settleAt(from, since(recent, sounds, sounds.findIndex((p) => p.start >= from.frame)), sounds.at(-1).end * 40, { instead: false, leftMs: leftAt(from.frame) });
          }
        }
        if (!beyond) {
          const elsewhere = unsure && event && (event.state === "lost" || locked.length > inside.length);
          if (!e || !elsewhere && !(edge.ended && inside.some((at) => at > last - 3))) return [];
          beyond = seeker(createTracker(index, { mode: "free", phrases, acquireMs: 250, refinements: policy.refinements }), edge.ended ? [] : recent.slice(0, -1));
        }
        const { from, kept } = beyond(e, edge.ended ? begins : null);
        if (!from) return [];
        const word = words[from.word];
        if (word.surah === surah) {
          // Gone back in the same surah, to its last words again.
          if (from.last <= last - 3) beyond = null;
          return [];
        }
        const sounds = kept.flatMap((e) => e.phonemes).filter((p) => p.p !== "|");
        let k = sounds.findIndex((p) => p.start >= from.frame);
        if (!from.beside) {
          const heard = sounds.slice(k).slice(-120).map((p) => p.p).join(""), rival = rivals(heard, word.start);
          // Words of the Quran are in supplications too. Who recites begins with an ayah, or goes on long.
          const opening = firstOf(word.surah), opens = from.word < opening + 4;
          if (heard.length < (opens || word.word === 1 ? 16 : 60) || rival.here > heard.length / 6 || better(rival) < Math.max(4, heard.length / 5)) return [];
          // The first words of a surah, or of an ayah, may have been unclear.
          if (opens || word.word <= 3) {
            const begin = opens ? opening : from.word - word.word + 1;
            k = Math.max(0, k - (word.start - words[begin].start));
            from.word = begin;
          }
        }
        return settleAt(from, since(kept, sounds, k), sounds.at(-1).end * 40, { instead: !!unsure && !edge.ended && unsure.read < 40 && !edge.beside.includes(from.word), leftMs: leftAt(sounds[k].start) });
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
OPENINGS = 'const contestLimit = (fits, grow, cost, text, floor) => {'
LAID = '''// Lays the opening of every ayah against the sounds heard, one sound at a time, and only for as long as it costs less than [bar]. What was laid is kept, for to lay them all anew at every sound took a phone up to twenty seconds. Those under [bar] are the same.
    const openingsUnder = (fits, text, bar) => {
      // While little is misheard few come near, and they are found at once.
      if (bar <= 20 && !fits.laid) return fitBounds(index.phonemes, ayahOpenings(index), reachEnd, text, bar);
      const { codeOf, codes, grows, drops } = soundCosts(index), starts = ayahOpenings(index), N = starts.length, FAR = 9999, wide = FIT_REACH + 1;
      const { cols, lows, cuts, heard, froms, tops } = fits.laid ??= { cols: new Int16Array(N * wide), lows: new Int16Array(N).fill(FAR), cuts: new Int16Array(N), heard: new Uint8Array(N), froms: new Uint8Array(N), tops: new Uint8Array(N) };
      const said = Array.from(text, (p) => codeOf.get(p)), n = said.length, cut = Math.ceil(bar * 1.5) + 20, out = [];
      for (let s = 0; s < N; s++) {
        if (lows[s] >= bar && (lows[s] < FAR || cuts[s] >= bar)) continue;
        // What costs [cuts] or more was left out: too little for this [bar].
        if (cuts[s] < bar) {
          lows[s] = heard[s] = froms[s] = tops[s] = cols[s * wide] = 0;
          cuts[s] = cut;
        }
        const first = starts[s] - 1, length = reachEnd(starts[s]) - starts[s], base = s * wide, most = cuts[s];
        while (heard[s] < n && lows[s] < bar) {
          const { code: p, plain, subs } = said[heard[s]++], top = tops[s];
          let i = froms[s], low = FAR, from = -1, last = 0, before = FAR, left = FAR;
          for (; i <= length; i++) {
            const up = i <= top ? cols[base + i] : FAR, at = first + i;
            let v = up + (grows[at] === p || i < length && grows[at + 1] === p ? LENGTH_CHANGE : plain);
            if (i) {
              const d = before + subs[codes[at]], g = left + drops[at];
              if (d < v) v = d;
              if (g < v) v = g;
            }
            before = up;
            if (v >= most) {
              if (i > top) break;
              v = FAR;
            } else {
              if (from < 0) from = i;
              last = i;
              if (v < low) low = v;
            }
            cols[base + i] = left = v;
          }
          lows[s] = low;
          tops[s] = last;
          froms[s] = Math.max(from, 0);
        }
        if (lows[s] < bar) out.push({ start: starts[s], bound: lows[s] });
      }
      return out.sort((x, y) => x.bound - y.bound);
    };
    '''
COSTS = 'function alignSubstring(ref, lo, hi, obs, isStart, options = {}) {'
SOUND = '''// What each sound of the Quran costs to leave out, and which sound said once more beside it only lengthens it.
  var soundCostsOf = /* @__PURE__ */ new WeakMap();
  function soundCosts(index) {
    let have = soundCostsOf.get(index);
    if (have) return have;
    const ref = index.phonemes, all = [...new Set(ref)], codeOf = /* @__PURE__ */ new Map(), codes = new Uint8Array(ref.length), grows = new Uint8Array(ref.length), drops = new Uint8Array(ref.length);
    for (const p of new Set([...index.tokens, ...all])) codeOf.set(p, { code: codeOf.size + 1, plain: indelCost(p, false), subs: null });
    for (const [p, c] of codeOf) {
      c.subs = new Uint8Array(codeOf.size + 1);
      for (const [r, { code }] of codeOf) c.subs[code] = subCost(r, p);
    }
    const plain = {}, single = {};
    for (const p of all) plain[p] = indelCost(p, false), single[p] = isLengthening(p, 2) ? codeOf.get(p).code : 0;
    for (let i = 0; i < ref.length; i++) {
      const p = ref[i], code = codes[i] = codeOf.get(p).code;
      if (ref[i - 1] === p || ref[i + 1] === p) {
        const run = runAt(ref, i);
        drops[i] = indelCost(p, isLengthening(p, run));
        grows[i] = isLengthening(p, run + 1) ? code : 0;
      } else {
        drops[i] = plain[p];
        grows[i] = single[p];
      }
    }
    soundCostsOf.set(index, have = { codeOf, codes, grows, drops });
    return have;
  }
  '''
CELLS = '''          out.push(cut(n < 0 ? held.length : n, n < 0 ? end : held[n].start, end));
        }
        return out;
      },
      rest() {'''
SILENCE = '''          out.push(cut(n < 0 ? held.length : n, n < 0 ? end : held[n].start, end));
        }
        // Silence is told too, every eight seconds: the app knows then that it hears, and a long rest is not kept until its end.
        const until = post && !held.length ? post.startFrame + post.ids.length / post.k : 0;
        if (post && until - post.startFrame >= 250) out.push(cut(0, Math.min(until - 50, decoded ?? until)));
        return out;
      },
      rest() {'''
NEAR = 'for (const { start } of fitBounds(index.phonemes, ayahOpenings(index), reachEnd, text, bar)) if (inPlay(start, sharedWith(start))) return fewest;'
AHEAD = 'for (const { start } of fitBounds(index.phonemes, ayahOpenings(index), reachEnd, text, bar)) if (ahead(start)) return start;'
# A quick reader says more sounds than the model can tell apart, one or none in 40 ms, and whole words are lost.
# It listens closer to him: moments nearer together, the same sound as if it were said slower. Who reads at an
# ordinary pace is heard as before. Frames then stand for less time, so times are told by the clock of the voice.
HOPS = 'for (; off + WIN <= buf.length; off += HOP) {'
KEPT = 'this.pending = buf.slice(off);'
RATE = 'if (id !== prev) carried = false;'
TOLD = 'outFrames += n;'
READS = 'get frames() {'
EMIT = '''const emit = (events) => {
        for (const e of events)'''
PACE = [
    ('pending = new Float32Array(0);\n    re = ', '''pending = new Float32Array(0);
    /** From one frame to the next, in samples, and since when: [frame, its first sample, step]. */
    hop = HOP;
    steps = [[0, 0, HOP]];
    made = 0;
    at = 0;
    pace(hop) {
      if (hop === this.hop) return;
      this.hop = hop;
      if (this.steps.at(-1)[0] === this.made) this.steps.pop();
      this.steps.push([this.made, this.at, hop]);
    }
    re = '''),
    (HOPS, HOPS.replace('HOP)', 'this.hop)')),
    (KEPT, KEPT + '''
      this.made += out.length;
      this.at += off;'''),
    (RATE, '''quiet = id ? 0 : quiet + 1;
        if (quiet <= 8) {
          said = said * 0.99 + (id !== 0 && id !== prev ? 1 : 0);
          took = took * 0.99 + fbank.hop / HOP;
          spoken++;
        }
        ''' + RATE),
    (TOLD, TOLD + '''
      if (options.pace && spoken >= 25) {
        const quick = Math.min(1, Math.max(0, (said / took - QUICK) / (QUICKEST - QUICK)));
        const hop = 8 * Math.round((HOP - (HOP - CLOSEST) * quick) / 8);
        if (Math.abs(hop - fbank.hop) > 8 || hop === HOP) fbank.pace(hop);
      }'''),
    ('const snr = new SnrEstimator();', '''const snr = new SnrEstimator();
    // The sounds of the last four seconds or so of speech, and how long they took in moments of 40 ms.
    let said = 0, took = 0, spoken = 0, quiet = 0;'''),
    (READS, '''/** The time of the voice at [ms] of the frames. */
      clock(ms) {
        const frame = ms / 10;
        let step = fbank.steps[0];
        for (const s of fbank.steps) if (s[0] <= frame) step = s;
        return Math.round((step[1] + (frame - step[0]) * step[2]) * 1e3 / SAMPLE_RATE);
      },
      ''' + READS),
    ('var HOP = 160;', '''var HOP = 160;
  // From so many sounds in 40 ms on a reader is a quick one, others are heard as ever. The step between
  // frames shortens little by little, down to CLOSEST for the quickest: jumps in it cost right words.
  var QUICK = 0.62, QUICKEST = 0.78, CLOSEST = 104;'''),
    ('createListener(model, { posteriors: true, ...options.listener })', 'createListener(model, { posteriors: true, pace: true, ...options.listener })'),
    (EMIT, '''const emit = (told) => {
        const events = told.map((e) => typeof e.timeMs !== "number" ? e : { ...e, timeMs: listener.clock(e.timeMs), ...typeof e.fromMs === "number" && { fromMs: listener.clock(e.fromMs) } });
        for (const e of events)'''),
]
CHANGES = [
    *PACE,
    (COSTS, SOUND + COSTS),
    (OPENINGS, LAID + OPENINGS),
    (NEAR, '''// Nothing shares fewer words than none, and who did so before is likely to do so still.
      if (fits.stranger >= 0 && (inPlay(fits.stranger, 0), fewest === 0)) return 0;
      for (const { start } of openingsUnder(fits, text, bar)) {
        if (inPlay(start, sharedWith(start))) return fewest;
        if (fewest === 0) return fits.stranger = start, 0;
      }'''),
    (AHEAD, AHEAD.replace('fitBounds(index.phonemes, ayahOpenings(index), reachEnd, text, bar)', 'openingsUnder(fits, text, bar)')),
    (CELL, SOONER),
    # Most of the 64 places a search tries share a few sounds by chance, and to try them all is most of its work.
    ('if (bins.length >= maxCandidates) break;', 'if (bins.length >= maxCandidates || !passage && c.votes * 4 < windowed[0].votes) break;'),
    (CELLS, SILENCE),
    (INDEX, READY),
    ('const tracker = createTracker(index, trackerOptions);', 'let tracker = createTracker(index, trackerOptions);'),
    ('const checker = createChecker(index, checkerOptions);', 'let checker = createChecker(index, checkerOptions);'),
    (CALL, '''// Where the basmala was followed to is no place of his.
        const places = shown(e, out).map((v) => heard === quiet || v.type !== "position" || v.state !== "locked" ? v : { ...v, state: "ambiguous" });
        const place = places.filter((v) => v.type === "position" && v.state === "locked" && !v.hold).at(-1);
        if (place) reached = wordAt(place.observed[0].word);
        const told = emit([...sounds(quiet), ...places, ...checker.push(heard, out)]);
        return [...told, ...goneOn(e, out)];'''),
    (FEED, 'const feed = (ready) => [...catchUp(16), ...ready.flatMap(step)];'),
    (START, SOUNDS + PLACE + '''const step = (e) => {
        if (!passage) return search(e);
        if (!waiting.length) return listen(e);
        waiting.push(e);
        return [];
      };
      const follow = (e, quiet = e) => {'''),
    ('const out = tracker.push(trackerInput(e));', 'const heard = reached < 0 ? quiet : e, out = tracker.push(trackerInput(heard));'),
    (FINISH, FINISH + '''
        const found = passage ? [] : search(null);
        if (!passage) return found;
        found.push(...catchUp(Infinity));
        // Who only began to seek refuge has recited nothing.
        found.push(...tell(aside.kept.splice(0).map(([e, quiet]) => reached < 0 ? [e, hushed(e, Infinity)] : [e, quiet])), ...catchUp(Infinity));
        if (beyond) found.push(...goneOn(null, []), ...catchUp(Infinity));'''),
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
        if not engines or any(event not in e.read_bytes() for e in engines for event in (b'type: "sounds"', b'type: "place"', b'CLOSEST = ')):
            sys.exit('The app does not carry the patched Tasmee engine.')
        print('PATCHED TASMEE ENGINE VERIFIED')
        sys.exit()
    raw = open(sys.argv[1], 'rb').read()
    if hashlib.sha256(raw).hexdigest() != ORIGINAL:
        sys.exit('Not the engine this patch was written for (2.4.0).')
    open(sys.argv[2], 'wb').write(patch(raw.decode('utf-8')).encode('utf-8'))
