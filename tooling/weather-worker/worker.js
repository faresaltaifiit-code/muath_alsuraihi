// Writes the weather of all the places to one public file every half hour. The
// phones read that file and find their own city in it, so nobody tells anyone
// where he is. Weather by Open-Meteo.com (CC BY 4.0), dust by CAMS.
import { places } from './places.js';

const KEY = 'weather.json';
const AT_ONCE = 65;
const DUST_LASTS = 3 * 3600;

/** The sky a phone draws: 0 clear, 1 clouds, 2 rain, 3 thunder, 4 dust. */
export function skyOf(now, dust, usual) {
  const code = now?.weather_code;
  if (typeof code !== 'number') return 0;
  if (code >= 95) return 3;
  const rain = (code >= 51 && code <= 67) || (code >= 80 && code <= 82);
  if (rain && now.precipitation >= 0.1) return 2;
  if (dust >= Math.max(1300, usual * 3.5) && now.wind_speed_10m >= 24) return 4;
  return now.cloud_cover >= 70 || code === 45 || code === 48 || code >= 71 ? 1 : 0;
}

async function ask(host, path, variables, get) {
  const all = [];
  for (let i = 0; i < places.length; i += AT_ONCE) {
    const some = places.slice(i, i + AT_ONCE);
    const url = new URL(path, host);
    url.searchParams.set('latitude', some.map((p) => p[0]).join());
    url.searchParams.set('longitude', some.map((p) => p[1]).join());
    url.searchParams.set('current', variables);
    const answer = await get(url.href, { signal: AbortSignal.timeout(20000) });
    if (!answer.ok) throw new Error(`weather source ${answer.status}`);
    const rows = await answer.json();
    if (!Array.isArray(rows) || rows.length !== some.length) throw new Error('weather source changed');
    all.push(...rows.map((row) => row.current));
  }
  return all;
}

/** The new file, from the sources and the [old] one, whose dust lasts a while. */
export async function report(old, seconds, get = fetch) {
  const sky = await ask('https://api.open-meteo.com', '/v1/forecast',
    'weather_code,cloud_cover,precipitation,wind_speed_10m', get);
  let { dust, dustAt } = old ?? {};
  if (!Array.isArray(dust) || dust.length !== places.length || !(seconds - dustAt < DUST_LASTS - 60)) {
    try {
      dust = (await ask('https://air-quality-api.open-meteo.com', '/v1/air-quality', 'dust', get))
        .map((row) => Math.round(row?.dust ?? 0));
      dustAt = seconds;
    } catch {
      // Without it there is no dust in the sky, and the rest still holds.
      dust = places.map(() => 0);
      dustAt = 0;
    }
  }
  return {
    at: seconds,
    places: places.map(([lat, lon, usual], i) => [lat, lon, skyOf(sky[i], dust[i], usual)]),
    dust, dustAt,
  };
}

export default {
  async scheduled(_, env) {
    const old = await env.FILES.get(KEY).then((file) => file?.json()).catch(() => null);
    const next = await report(old, Math.floor(Date.now() / 1000));
    await env.FILES.put(KEY, JSON.stringify(next), {
      httpMetadata: { contentType: 'application/json', cacheControl: 'public, max-age=600' },
    });
  },
};
