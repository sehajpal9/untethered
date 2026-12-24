// Core logic for Untethered's backend. Pure functions over injectable
// storage + SMS so it can be unit-tested without Redis or Twilio.

import { createHash, randomBytes, randomInt, timingSafeEqual } from "node:crypto";

export interface KV {
  get<T>(key: string): Promise<T | null>;
  set(key: string, value: unknown, ttlSeconds: number): Promise<void>;
  incr(key: string, ttlSeconds: number): Promise<number>;
}

export interface Sms {
  send(to: string, body: string): Promise<void>;
}

export interface Friend {
  name: string;
  phone: string; // E.164, e.g. +16305551234
}

export interface BrickRecord {
  id: string;
  tokenHash: string;
  pinSalt: string;
  pinHash: string;
  userName: string;
  friends: Friend[];
  createdAt: number;
  autoUnlockAt: number;
  status: "bricked" | "unlocked";
  failedAttempts: number;
  lockedUntil: number;
}

export class HttpError extends Error {
  constructor(public status: number, message: string) {
    super(message);
  }
}

export const LIMITS = {
  maxFriends: 5,
  minHours: 1,
  maxHours: 72,
  maxNameLength: 30,
  maxReasonLength: 280,
  maxWrongPins: 5,
  lockoutMinutes: 15,
  bricksPerIpPerDay: 20,
};

const sha256 = (s: string) => createHash("sha256").update(s).digest("hex");

function safeEqualHex(a: string, b: string): boolean {
  const ab = Buffer.from(a, "hex");
  const bb = Buffer.from(b, "hex");
  return ab.length === bb.length && timingSafeEqual(ab, bb);
}

export function cleanName(raw: unknown): string {
  if (typeof raw !== "string") throw new HttpError(400, "name is required");
  const name = raw.replace(/[\r\n\t]/g, " ").trim().slice(0, LIMITS.maxNameLength);
  if (!name) throw new HttpError(400, "name is required");
  return name;
}

export function normalizePhone(raw: unknown): string {
  if (typeof raw !== "string") throw new HttpError(400, "phone is required");
  let digits = raw.replace(/[^\d+]/g, "");
  if (!digits.startsWith("+")) {
    const d = digits.replace(/\D/g, "");
    // Assume US numbers when no country code is given.
    if (d.length === 10) digits = "+1" + d;
    else if (d.length === 11 && d.startsWith("1")) digits = "+" + d;
    else throw new HttpError(400, `invalid phone number: ${raw}`);
  }
  if (!/^\+[1-9]\d{7,14}$/.test(digits)) throw new HttpError(400, `invalid phone number: ${raw}`);
  return digits;
}

function friendList(friends: Friend[]): string {
  const names = friends.map((f) => f.name);
  if (names.length <= 1) return names[0] ?? "a friend";
  return names.slice(0, -1).join(", ") + " and " + names[names.length - 1];
}

// ---------- brick ----------

export interface BrickInput {
  userName: unknown;
  friends: unknown;
  autoUnlockHours: unknown;
}

export interface BrickResult {
  brickId: string;
  token: string;
  autoUnlockAt: number;
  devPin?: string;
}

export async function createBrick(
  kv: KV,
  sms: Sms,
  input: BrickInput,
  opts: { ip: string; now?: number; devMode?: boolean }
): Promise<BrickResult> {
  const now = opts.now ?? Date.now();
  const userName = cleanName(input.userName);

  if (!Array.isArray(input.friends) || input.friends.length === 0)
    throw new HttpError(400, "add at least one friend");
  if (input.friends.length > LIMITS.maxFriends)
    throw new HttpError(400, `max ${LIMITS.maxFriends} friends`);
  const friends: Friend[] = input.friends.map((f: any) => ({
    name: cleanName(f?.name),
    phone: normalizePhone(f?.phone),
  }));

  const hours = Number(input.autoUnlockHours);
  if (!Number.isFinite(hours) || hours < LIMITS.minHours || hours > LIMITS.maxHours)
    throw new HttpError(400, `autoUnlockHours must be ${LIMITS.minHours}-${LIMITS.maxHours}`);

  // Basic abuse protection: cap bricks (and therefore texts) per IP per day.
  const count = await kv.incr(`rate:brick:${opts.ip}`, 86400);
  if (count > LIMITS.bricksPerIpPerDay) throw new HttpError(429, "too many bricks today");

  const id = randomBytes(9).toString("base64url");
  const token = randomBytes(24).toString("base64url");
  const pin = String(randomInt(0, 1_000_000)).padStart(6, "0");
  const pinSalt = randomBytes(16).toString("hex");
  const autoUnlockAt = now + hours * 3600_000;

  const record: BrickRecord = {
    id,
    tokenHash: sha256(token),
    pinSalt,
    pinHash: sha256(pinSalt + pin),
    userName,
    friends,
    createdAt: now,
    autoUnlockAt,
    status: "bricked",
    failedAttempts: 0,
    lockedUntil: 0,
  };
  await kv.set(`brick:${id}`, record, ttlFor(record, now));

  const body =
    `🧱 ${userName} just bricked their phone with Untethered and put you in charge.\n\n` +
    `Unlock PIN: ${pin}\n\n` +
    `Make them ask for it. Don't give it up easily. ` +
    `(It auto-unlocks in ${hours}h if nobody answers.)`;
  await Promise.all(friends.map((f) => sms.send(f.phone, body)));

  return { brickId: id, token, autoUnlockAt, ...(opts.devMode ? { devPin: pin } : {}) };
}

function ttlFor(r: BrickRecord, now: number): number {
  // Keep records a week past auto-unlock, then let Redis expire them.
  return Math.ceil((r.autoUnlockAt - now) / 1000) + 7 * 86400;
}

async function loadAuthorized(kv: KV, brickId: unknown, token: unknown): Promise<BrickRecord> {
  if (typeof brickId !== "string" || typeof token !== "string")
    throw new HttpError(400, "brickId and token are required");
  const record = await kv.get<BrickRecord>(`brick:${brickId}`);
  if (!record || !safeEqualHex(record.tokenHash, sha256(token)))
    throw new HttpError(404, "brick not found");
  return record;
}

// ---------- unlock with PIN ----------

export async function unlockWithPin(
  kv: KV,
  input: { brickId: unknown; token: unknown; pin: unknown },
  now = Date.now()
): Promise<{ ok: true }> {
  const r = await loadAuthorized(kv, input.brickId, input.token);
  if (r.status === "unlocked") return { ok: true };

  if (r.lockedUntil > now) {
    const mins = Math.ceil((r.lockedUntil - now) / 60_000);
    throw new HttpError(429, `too many wrong PINs. try again in ${mins} min`);
  }

  const pin = typeof input.pin === "string" ? input.pin.replace(/\D/g, "") : "";
  if (pin.length === 6 && safeEqualHex(r.pinHash, sha256(r.pinSalt + pin))) {
    r.status = "unlocked";
    r.failedAttempts = 0;
    await kv.set(`brick:${r.id}`, r, ttlFor(r, now));
    return { ok: true };
  }

  r.failedAttempts += 1;
  let message = "wrong PIN";
  if (r.failedAttempts >= LIMITS.maxWrongPins) {
    r.failedAttempts = 0;
    r.lockedUntil = now + LIMITS.lockoutMinutes * 60_000;
    message = `wrong PIN. locked for ${LIMITS.lockoutMinutes} min`;
  } else {
    message = `wrong PIN (${LIMITS.maxWrongPins - r.failedAttempts} tries left)`;
  }
  await kv.set(`brick:${r.id}`, r, ttlFor(r, now));
  throw new HttpError(401, message);
}

// ---------- events (override, emergency, auto-unlock, tamper) ----------

export type EventType = "emergency" | "override" | "auto" | "tamper";

export async function reportEvent(
  kv: KV,
  sms: Sms,
  input: { brickId: unknown; token: unknown; type: unknown; reason?: unknown; problems?: unknown },
  now = Date.now()
): Promise<{ ok: true }> {
  const r = await loadAuthorized(kv, input.brickId, input.token);
  const type = input.type as EventType;
  if (!["emergency", "override", "auto", "tamper"].includes(type))
    throw new HttpError(400, "unknown event type");

  // Only notify once per brick: ignore events after it's already unlocked.
  if (r.status === "unlocked") return { ok: true };

  const reason =
    typeof input.reason === "string"
      ? input.reason.replace(/\s+/g, " ").trim().slice(0, LIMITS.maxReasonLength)
      : "";
  const problems = Number(input.problems) || 0;
  const who = r.userName;

  let body: string;
  switch (type) {
    case "emergency":
      body = `🚨 ${who} used an EMERGENCY unlock on Untethered. If it wasn't a real emergency, you know what to do.`;
      break;
    case "override":
      body =
        `🙄 ${who} couldn't wait for you and forced their way out of Untethered` +
        (problems ? ` (after ${problems} math problems)` : "") +
        `.\n\nTheir excuse: "${reason || "no reason given"}"`;
      break;
    case "auto":
      body = `⏰ Nobody answered, so ${who}'s phone auto-unlocked on Untethered.`;
      break;
    case "tamper":
      body = `🕵️ ${who} turned off Untethered's Screen Time access to escape. Shame them accordingly.`;
      break;
  }

  r.status = "unlocked";
  await kv.set(`brick:${r.id}`, r, ttlFor(r, now));
  await Promise.all(r.friends.map((f) => sms.send(f.phone, body)));
  return { ok: true };
}
