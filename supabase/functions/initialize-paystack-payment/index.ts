// SOURCE SNAPSHOT: copied from active Supabase production function on 2026-12-16.
// This file is version control only. It has NOT been deployed from this repository.
// Review and test all changes before any future deployment.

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

    const body = await req.json();
    const product = String(body.product || "").toLowerCase();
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

    const paymentRow = isSkinPurchase
      ? { user_id: userData.user.id, skin_id: "obsidian-diamond", amount_kes: 70, currency: "KES", provider: "paystack", reference, status: "pending" }
      : { user_id: userData.user.id, plan, amount_kes: selected.amountKes, currency: "KES", provider: "paystack", reference, status: "pending" };
    if (isSkinPurchase) {
      const { data: existingSkin, error: existingSkinError } = await admin
        .from("profile_skin_purchases")
        .select("id,status")
        .eq("user_id", userData.user.id)
        .eq("skin_id", "obsidian-diamond")
        .maybeSingle();
      if (existingSkinError) throw existingSkinError;
      if (existingSkin?.status === "successful") {
        return json({ error: "Obsidian Diamond has already been purchased on this account." }, 409);
      }
      if (existingSkin?.status === "pending") {
        return json({ error: "An Obsidian Diamond payment is already awaiting confirmation. Please wait for it to finish before starting another." }, 409);
      }
      if (existingSkin?.status === "failed") {
        const { data: retriedSkin, error: retryError } = await admin.from("profile_skin_purchases")
          .update({ reference, status: "pending", amount_kes: 70, currency: "KES", provider: "paystack", paid_at: null })
          .eq("id", existingSkin.id).eq("status", "failed")
          .select("id").maybeSingle();
        if (retryError) throw retryError;
        if (!retriedSkin) {
          return json({ error: "Another skin payment attempt has already started. Please wait for confirmation." }, 409);
        }
      } else {
        const { error: insertError } = await admin.from("profile_skin_purchases").insert(paymentRow);
        if (insertError) {
          if (insertError.code === "23505") {
            return json({ error: "A skin payment is already in progress or has already been completed." }, 409);
          }
          throw insertError;
        }
      }
    } else {
      const { error: insertError } = await admin.from("membership_payments").insert(paymentRow);
      if (insertError) throw insertError;
    }

    const origin = req.headers.get("origin");
    if (origin && !allowedOrigins.includes(origin)) {
      await admin.from(isSkinPurchase ? "profile_skin_purchases" : "membership_payments").update({ status: "failed" }).eq("reference", reference);
      return json({ error: "Unexpected website origin." }, 403);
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
    if (!response.ok || !result.status || !result.data?.authorization_url) {
      await admin.from(isSkinPurchase ? "profile_skin_purchases" : "membership_payments")
        .update({ status: "failed" }).eq("reference", reference).eq("status", "pending");
      return json({ error: result.message || "Could not start payment. Please try again." }, 502);
    }
    return json({ authorization_url: result.data.authorization_url, reference });
  } catch (error) {
    console.error("initialize-paystack-payment:", error);
    return json({ error: "Unable to start payment. Please try again." }, 500);
  }
});