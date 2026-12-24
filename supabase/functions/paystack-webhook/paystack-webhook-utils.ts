const encoder = new TextEncoder();

function toHex(buffer: ArrayBuffer): string {
  return [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export async function isValidPaystackSignature(
  secret: string,
  rawBody: string,
  signature: string,
): Promise<boolean> {
  if (!signature || !/^[0-9a-f]{128}$/i.test(signature)) return false;
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-512" },
    false,
    ["sign"],
  );
  const digest = toHex(await crypto.subtle.sign("HMAC", key, encoder.encode(rawBody)));
  return constantTimeEqual(digest, signature.toLowerCase());
}

export function parsePaystackWebhookPayload(rawBody: string): {
  eventName: string;
  reference: string;
} | null {
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawBody);
  } catch {
    return null;
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return null;
  const event = parsed as Record<string, unknown>;
  const data = event.data && typeof event.data === "object" && !Array.isArray(event.data)
    ? event.data as Record<string, unknown>
    : null;
  return {
    eventName: typeof event.event === "string" ? event.event : "",
    reference: typeof data?.reference === "string" ? data.reference.trim() : "",
  };
}

export function isTerminalPaystackStatus(status: unknown): "success" | "failure" | "pending" {
  const normalized = String(status || "").toLowerCase();
  if (normalized === "success") return "success";
  if (normalized === "failed" || normalized === "abandoned") return "failure";
  return "pending";
}

export function matchesVerifiedPaymentDetails(input: {
  actualReference: unknown;
  expectedReference: string;
  actualAmount: unknown;
  expectedAmount: number;
  actualCurrency: unknown;
  expectedCurrency: string;
  actualEmail: unknown;
  expectedEmail?: string;
}): boolean {
  return String(input.actualReference || "") === input.expectedReference &&
    Number(input.actualAmount) === input.expectedAmount &&
    String(input.actualCurrency || "") === input.expectedCurrency &&
    typeof input.actualEmail === "string" && input.actualEmail.length > 0 &&
    (!input.expectedEmail || input.actualEmail.toLowerCase() === input.expectedEmail.toLowerCase());
}
