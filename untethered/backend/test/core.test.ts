import { test } from "node:test";
import assert from "node:assert/strict";
import { createBrick, unlockWithPin, reportEvent, normalizePhone, HttpError, type KV, type Sms } from "../lib/core.js";

function memKV(): KV {
  const m = new Map<string, unknown>();
  return {
    async get<T>(k: string) { return (m.has(k) ? structuredClone(m.get(k)) : null) as T | null; },
    async set(k, v) { m.set(k, structuredClone(v)); },
    async incr(k) { const n = ((m.get(k) as number) ?? 0) + 1; m.set(k, n); return n; },
  };
}
function memSms() {
  const sent: { to: string; body: string }[] = [];
  const sms: Sms = { async send(to, body) { sent.push({ to, body }); } };
  return { sms, sent };
}
const input = {
  userName: "Sehaj",
  friends: [{ name: "Maya", phone: "(630) 555-1234" }, { name: "Raj", phone: "+44 7700 900123" }],
  autoUnlockHours: 24,
};

test("normalizes phones", () => {
  assert.equal(normalizePhone("(630) 555-1234"), "+16305551234");
  assert.equal(normalizePhone("1-630-555-1234"), "+16305551234");
  assert.equal(normalizePhone("+44 7700 900123"), "+447700900123");
  assert.throws(() => normalizePhone("123"), HttpError);
});

test("brick texts PIN to every friend; PIN unlocks", async () => {
  const kv = memKV(); const { sms, sent } = memSms();
  const r = await createBrick(kv, sms, input, { ip: "1.1.1.1", devMode: true, now: 0 });
  assert.equal(sent.length, 2);
  assert.equal(sent[0].to, "+16305551234");
  assert.match(sent[0].body, new RegExp(`PIN: ${r.devPin}`));
  assert.equal(r.autoUnlockAt, 24 * 3600_000);
  assert.deepEqual(await unlockWithPin(kv, { brickId: r.brickId, token: r.token, pin: r.devPin }), { ok: true });
});

test("devPin only returned in dev mode", async () => {
  const r = await createBrick(memKV(), memSms().sms, input, { ip: "x" });
  assert.equal(r.devPin, undefined);
});

test("wrong token is rejected", async () => {
  const kv = memKV();
  const r = await createBrick(kv, memSms().sms, input, { ip: "x", devMode: true });
  await assert.rejects(unlockWithPin(kv, { brickId: r.brickId, token: "nope", pin: r.devPin }), { status: 404 });
});

test("5 wrong PINs locks out, even the right PIN", async () => {
  const kv = memKV();
  const r = await createBrick(kv, memSms().sms, input, { ip: "x", devMode: true, now: 0 });
  const wrong = r.devPin === "000000" ? "111111" : "000000";
  for (let i = 0; i < 5; i++)
    await assert.rejects(unlockWithPin(kv, { brickId: r.brickId, token: r.token, pin: wrong }, 1000), { status: 401 });
  await assert.rejects(unlockWithPin(kv, { brickId: r.brickId, token: r.token, pin: r.devPin }, 2000), { status: 429 });
  // after 15 min it works
  assert.deepEqual(await unlockWithPin(kv, { brickId: r.brickId, token: r.token, pin: r.devPin }, 16 * 60_000), { ok: true });
});

test("override texts friends the excuse, once", async () => {
  const kv = memKV(); const { sms, sent } = memSms();
  const r = await createBrick(kv, sms, input, { ip: "x", devMode: true });
  sent.length = 0;
  await reportEvent(kv, sms, { brickId: r.brickId, token: r.token, type: "override", reason: "I need   to check\nmy email", problems: 12 });
  assert.equal(sent.length, 2);
  assert.match(sent[0].body, /after 12 math problems/);
  assert.match(sent[0].body, /"I need to check my email"/);
  await reportEvent(kv, sms, { brickId: r.brickId, token: r.token, type: "auto" });
  assert.equal(sent.length, 2, "no duplicate texts after unlock");
});

test("validation", async () => {
  const kv = memKV(); const { sms } = memSms();
  await assert.rejects(createBrick(kv, sms, { ...input, friends: [] }, { ip: "x" }), { status: 400 });
  await assert.rejects(createBrick(kv, sms, { ...input, autoUnlockHours: 500 }, { ip: "x" }), { status: 400 });
  await assert.rejects(reportEvent(kv, sms, { brickId: "a", token: "b", type: "party" }), { status: 404 });
});

test("rate limit per IP", async () => {
  const kv = memKV(); const { sms } = memSms();
  for (let i = 0; i < 20; i++) await createBrick(kv, sms, input, { ip: "9.9.9.9" });
  await assert.rejects(createBrick(kv, sms, input, { ip: "9.9.9.9" }), { status: 429 });
});
