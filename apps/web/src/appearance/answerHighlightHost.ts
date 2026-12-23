// Tells the connected host whether agents should mark the key parts of long answers. How marks look (intensity, design,
// color) stays on this device; the host only needs off or on, for the instructions of conversations it starts next.
import type { HostClient } from "../host/client.ts";

/** An older host never sends the instructions, and a paired phone may only change its own look: neither is a failure. */
const NOT_THIS_CONNECTION = new Set(["unsupported", "not_authorized"]);

export async function tellHostAnswerHighlights(
  client: HostClient,
  enabled: boolean,
): Promise<{ readonly ok: true } | { readonly ok: false; readonly error: string }> {
  try {
    const result = await client.clientSettingsCommand({
      type: "client_settings_update",
      patch: { answerHighlightsEnabled: enabled },
    });
    if (result.ok || NOT_THIS_CONNECTION.has(result.error?.reason ?? "")) return { ok: true };
    return { ok: false, error: result.error?.message ?? "" };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : "" };
  }
}
