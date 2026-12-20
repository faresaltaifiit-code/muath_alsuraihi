// node --test tooling/voice-worker/worker.test.mjs
import assert from "node:assert/strict";
import test from "node:test";
import worker from "./worker.js";

const code = "a".repeat(32), id = "b".repeat(32);
function bed(allow = true) {
  const kept = new Map();
  return { kept, env: {
    LIMITER: { limit: async () => ({ success: allow }) },
    VOICES: {
      put: async (k, v) => void kept.set(k, v),
      list: async ({ prefix }) => ({ objects: [...kept.keys()].filter((k) => k.startsWith(prefix)).slice(0, 1).map((key) => ({ key })) }),
      delete: async (keys) => keys.forEach((k) => kept.delete(k)),
    },
  } };
}
async function post(env, { meta = JSON.stringify({ v: 1, id }), audio = "RIFF0000WAVEfmt ", path = `/takes/${code}`, headers } = {}) {
  const form = new FormData();
  form.set("meta", meta);
  if (audio !== null) form.set("audio", new Blob([audio]), "audio.wav");
  const made = new Response(form), body = await made.arrayBuffer();
  return worker.fetch(new Request(`https://x${path}`, { method: "POST", body,
    headers: { "content-type": made.headers.get("content-type"), "content-length": String(body.byteLength), ...headers } }), env);
}
test("keeps a recording with what was shown, and the same one once", async () => {
  const { kept, env } = bed();
  for (let i = 0; i < 2; i++) assert.equal((await post(env)).status, 200);
  assert.deepEqual([...kept.keys()], [`takes/${code}/${id}.wav`, `takes/${code}/${id}.json`]);
});
test("refuses what is not a recording", async () => {
  const { kept, env } = bed();
  for (const [bad, status] of [
    [{ audio: "hello world, hello" }, 400], [{ audio: "" }, 400], [{ audio: null }, 400],
    [{ meta: "no" }, 400], [{ meta: "null" }, 400], [{ meta: JSON.stringify({ v: 1, id: "../x" }) }, 400],
    [{ path: "/takes/../x" }, 404], [{ path: "/" }, 404],
    [{ headers: { "content-length": String(21 * 1024 * 1024) } }, 413],
  ]) assert.equal((await post(env, bad)).status, status, JSON.stringify(bad));
  assert.equal(kept.size, 0);
  assert.equal((await post(bed(false).env)).status, 429);
});
test("nothing can be read, and a reader deletes only their own", async () => {
  const { kept, env } = bed(), other = "c".repeat(32);
  await post(env);
  await post(env, { path: `/takes/${other}` });
  const call = (method, c) => worker.fetch(new Request(`https://x/takes/${c}`, { method }), env);
  assert.equal((await call("GET", code)).status, 405);
  assert.equal((await call("DELETE", code)).status, 200);
  assert.ok([...kept.keys()].every((k) => k.startsWith(`takes/${other}/`)) && kept.size === 2);
});
