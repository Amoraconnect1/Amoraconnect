import { assertEquals } from "jsr:@std/assert@1";
import { createPaystackWebhookHandler } from "./paystack-webhook-handler.ts";

const secret = "synthetic-paystack-secret";
const reference = "AMORA-INTEGRATION-1";
const email = "member@example.test";

async function signature(body: string): Promise<string> {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  const digest = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(body));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function fixture(options: {
  providerStatus?: string;
  ownerEmail?: string;
  payment?: Record<string, unknown> | null;
  rpcResult?: boolean;
  verifyOk?: boolean;
} = {}) {
  const calls = { verify: 0, rpc: 0, updates: 0 };
  const payment = options.payment === undefined ? {
    id: "payment-1", user_id: "user-1", plan: "plus", amount_kes: 299,
    currency: "KES", status: "pending",
  } : options.payment;
  const admin = {
    from(table: string) {
      let operation = "select";
      const query: any = {
        select() { if (operation !== "update") operation = "select"; return query; },
        update() { operation = "update"; return query; },
        eq() { return query; },
        is() { return query; },
        async maybeSingle() {
          if (table === "membership_payments" && operation === "select") return { data: payment, error: null };
          if (operation === "update") { calls.updates++; return { data: { id: "updated" }, error: null }; }
          return { data: null, error: null };
        },
      };
      return query;
    },
    auth: { admin: { async getUserById() { return { data: { user: { email: options.ownerEmail ?? email } }, error: null }; } } },
    async rpc() { calls.rpc++; return { data: options.rpcResult ?? (calls.rpc === 1), error: null }; },
  };
  const handler = createPaystackWebhookHandler({
    getEnv: (name) => name === "PAYSTACK_SECRET_KEY" ? secret : "test-config",
    fetcher: async () => {
      calls.verify++;
      return new Response(JSON.stringify({
        status: true,
        data: {
          reference, status: options.providerStatus ?? "success", amount: 29900,
          currency: "KES", customer: { email }, paid_at: "2026-12-24T00:00:00.000Z",
        },
      }), { status: options.verifyOk === false ? 503 : 200 });
    },
    createAdmin: () => admin,
    now: () => "2026-12-24T00:00:00.000Z",
  });
  return { handler, calls };
}

async function send(handler: (req: Request) => Promise<Response>, payload: unknown = {
  event: "charge.success", data: { reference },
}) {
  const body = JSON.stringify(payload);
  return await handler(new Request("https://edge.test/paystack-webhook", {
    method: "POST", headers: { "x-paystack-signature": await signature(body) }, body,
  }));
}

Deno.test("rejects non-POST requests before verification", async () => {
  const { handler, calls } = fixture();
  assertEquals((await handler(new Request("https://edge.test", { method: "GET" }))).status, 405);
  assertEquals(calls.verify, 0);
});

Deno.test("rejects invalid signatures before calling Paystack", async () => {
  const { handler, calls } = fixture();
  const response = await handler(new Request("https://edge.test", {
    method: "POST", headers: { "x-paystack-signature": "0".repeat(128) }, body: "{}",
  }));
  assertEquals(response.status, 401);
  assertEquals(calls.verify, 0);
});

Deno.test("ignores unknown signed events without a provider request", async () => {
  const { handler, calls } = fixture();
  const response = await send(handler, { event: "transfer.success", data: { reference } });
  assertEquals(response.status, 200);
  assertEquals(calls.verify, 0);
});

Deno.test("returns retryable response while Paystack reports a pending transaction", async () => {
  const { handler, calls } = fixture({ providerStatus: "processing" });
  assertEquals((await send(handler)).status, 503);
  assertEquals(calls.rpc, 0);
});

Deno.test("replayed callbacks defer duplicate protection to the idempotent database RPC", async () => {
  const { handler, calls } = fixture();
  assertEquals(await (await send(handler)).text(), "Payment processed");
  assertEquals(await (await send(handler)).text(), "Already processed");
  assertEquals(calls.rpc, 2);
});

Deno.test("records a provider failure without granting membership", async () => {
  const { handler, calls } = fixture({ providerStatus: "failed" });
  assertEquals((await send(handler, { event: "charge.failed", data: { reference } })).status, 200);
  assertEquals(calls.updates, 2);
  assertEquals(calls.rpc, 0);
});

Deno.test("rejects provider amount mismatches", async () => {
  const { handler } = fixture();
  const body = JSON.stringify({ event: "charge.success", data: { reference } });
  const signed = await signature(body);
  const handlerWithMismatch = createPaystackWebhookHandler({
    getEnv: () => secret, fetcher: async () => new Response(JSON.stringify({
      status: true, data: { reference, status: "success", amount: 1, currency: "KES", customer: { email } },
    }), { status: 200 }),
    createAdmin: () => ({ from() { return { select() { return this; }, eq() { return this; }, async maybeSingle() {
      return { data: { user_id: "user-1", amount_kes: 299, status: "pending" }, error: null };
    } }; } }),
    now: () => "2026-12-24T00:00:00.000Z",
  });
  assertEquals((await handlerWithMismatch(new Request("https://edge.test", {
    method: "POST", headers: { "x-paystack-signature": signed }, body,
  }))).status, 400);
  void handler;
});

Deno.test("returns retryable response when Paystack verification is unavailable", async () => {
  const { handler } = fixture({ verifyOk: false });
  assertEquals((await send(handler)).status, 503);
});

Deno.test("rejects malformed signed payloads and oversized bodies", async () => {
  const { handler } = fixture();
  const malformed = "{";
  const malformedResponse = await handler(new Request("https://edge.test", {
    method: "POST", headers: { "x-paystack-signature": await signature(malformed) }, body: malformed,
  }));
  assertEquals(malformedResponse.status, 400);
  const oversized = "x".repeat(32769);
  const oversizedResponse = await handler(new Request("https://edge.test", {
    method: "POST", headers: { "x-paystack-signature": await signature(oversized) }, body: oversized,
  }));
  assertEquals(oversizedResponse.status, 413);
});

Deno.test("captures a verified payment for a deleted account without granting entitlement", async () => {
  const { handler, calls } = fixture({ payment: {
    id: "payment-deleted", user_id: null, plan: "plus", amount_kes: 299,
    currency: "KES", status: "pending",
  } });
  assertEquals(await (await send(handler)).text(), "Payment captured without membership entitlement");
  assertEquals(calls.rpc, 0);
  assertEquals(calls.updates, 1);
});

Deno.test("rejects a verified payment when Paystack customer email differs from the account owner", async () => {
  const { handler, calls } = fixture({ ownerEmail: "different-member@example.test" });
  assertEquals((await send(handler)).status, 400);
  assertEquals(calls.rpc, 0);
});
