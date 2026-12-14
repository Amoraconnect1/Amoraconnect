import { createClient } from "npm:@supabase/supabase-js@2";

const encoder = new TextEncoder();
function toHex(buffer: ArrayBuffer) {
  return [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function safeEqual(a: string, b: string) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = Deno.env.get("PAYSTACK_SECRET_KEY");
  if (!secret) return new Response("Not configured", { status: 503 });

  const rawBody = await req.text();
  const signature = req.headers.get("x-paystack-signature") || "";
  const key = await crypto.subtle.importKey("raw", encoder.encode(secret), { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  const digest = toHex(await crypto.subtle.sign("HMAC", key, encoder.encode(rawBody)));
  if (!safeEqual(digest, signature.toLowerCase())) return new Response("Invalid signature", { status: 401 });

  try {
    const event = JSON.parse(rawBody);
    if (event.event !== "charge.success") return new Response("Event ignored", { status: 200 });
    const reference = String(event.data?.reference || "");
    if (!reference) return new Response("Missing reference", { status: 400 });

    const verifyResponse = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, {
      headers: { Authorization: `Bearer ${secret}` },
    });
    const verified = await verifyResponse.json();
    if (!verifyResponse.ok || !verified.status || verified.data?.status !== "success") {
      return new Response("Payment not verified", { status: 400 });
    }

    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: payment, error: findError } = await admin.from("membership_payments")
      .select("id,user_id,plan,amount_kes,currency,status")
      .eq("reference", reference).maybeSingle();
    if (findError) throw findError;

    if (!payment) {
      const { data: skinPayment, error: skinFindError } = await admin.from("profile_skin_purchases")
        .select("id,user_id,skin_id,amount_kes,currency,status")
        .eq("reference", reference).maybeSingle();
      if (skinFindError || !skinPayment) return new Response("Payment reference not found", { status: 404 });

      const skinExpectedKobo = Number(skinPayment.amount_kes) * 100;
      if (skinPayment.skin_id !== "obsidian-diamond" || skinPayment.amount_kes !== 70 ||
          verified.data.currency !== "KES" || Number(verified.data.amount) !== skinExpectedKobo ||
          !verified.data.customer?.email) {
        return new Response("Skin payment amount or currency mismatch", { status: 400 });
      }
      if (skinPayment.status === "successful") return new Response("Already processed", { status: 200 });

      const { data: skinOwner, error: skinOwnerError } = await admin.auth.admin.getUserById(skinPayment.user_id);
      if (skinOwnerError || !skinOwner.user?.email ||
          skinOwner.user.email.toLowerCase() !== String(verified.data.customer.email).toLowerCase()) {
        return new Response("Payment customer does not match account", { status: 400 });
      }

      const { data: skinUpdated, error: skinUpdateError } = await admin.from("profile_skin_purchases")
        .update({ status: "successful", paid_at: verified.data.paid_at || new Date().toISOString() })
        .eq("id", skinPayment.id).eq("status", "pending").select("id").maybeSingle();
      if (skinUpdateError) throw skinUpdateError;
      if (!skinUpdated) return new Response("Already processed", { status: 200 });
      return new Response("Skin purchase processed", { status: 200 });
    }

    const expectedKobo = Number(payment.amount_kes) * 100;
    if (verified.data.currency !== "KES" || Number(verified.data.amount) !== expectedKobo ||
        !verified.data.customer?.email) {
      return new Response("Payment amount or currency mismatch", { status: 400 });
    }
    if (payment.status === "successful") return new Response("Already processed", { status: 200 });

    const { data: ownerData, error: ownerError } = await admin.auth.admin.getUserById(payment.user_id);
    if (ownerError || !ownerData.user?.email ||
        ownerData.user.email.toLowerCase() !== String(verified.data.customer.email).toLowerCase()) {
      return new Response("Payment customer does not match account", { status: 400 });
    }

    const paidAt = verified.data.paid_at || new Date().toISOString();
    const start = new Date(paidAt);
    const end = new Date(start.getTime() + 30 * 24 * 60 * 60 * 1000);
    const { data: existing, error: subFindError } = await admin.from("membership_subscriptions")
      .select("id").eq("user_id", payment.user_id).eq("status", "active")
      .order("current_period_end", { ascending: false }).limit(1).maybeSingle();
    if (subFindError) throw subFindError;

    if (existing) {
      const { error } = await admin.from("membership_subscriptions").update({
        plan: payment.plan, status: "active", current_period_start: start.toISOString(),
        current_period_end: end.toISOString(),
      }).eq("id", existing.id);
      if (error) throw error;
    } else {
      const { error } = await admin.from("membership_subscriptions").insert({
        user_id: payment.user_id, plan: payment.plan, status: "active",
        current_period_start: start.toISOString(), current_period_end: end.toISOString(),
      });
      if (error) throw error;
    }
    const { data: updated, error: updateError } = await admin.from("membership_payments")
      .update({ status: "successful", paid_at: paidAt })
      .eq("id", payment.id).eq("status", "pending").select("id").maybeSingle();
    if (updateError) throw updateError;
    if (!updated) return new Response("Already processed", { status: 200 });

    return new Response("Payment processed", { status: 200 });
  } catch (error) {
    console.error("paystack-webhook:", error);
    return new Response("Webhook processing failed", { status: 500 });
  }
});