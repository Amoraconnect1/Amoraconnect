// REMEDIATION CANDIDATE based on active production v5 (2026-12-16).
// Requires migration 20261216_group_5_payment_attempt_safeguards.sql before deployment.
// Not deployed. Do not deploy until migration and integration tests pass.

import { createClient } from "npm:@supabase/supabase-js@2";

const allowedOrigins = [
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app",
];
const corsHeaders = (origin: string) => ({
  "Access-Control-Allow-Origin": allowedOrigins.includes(origin) ? origin : "https://amoraconnect1.github.io",
  "Vary": "Origin",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
});

const plans = {
  plus: { amountKes: 299, amountKobo: 29900 },
  vip: { amountKes: 499, amountKobo: 49900 },
  premium: { amountKes: 799, amountKobo: 79900 },
};

Deno.serve(async (req) => {
  const origin = req.headers.get("origin") || "";
  const cors = corsHeaders(origin);
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    if (origin && !allowedOrigins.includes(origin)) return json({ error: "Unexpected website origin." }, 403);

    const authHeader = req.headers.get("Authorization") || "";
    const token = authHeader.replace(/^Bearer\s+/i, "");
    if (!token) return json({ error: "Please log in first." }, 401);

    const url = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const paystackKey = Deno.env.get("PAYSTACK_SECRET_KEY");
    if (!paystackKey) return json({ error: "Payment service is not configured." }, 503);

    const userClient = createClient(url, anonKey, { global: { headers: { Authorization: `Bearer ${token}` } } });
    const { data: userData, error: userError } = await userClient.auth.getUser(token);
    if (userError || !userData.user?.email) return json({ error: "Your session is invalid. Please log in again." }, 401);

    const rawBody = await req.text();
    if (rawBody.length > 4096) return json({ error: "Payment request is too large." }, 413);
    let parsedBody: unknown;
    try { parsedBody = JSON.parse(rawBody); } catch {
      return json({ error: "Invalid payment request." }, 400);
    }
    if (!parsedBody || typeof parsedBody !== "object" || Array.isArray(parsedBody)) {
      return json({ error: "Invalid payment request." }, 400);
    }
    const body = parsedBody as Record<string, unknown>;
    const product = String(body.product || "").trim().toLowerCase();
    if (product) {
      return json({ error: "One-time paid skin purchases are paused. Obsidian Diamond is included with Premium membership." }, 410);
    }
    const plan = String(body.plan || "").toLowerCase();
    const selected = plans[plan as keyof typeof plans];
    if (!selected) return json({ error: "Choose a valid membership plan." }, 400);

    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: platformSettings, error: settingsError } = await admin.rpc("get_amora_public_settings");
    if (settingsError) throw settingsError;
    if (platformSettings?.maintenance_mode === true) {
      return json({ error: "Amora is temporarily under maintenance. Please try again later." }, 503);
    }
    if (platformSettings?.premium_memberships_enabled === false) {
      return json({ error: "Paid memberships and premium purchases are temporarily unavailable." }, 503);
    }

    const reference = `AMORA-${crypto.randomUUID()}`;
    const { data: pendingPayment, error: pendingPaymentError } = await admin
      .from("membership_payments")
      .select("id,reference,plan,amount_kes,currency,status")
      .eq("user_id", userData.user.id)
      .eq("status", "pending")
      .maybeSingle();
    if (pendingPaymentError) throw pendingPaymentError;
    if (pendingPayment) {
      // Reconcile the exact existing reference before deciding whether another
      // checkout may be created. Never clear a pending row based only on age or
      // on a local HTTP/network error.
      const verifyResponse = await fetch(
        `https://api.paystack.co/transaction/verify/${encodeURIComponent(pendingPayment.reference)}`,
        { headers: { Authorization: `Bearer ${paystackKey}` } },
      );
      if (!verifyResponse.ok) {
        return json({ error: "Your previous payment is still being checked. Please try again later or contact support if it remains pending." }, 409);
      }
      const verified = await verifyResponse.json();
      if (!verified.status || !verified.data ||
          String(verified.data.reference || "") !== pendingPayment.reference) {
        return json({ error: "Your previous payment could not yet be confirmed. Please try again later." }, 409);
      }

      const providerStatus = String(verified.data.status || "").toLowerCase();
      if (providerStatus === "failed" || providerStatus === "abandoned") {
        const { data: released, error: releaseError } = await admin
          .from("membership_payments")
          .update({ status: "failed" })
          .eq("id", pendingPayment.id)
          .eq("status", "pending")
          .select("id")
          .maybeSingle();
        if (releaseError) throw releaseError;
        if (!released) {
          return json({ error: "Your previous payment is already being reconciled. Please try again shortly." }, 409);
        }
      } else if (providerStatus === "success") {
        const expectedKobo = Number(pendingPayment.amount_kes) * 100;
        if (verified.data.currency !== "KES" || Number(verified.data.amount) !== expectedKobo ||
            String(verified.data.customer?.email || "").toLowerCase() !== userData.user.email.toLowerCase()) {
          return json({ error: "The previous payment needs support review before another checkout can start." }, 409);
        }
        const { error: processError } = await admin.rpc("process_amora_membership_payment", {
          p_reference: pendingPayment.reference,
          p_paid_at: verified.data.paid_at || new Date().toISOString(),
        });
        if (processError) throw processError;
        return json({ error: "Your previous payment was confirmed. Refresh your membership before starting another checkout." }, 409);
      } else {
        return json({ error: "You already have a payment awaiting Paystack confirmation. Please finish it before starting another checkout." }, 409);
      }
    }

    const { error: insertError } = await admin.from("membership_payments").insert({
      user_id: userData.user.id,
      plan,
      amount_kes: selected.amountKes,
      currency: "KES",
      provider: "paystack",
      reference,
      status: "pending",
    });
    if (insertError) {
      if (insertError.code === "23505") {
        return json({ error: "A membership checkout is already pending. Please wait for confirmation." }, 409);
      }
      throw insertError;
    }

    const response = await fetch("https://api.paystack.co/transaction/initialize", {
      method: "POST",
      headers: { Authorization: `Bearer ${paystackKey}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        email: userData.user.email,
        amount: selected.amountKobo,
        currency: "KES",
        reference,
        callback_url: origin === "https://amoraconnect1.github.io"
          ? "https://amoraconnect1.github.io/Amoraconnect/?payment=callback"
          : `${origin || "https://amoraconnect1.github.io/Amoraconnect"}/?payment=callback`,
        metadata: { user_id: userData.user.id, plan, platform: "Amora" },
      }),
    });
    let result: Record<string, unknown> = {};
    try {
      const parsedResult: unknown = await response.json();
      if (parsedResult && typeof parsedResult === "object" && !Array.isArray(parsedResult)) {
        result = parsedResult as Record<string, unknown>;
      }
    } catch {
      // A malformed provider response is ambiguous; verify the exact reference below.
    }

    const resultData = result.data && typeof result.data === "object" && !Array.isArray(result.data)
      ? result.data as Record<string, unknown> : {};
    if (!response.ok || result.status !== true || typeof resultData.authorization_url !== "string") {
      // Never free the user's pending slot based only on an initialization HTTP
      // error. Ask Paystack about this exact reference; only provider-confirmed
      // terminal failure can release it. Success/unknown remains pending for
      // the webhook or the next explicit reconciliation attempt.
      try {
        const verifyResponse = await fetch(
          `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
          { headers: { Authorization: `Bearer ${paystackKey}` } },
        );
        if (verifyResponse.ok) {
          const verified = await verifyResponse.json();
          const verifiedReference = String(verified.data?.reference || "");
          const providerStatus = String(verified.data?.status || "").toLowerCase();
          if (verified.status && verifiedReference === reference &&
              (providerStatus === "failed" || providerStatus === "abandoned")) {
            await admin.from("membership_payments")
              .update({ status: "failed" }).eq("reference", reference).eq("status", "pending");
          }
        }
      } catch {
        // Keep pending: the provider outcome is still ambiguous.
      }
      return json({
        error: "We could not confirm whether checkout started. Your payment is being checked; please wait before trying again.",
        reference,
      }, 502);
    }
    return json({ authorization_url: resultData.authorization_url, reference });
  } catch (error) {
    console.error("initialize-paystack-payment:", error);
    return json({ error: "Unable to start payment. Please try again." }, 500);
  }
});