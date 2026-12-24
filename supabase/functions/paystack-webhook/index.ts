// REMEDIATION CANDIDATE based on active production v4 (2026-12-16).
// Requires the corrected Group 5 migration and account-retention prerequisites before deployment.
// Not deployed. Do not deploy until migration and integration tests pass.

import { createClient } from "npm:@supabase/supabase-js@2";
import { isValidPaystackSignature, matchesVerifiedPaymentDetails } from "./paystack-webhook-utils.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const secret = Deno.env.get("PAYSTACK_SECRET_KEY");
  if (!secret) return new Response("Not configured", { status: 503 });

  const rawBody = await req.text();
  if (rawBody.length > 32768) return new Response("Webhook payload too large", { status: 413 });
  const signature = req.headers.get("x-paystack-signature") || "";
  if (!await isValidPaystackSignature(secret, rawBody, signature)) {
    return new Response("Invalid signature", { status: 401 });
  }

  try {
    const parsedEvent: unknown = JSON.parse(rawBody);
    if (!parsedEvent || typeof parsedEvent !== "object" || Array.isArray(parsedEvent)) {
      return new Response("Invalid webhook payload", { status: 400 });
    }
    const event = parsedEvent as Record<string, unknown>;
    const eventName = String(event.event || "");
    const eventData = event.data && typeof event.data === "object" && !Array.isArray(event.data)
      ? event.data as Record<string, unknown> : {};
    if (eventName !== "charge.success" && eventName !== "charge.failed") {
      return new Response("Event ignored", { status: 200 });
    }
    const reference = String(eventData.reference || "");
    if (!reference) return new Response("Missing reference", { status: 400 });

    const verifyResponse = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, {
      headers: { Authorization: `Bearer ${secret}` },
    });
    if (!verifyResponse.ok) return new Response("Payment verification temporarily unavailable", { status: 503 });
    const verified = await verifyResponse.json();
    if (!verified.status || !verified.data) return new Response("Payment verification failed", { status: 503 });
    if (String(verified.data.reference || "") !== reference) {
      return new Response("Verified payment reference mismatch", { status: 400 });
    }

    const providerStatus = String(verified.data.status || "").toLowerCase();
    const isSuccessful = providerStatus === "success";
    const isTerminalFailure = providerStatus === "failed" || providerStatus === "abandoned";
    if (!isSuccessful && !isTerminalFailure) {
      // Do not guess based on event name or local age. Leave it pending for a later retry/reconciliation.
      return new Response("Provider transaction is not in a terminal state", { status: 503 });
    }

    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });

    if (isTerminalFailure) {
      const { data: failedMembership, error: membershipFailError } = await admin.from("membership_payments")
        .update({ status: "failed" })
        .eq("reference", reference).eq("status", "pending")
        .select("id").maybeSingle();
      if (membershipFailError) throw membershipFailError;

      // Only legacy, already-created skin checkouts are eligible for reconciliation.
      const { data: failedLegacySkin, error: legacySkinFailError } = await admin.from("profile_skin_purchases")
        .update({ status: "failed" })
        .eq("reference", reference).eq("status", "pending")
        .select("id").maybeSingle();
      if (legacySkinFailError) throw legacySkinFailError;

      return new Response(
        failedMembership || failedLegacySkin ? "Failed payment recorded" : "No pending attempt to fail",
        { status: 200 },
      );
    }

    // Membership purchase path.
    const { data: payment, error: findError } = await admin.from("membership_payments")
      .select("id,user_id,plan,amount_kes,currency,status")
      .eq("reference", reference).maybeSingle();
    if (findError) throw findError;

    if (payment) {
      const expectedKobo = Number(payment.amount_kes) * 100;
      if (!matchesVerifiedPaymentDetails({
        actualReference: verified.data.reference,
        expectedReference: reference,
        actualAmount: verified.data.amount,
        expectedAmount: expectedKobo,
        actualCurrency: verified.data.currency,
        expectedCurrency: "KES",
        actualEmail: verified.data.customer?.email,
        expectedEmail: String(verified.data.customer?.email || ""),
      }) || !verified.data.customer?.email) {
        return new Response("Payment amount, currency or reference mismatch", { status: 400 });
      }
      if (payment.status === "successful" || payment.status === "captured_unapplied") {
        return new Response("Already reconciled", { status: 200 });
      }

      // Account deletion nulls the owner link but retains the provider payment row.
      // A verified late charge is recorded without creating a subscription for a deleted member.
      if (payment.user_id === null) {
        const { data: captured, error: captureError } = await admin.from("membership_payments")
          .update({ status: "captured_unapplied", paid_at: verified.data.paid_at || new Date().toISOString() })
          .eq("reference", reference).eq("status", "pending").is("user_id", null)
          .select("id").maybeSingle();
        if (captureError) throw captureError;
        return new Response(captured ? "Payment captured without membership entitlement" : "Already reconciled", { status: 200 });
      }

      const { data: ownerData, error: ownerError } = await admin.auth.admin.getUserById(payment.user_id);
      if (ownerError || !ownerData.user?.email ||
          ownerData.user.email.toLowerCase() !== String(verified.data.customer.email).toLowerCase()) {
        return new Response("Payment customer does not match account", { status: 400 });
      }

      const paidAt = verified.data.paid_at || new Date().toISOString();
      const { data: processed, error: processError } = await admin.rpc("process_amora_membership_payment", {
        p_reference: reference,
        p_paid_at: paidAt,
      });
      if (processError) throw processError;
      return new Response(processed ? "Payment processed" : "Already processed", { status: 200 });
    }

    // Backward compatibility for a pre-migration skin checkout already in flight.
    const { data: legacySkin, error: legacySkinError } = await admin.from("profile_skin_purchases")
      .select("id,user_id,skin_id,amount_kes,currency,status")
      .eq("reference", reference).maybeSingle();
    if (legacySkinError) throw legacySkinError;
    if (!legacySkin) return new Response("Payment reference not found", { status: 404 });

    if (legacySkin.skin_id !== "obsidian-diamond" || legacySkin.amount_kes !== 70 ||
        !matchesVerifiedPaymentDetails({
          actualReference: verified.data.reference,
          expectedReference: reference,
          actualAmount: verified.data.amount,
          expectedAmount: 7000,
          actualCurrency: verified.data.currency,
          expectedCurrency: "KES",
          actualEmail: verified.data.customer?.email,
          expectedEmail: String(verified.data.customer?.email || ""),
        }) || !verified.data.customer?.email) {
      return new Response("Skin payment amount, currency or reference mismatch", { status: 400 });
    }
    if (legacySkin.status === "successful" || legacySkin.status === "captured_unapplied") {
      return new Response("Already reconciled", { status: 200 });
    }
    if (legacySkin.user_id === null) {
      const { data: capturedLegacy, error: captureLegacyError } = await admin.from("profile_skin_purchases")
        .update({ status: "captured_unapplied", paid_at: verified.data.paid_at || new Date().toISOString() })
        .eq("id", legacySkin.id).eq("status", "pending").is("user_id", null)
        .select("id").maybeSingle();
      if (captureLegacyError) throw captureLegacyError;
      return new Response(capturedLegacy ? "Skin payment captured without entitlement" : "Already reconciled", { status: 200 });
    }
    const { data: legacyOwner, error: legacyOwnerError } = await admin.auth.admin.getUserById(legacySkin.user_id);
    if (legacyOwnerError || !legacyOwner.user?.email ||
        legacyOwner.user.email.toLowerCase() !== String(verified.data.customer.email).toLowerCase()) {
      return new Response("Payment customer does not match account", { status: 400 });
    }
    const { data: legacyUpdated, error: legacyUpdateError } = await admin.from("profile_skin_purchases")
      .update({ status: "successful", paid_at: verified.data.paid_at || new Date().toISOString() })
      .eq("id", legacySkin.id).eq("status", "pending").select("id").maybeSingle();
    if (legacyUpdateError) throw legacyUpdateError;
    return new Response(legacyUpdated ? "Legacy skin purchase processed" : "Already processed", { status: 200 });
  } catch (error) {
    console.error("paystack-webhook:", error);
    return new Response("Webhook processing failed", { status: 500 });
  }
});