import { assert, assertEquals } from "jsr:@std/assert@1";
import { isValidPaystackSignature } from "./paystack-webhook-utils.ts";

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
