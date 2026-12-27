import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  isTerminalPaystackStatus,
  isValidPaystackSignature,
  matchesVerifiedPaymentDetails,
  parsePaystackWebhookPayload,
} from "./paystack-webhook-utils.ts";

Deno.test("accepts a valid Paystack SHA-512 signature", async () => {
  const secret = "synthetic-test-secret";
  const body = JSON.stringify({ event: "charge.success", data: { reference: "AMORA-fixture" } });
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-512" },
    false,
    ["sign"],
  );
  const digest = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(body));
  const signature = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
  assert(await isValidPaystackSignature(secret, body, signature));
});

Deno.test("rejects an invalid signature", async () => {
  assertEquals(await isValidPaystackSignature("synthetic-test-secret", "{}", "0".repeat(128)), false);
});

Deno.test("rejects malformed and missing signatures", async () => {
  assertEquals(await isValidPaystackSignature("synthetic-test-secret", "{}", "not-a-signature"), false);
  assertEquals(await isValidPaystackSignature("synthetic-test-secret", "{}", ""), false);
});

Deno.test("rejects a valid signature for a different raw payload", async () => {
  const secret = "synthetic-test-secret";
  const originalBody = '{"event":"charge.success"}';
  const changedBody = '{"event":"charge.failed"}';
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-512" },
    false,
    ["sign"],
  );
  const digest = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(originalBody));
  const signature = [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
  assertEquals(await isValidPaystackSignature(secret, changedBody, signature), false);
});

const validPayment = {
  actualReference: "AMORA-fixture",
  expectedReference: "AMORA-fixture",
  actualAmount: 29900,
  expectedAmount: 29900,
  actualCurrency: "KES",
  expectedCurrency: "KES",
  actualEmail: "member@example.test",
  expectedEmail: "MEMBER@example.test",
};

Deno.test("accepts matching verified amount, currency, reference and email", () => {
  assert(matchesVerifiedPaymentDetails(validPayment));
});

Deno.test("rejects a mismatched provider reference", () => {
  assertEquals(matchesVerifiedPaymentDetails({ ...validPayment, actualReference: "OTHER" }), false);
});

Deno.test("rejects a mismatched amount", () => {
  assertEquals(matchesVerifiedPaymentDetails({ ...validPayment, actualAmount: 29800 }), false);
});

Deno.test("rejects a mismatched currency", () => {
  assertEquals(matchesVerifiedPaymentDetails({ ...validPayment, actualCurrency: "USD" }), false);
});

Deno.test("rejects a mismatched account email", () => {
  assertEquals(matchesVerifiedPaymentDetails({ ...validPayment, actualEmail: "attacker@example.test" }), false);
});

Deno.test("rejects missing customer email", () => {
  assertEquals(matchesVerifiedPaymentDetails({ ...validPayment, actualEmail: null }), false);
});

Deno.test("parses a valid event and trims the payment reference", () => {
  assertEquals(parsePaystackWebhookPayload(
    JSON.stringify({ event: "charge.success", data: { reference: " AMORA-123 " } }),
  ), { eventName: "charge.success", reference: "AMORA-123" });
});

Deno.test("rejects malformed, scalar, array and missing-data payloads safely", () => {
  assertEquals(parsePaystackWebhookPayload("{"), null);
  assertEquals(parsePaystackWebhookPayload("null"), null);
  assertEquals(parsePaystackWebhookPayload("[]"), null);
  assertEquals(parsePaystackWebhookPayload(JSON.stringify({ event: "charge.success" })), {
    eventName: "charge.success", reference: "",
  });
});

Deno.test("does not coerce non-string event references", () => {
  assertEquals(parsePaystackWebhookPayload(JSON.stringify({
    event: "charge.success", data: { reference: 123 },
  })), { eventName: "charge.success", reference: "" });
});

Deno.test("classifies only provider terminal states as success or failure", () => {
  assertEquals(isTerminalPaystackStatus("success"), "success");
  assertEquals(isTerminalPaystackStatus("FAILED"), "failure");
  assertEquals(isTerminalPaystackStatus("abandoned"), "failure");
  assertEquals(isTerminalPaystackStatus("processing"), "pending");
  assertEquals(isTerminalPaystackStatus(undefined), "pending");
});
