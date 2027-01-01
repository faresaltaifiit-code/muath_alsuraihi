import assert from 'node:assert/strict';
import test from 'node:test';
import { places } from './places.js';
import worker, { report, skyOf } from './worker.js';

const calm = { weather_code: 0, cloud_cover: 5, precipitation: 0, wind_speed_10m: 5 };
const answer = (rows) => ({ ok: true, json: async () => rows.map((current) => ({ current })) });
const source = (current, dust, asked = []) => async (url) => {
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
