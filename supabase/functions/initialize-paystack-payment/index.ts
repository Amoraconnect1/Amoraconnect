// REMEDIATION CANDIDATE based on active production v5 (2026-12-16).
// Requires migration 20261216_group_5_payment_attempt_safeguards.sql before deployment.
// Not deployed. Do not deploy until migration and integration tests pass.

import { createClient } from "npm:@supabase/supabase-js@2.120.0";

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

    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const paystackKey = Deno.env.get("PAYSTACK_SECRET_KEY");
    if (!url || !anonKey || !serviceKey || !paystackKey) {
      return json({ error: "Payment service is not configured." }, 503);
    }

    const userClient = createClient(url, anonKey, { global: { headers: { Authorization: `Bearer ${token}` } } });
    const { data: userData, error: userError } = await userClient.auth.getUser(token);
    if (userError || !userData.user?.email) return json({ error: "Your session is invalid. Please log in again." }, 401);

    let body: Record<string, unknown>;
    try {
      const parsed = await req.json();
      if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return json({ error: "Invalid payment request." }, 400);
      }
      body = parsed as Record<string, unknown>;
    } catch {
      return json({ error: "Invalid payment request." }, 400);
    }
    const product = String(body.product || "").toLowerCase();
    if (body.product !== undefined && product && product !== "obsidian-diamond") {
      return json({ error: "Choose a valid payment product." }, 400);
    }
    const isSkinPurchase = product === "obsidian-diamond";
    const plan = String(body.plan || "").toLowerCase();
    const selected = isSkinPurchase
      ? { amountKes: 70, amountKobo: 7000 }
      : plans[plan as keyof typeof plans];
    if (!selected) return json({ error: "Choose a valid membership plan or skin." }, 400);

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
    const paymentTable = isSkinPurchase ? "profile_skin_purchases" : "membership_payments";

    if (isSkinPurchase) {
      const { data: existingSkin, error: existingSkinError } = await admin
        .from("profile_skin_purchases")
        .select("id,status,reference")
        .eq("user_id", userData.user.id)
        .eq("skin_id", "obsidian-diamond")
        .maybeSingle();
      if (existingSkinError) throw existingSkinError;
      if (existingSkin?.status === "successful") {
        return json({ error: "Obsidian Diamond has already been purchased on this account." }, 409);
      }

      const { data: pendingAttempt, error: pendingAttemptError } = await admin
        .from("profile_skin_payment_attempts")
        .select("id,reference")
        .eq("user_id", userData.user.id)
        .eq("skin_id", "obsidian-diamond")
        .eq("status", "pending")
        .maybeSingle();
      if (pendingAttemptError) throw pendingAttemptError;
      if (pendingAttempt) {
        return json({ error: "An Obsidian Diamond payment is already awaiting confirmation. Please finish or reconcile it before retrying." }, 409);
      }
      // A pending summary row without an immutable attempt is a legacy checkout.
      // Do not overwrite its reference; it must be reconciled before a new attempt.
      if (existingSkin?.status === "pending") {
        return json({ error: "A previous skin payment is still awaiting reconciliation. Please contact support before retrying." }, 409);
      }

      const { error: attemptInsertError } = await admin.from("profile_skin_payment_attempts").insert({
        user_id: userData.user.id,
        skin_id: "obsidian-diamond",
        amount_kes: 70,
        currency: "KES",
        provider: "paystack",
        reference,
        status: "pending",
      });
      if (attemptInsertError) {
        if (attemptInsertError.code === "23505") {
          return json({ error: "A skin payment attempt is already pending. Please wait for confirmation." }, 409);
        }
        throw attemptInsertError;
      }

      if (existingSkin) {
        const { data: updatedSkin, error: updateSkinError } = await admin.from("profile_skin_purchases")
          .update({ reference, status: "pending", amount_kes: 70, currency: "KES", provider: "paystack", paid_at: null })
          .eq("id", existingSkin.id).eq("status", "failed")
          .select("id").maybeSingle();
        if (updateSkinError) throw updateSkinError;
        if (!updatedSkin) {
          await admin.from("profile_skin_payment_attempts").update({ status: "failed" }).eq("reference", reference).eq("status", "pending");
          return json({ error: "The skin purchase changed while checkout was starting. Please refresh and try again." }, 409);
        }
      } else {
        const { error: purchaseInsertError } = await admin.from("profile_skin_purchases").insert({
          user_id: userData.user.id,
          skin_id: "obsidian-diamond",
          amount_kes: 70,
          currency: "KES",
          provider: "paystack",
          reference,
          status: "pending",
        });
        if (purchaseInsertError) {
          await admin.from("profile_skin_payment_attempts").update({ status: "failed" }).eq("reference", reference).eq("status", "pending");
          if (purchaseInsertError.code === "23505") {
            return json({ error: "The skin purchase already exists or another checkout started. Please refresh." }, 409);
          }
          throw purchaseInsertError;
        }
      }
    } else {
      const { data: pendingPayment, error: pendingPaymentError } = await admin
        .from("membership_payments")
        .select("id,reference,plan")
        .eq("user_id", userData.user.id)
        .eq("status", "pending")
        .maybeSingle();
      if (pendingPaymentError) throw pendingPaymentError;
      if (pendingPayment) {
        return json({ error: "You already have a membership payment awaiting confirmation. Please finish or reconcile it before starting another checkout." }, 409);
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
        metadata: { user_id: userData.user.id, ...(isSkinPurchase ? { product: "obsidian-diamond" } : { plan }), platform: "Amora" },
      }),
    });
    const result = await response.json();
    if (!response.ok || !result.status || !result.data?.authorization_url || result.data.reference !== reference) {
      if (isSkinPurchase) {
        await admin.from("profile_skin_payment_attempts").update({ status: "failed" }).eq("reference", reference).eq("status", "pending");
      }
      await admin.from(paymentTable).update({ status: "failed" }).eq("reference", reference).eq("status", "pending");
      return json({ error: result.message || "Could not start payment. Please try again." }, 502);
    }
    return json({ authorization_url: result.data.authorization_url, reference });
  } catch (error) {
    console.error("initialize-paystack-payment:", error);
    return json({ error: "Unable to start payment. Please try again." }, 500);
  }
});