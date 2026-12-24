// Real Redis (Upstash) + SMS (Twilio) implementations, and a shared HTTP wrapper.

import { Redis } from "@upstash/redis";
import { HttpError, type KV, type Sms } from "./core.js";

let redis: Redis | null = null;
function getRedis(): Redis {
  if (!redis) redis = Redis.fromEnv(); // UPSTASH_REDIS_REST_URL + UPSTASH_REDIS_REST_TOKEN
  return redis;
}

export const kv: KV = {
  async get<T>(key: string) {
    return (await getRedis().get<T>(key)) ?? null;
  },
  async set(key, value, ttlSeconds) {
    await getRedis().set(key, value, { ex: ttlSeconds });
  },
  async incr(key, ttlSeconds) {
    const n = await getRedis().incr(key);
    if (n === 1) await getRedis().expire(key, ttlSeconds);
    return n;
  },
};

// DEV_MODE=1 (or missing Twilio config) skips real texts: messages are logged
// and the PIN is returned to the app so you can test without Twilio.
export const devMode =
  process.env.DEV_MODE === "1" ||
  !process.env.TWILIO_ACCOUNT_SID ||
  !process.env.TWILIO_AUTH_TOKEN ||
  !(process.env.TWILIO_FROM_NUMBER || process.env.TWILIO_MESSAGING_SERVICE_SID);

export const sms: Sms = {
  async send(to, body) {
    if (devMode) {
      console.log(`[DEV SMS] to ${to}:\n${body}`);
      return;
    }
    const sid = process.env.TWILIO_ACCOUNT_SID!;
    const auth = Buffer.from(`${sid}:${process.env.TWILIO_AUTH_TOKEN}`).toString("base64");
    const form = new URLSearchParams({ To: to, Body: body });
    if (process.env.TWILIO_MESSAGING_SERVICE_SID)
      form.set("MessagingServiceSid", process.env.TWILIO_MESSAGING_SERVICE_SID);
    else form.set("From", process.env.TWILIO_FROM_NUMBER!);

    const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
      method: "POST",
      headers: { Authorization: `Basic ${auth}`, "Content-Type": "application/x-www-form-urlencoded" },
      body: form,
    });
    if (!res.ok) {
      console.error("Twilio error", res.status, await res.text());
      throw new HttpError(502, "couldn't send the text message");
    }
  },
};

export function clientIp(req: Request): string {
  return req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() || "unknown";
}

export async function handle(req: Request, fn: (body: any) => Promise<unknown>): Promise<Response> {
  try {
    let body: any;
    try {
      body = await req.json();
    } catch {
      throw new HttpError(400, "invalid JSON");
    }
    return Response.json(await fn(body ?? {}));
  } catch (e) {
    if (e instanceof HttpError) return Response.json({ error: e.message }, { status: e.status });
    console.error(e);
    return Response.json({ error: "server error" }, { status: 500 });
  }
}
