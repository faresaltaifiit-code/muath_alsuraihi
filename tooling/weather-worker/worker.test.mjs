import assert from 'node:assert/strict';
import test from 'node:test';
import { places } from './places.js';
import worker, { report, skyFrom, skyOf, windFrom, windOf } from './worker.js';

const calm = { weather_code: 0, cloud_cover: 5, precipitation: 0, wind_speed_10m: 5 };
const answer = (rows) => ({ ok: true, json: async () => rows.map((current) => ({ current })) });
const source = (current, dust, asked = [], airports = []) => async (url) => {
  if (url.includes('aviationweather')) return { ok: true, json: async () => airports };
  asked.push(url);
  const count = new URL(url).searchParams.get('latitude').split(',').length;
  return answer(Array(count).fill(url.includes('air-quality') ? { dust } : current));
};

test('the sky of each weather', () => {
  assert.equal(skyOf(calm, 0, 100), 0);
  assert.equal(skyOf({ ...calm, cloud_cover: 80, weather_code: 3 }, 0, 100), 1);
  assert.equal(skyOf({ ...calm, weather_code: 45 }, 0, 100), 1);
  assert.equal(skyOf({ ...calm, weather_code: 61, precipitation: .4 }, 0, 100), 2);
  assert.equal(skyOf({ ...calm, weather_code: 51, precipitation: 0 }, 0, 100), 0);
  assert.equal(skyOf({ ...calm, weather_code: 95 }, 9000, 100), 3);
  assert.equal(skyOf({ ...calm, wind_speed_10m: 30 }, 1400, 100), 4);
  assert.equal(skyOf(calm, 1400, 100), 0);
  assert.equal(skyOf({ ...calm, wind_speed_10m: 30 }, 1400, 2000), 0);
  assert.equal(skyOf(undefined, 0, 0), 0);
});

test('what an airport reports', () => {
  const sky = (words, now = calm) => skyFrom(`METAR OEJN 020900Z ${words} 31/18 Q1013 NOSIG`, now);
  assert.equal(sky('15008KT 9999 BKN040'), 1);
  assert.equal(sky('15008KT 9999 SCT040'), 0);
  assert.equal(sky('15008KT CAVOK'), 0);
  assert.equal(sky('15008KT 9999 FEW030CB OVC100'), 1);
  assert.equal(sky('15008KT 4000 -RA BKN030'), 2);
  assert.equal(sky('15008KT 2000 +TSRA BKN030CB'), 3);
  assert.equal(sky('15008KT 9999 VCTS SCT030CB'), 0);
  assert.equal(sky('27030G45KT 2000 BLDU NSC'), 4);
  assert.equal(sky('27030G45KT 0500 SS VV001'), 4);
  assert.equal(sky('27020KT 8000 BLDU NSC'), 0);
  assert.equal(sky('00000KT 0300 FG VV001'), 1);
  assert.equal(sky('00000KT 5000 HZ NSC'), 0);
  // It does not tell of high clouds, and the other source does.
  assert.equal(sky('15008KT CAVOK', { ...calm, cloud_cover: 90, cloud_cover_high: 90 }), 1);
  assert.equal(sky('15008KT CAVOK', { ...calm, cloud_cover: 90, cloud_cover_high: 10 }), 0);
  // What is only expected is not there yet.
  assert.equal(skyFrom('METAR OEJN 020900Z 15008KT 9999 FEW040 31/18 Q1013 TEMPO 3000 TSRA BKN030', calm), 0);
  assert.equal(skyFrom('METAR OEJN 020900Z 15008KT 9999 31/18 Q1013', calm), null);
});

test('the wind of an airport, and of the other source where there is none', async () => {
  assert.deepEqual([0, 11.9, 12, 19.9, 20, 90].map(windOf), [0, 0, 1, 1, 2, 2]);
  assert.equal(Math.round(windFrom('METAR OEJN 021100Z 20012KT 9999 SCT040')), 22);
  assert.equal(Math.round(windFrom('METAR OEJN 021100Z VRB03G15KT CAVOK')), 6);
  assert.equal(windFrom('METAR X 021100Z 20010MPS CAVOK'), 36);
  assert.equal(windFrom('METAR OEJN 021100Z /////KT CAVOK'), null);
  const at = 100000, row = { lat: 21.68, lon: 39.16, obsTime: at, rawOb: 'METAR OEJN 1 20012KT CAVOK' };
  const made = await report(null, at, source({ ...calm, wind_speed_10m: 13 }, 0, [], [row]));
  assert.equal(made.wind.length, places.length);
  made.places.forEach((place, i) => assert.equal(made.wind[i], place[0] === 21.5 ? 2 : 1));
  assert.ok(made.places.every((place) => place.length === 3));
});

test('a city takes the sky of a near airport, if it is new', async () => {
  const at = 100000, row = { lat: 21.68, lon: 39.16, obsTime: at - 600, rawOb: 'METAR OEJN 1 15008KT 9999 BKN040 31/18' };
  const of = async (rows) => (await report(null, at, source(calm, 0, [], rows))).places
    .filter((place) => place[2] === 1).map((place) => place.slice(0, 2));
  assert.deepEqual(await of([row]), [[21.5, 39.17]]);
  assert.deepEqual(await of([{ ...row, obsTime: at - 7200 }]), []);
  assert.deepEqual(await of([]), []);
  const good = source(calm, 0);
  const broken = async (url) => {
    if (url.includes('aviationweather')) throw new Error('down');
    return good(url);
  };
  assert.equal((await report(null, at, broken)).places.length, places.length);
});

test('dust is asked for every three hours, the weather every time', async () => {
  const asked = [], get = source({ ...calm, wind_speed_10m: 40 }, 20000, asked);
  const first = await report(null, 100000, get);
  assert.equal(first.places.length, places.length);
  assert.ok(first.places.every((place) => place[2] === 4));
  const many = asked.length;
  await report(first, 101800, get);
  assert.equal(asked.length, many + many / 2);
  await report(first, 100000 + 3 * 3600, get);
  assert.equal(asked.length, many * 2.5);
});

test('a source that fails leaves the old file, and no dust harms nothing', async () => {
  const put = [], env = { FILES: { get: async () => null, put: async (...file) => put.push(file) } };
  const real = globalThis.fetch;
  try {
    globalThis.fetch = async () => ({ ok: false, status: 429 });
    await assert.rejects(worker.scheduled({}, env));
    assert.equal(put.length, 0);
    const good = source(calm, 0);
    globalThis.fetch = async (url) => url.includes('air-quality') ? { ok: false, status: 500 } : good(url);
    await worker.scheduled({}, env);
    assert.equal(JSON.parse(put[0][1]).places.length, places.length);
  } finally {
    globalThis.fetch = real;
  }
});

test('a day of it stays far inside what the free source allows', () => {
  assert.ok(places.length * (48 + 8) < 9000, `${places.length * 56}`);
});
