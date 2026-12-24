// POST /api/brick  { userName, friends: [{name, phone}], autoUnlockHours }
// Creates a brick, texts the PIN to every friend, returns { brickId, token, autoUnlockAt }.
import { createBrick } from "../lib/core.js";
import { clientIp, devMode, handle, kv, sms } from "../lib/services.js";

export async function POST(req: Request): Promise<Response> {
  return handle(req, (body) => createBrick(kv, sms, body, { ip: clientIp(req), devMode }));
}
