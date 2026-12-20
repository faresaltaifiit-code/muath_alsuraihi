// Receives the recitations readers agreed to share (Cloudflare Worker + R2).
// It only takes in and deletes: nothing can be listed or heard through it.
const LIMIT = 20 * 1024 * 1024, META_LIMIT = 256 * 1024;
const answer = (status, body = {}) =>
  new Response(JSON.stringify({ ok: status === 200, ...body }), {
    status, headers: { "content-type": "application/json" },
  });

export default {
  async fetch(request, env) {
    const code = new URL(request.url).pathname.match(/^\/takes\/([0-9a-f]{32})$/)?.[1];
    if (!code) return answer(404);
    if (request.method !== "POST" && request.method !== "DELETE") return answer(405);
    // The address is only counted for the limit, never stored.
    const { success } = await env.LIMITER.limit({ key: request.headers.get("cf-connecting-ip") ?? "none" });
    if (!success) return answer(429);

    if (request.method === "DELETE") {
      for (;;) {
        const { objects } = await env.VOICES.list({ prefix: `takes/${code}/`, limit: 1000 });
        if (!objects.length) return answer(200);
        await env.VOICES.delete(objects.map((o) => o.key));
      }
    }

    const length = Number(request.headers.get("content-length"));
    if (!length) return answer(411);
    if (length > LIMIT) return answer(413);
    let meta, text, audio;
    try {
      const form = await request.formData();
      text = form.get("meta");
      meta = JSON.parse(text);
      audio = new Uint8Array(await form.get("audio").arrayBuffer());
    } catch {
      return answer(400);
    }
    const tag = (at) => String.fromCharCode(...audio.subarray(at, at + 4));
    if (text.length > META_LIMIT || meta?.v !== 1 || !/^[0-9a-f]{32}$/.test(meta.id) ||
        tag(0) !== "RIFF" || tag(8) !== "WAVE") return answer(400);
    const name = `takes/${code}/${meta.id}`;
    await env.VOICES.put(`${name}.wav`, audio, { httpMetadata: { contentType: "audio/wav" } });
    await env.VOICES.put(`${name}.json`, text, { httpMetadata: { contentType: "application/json" } });
    return answer(200);
  },
};
