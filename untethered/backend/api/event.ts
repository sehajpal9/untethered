// POST /api/event  { brickId, token, type: "emergency"|"override"|"auto"|"tamper", reason?, problems? }
// Texts the friends about how you escaped.
import { reportEvent } from "../lib/core.js";
import { handle, kv, sms } from "../lib/services.js";

export async function POST(req: Request): Promise<Response> {
  return handle(req, (body) => reportEvent(kv, sms, body));
}
