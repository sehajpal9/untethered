// POST /api/unlock  { brickId, token, pin }
// Checks the PIN (5 wrong tries -> 15 min lockout).
import { unlockWithPin } from "../lib/core.js";
import { handle, kv } from "../lib/services.js";

export async function POST(req: Request): Promise<Response> {
  return handle(req, (body) => unlockWithPin(kv, body));
}
