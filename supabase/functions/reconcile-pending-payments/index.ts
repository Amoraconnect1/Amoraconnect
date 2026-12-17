import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app",
  "http://localhost:4173",
  "http://127.0.0.1:4173"
]);

function respond(body: Record<string, unknown>, status: number, origin: string | null) {
  const headers = new Headers({
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
    "Vary": "Origin"
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Headers", "authorization, apikey, content-type, x-client-info");
    headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  return new Response(JSON.stringify(body), { status, headers });
}

type PaystackData = {
  status?: string;
  reference?: string;
  amount?: number | string;
  currency?: string;
  paid_at?: string | null;
  customer?: { email?: string | null };
};

type VerifyResult =
  | { kind: "terminal"; data: PaystackData }
  | { kind: "transient" }
  | { kind: "invalid" };

async function verifyPaystack(reference: string, secret: string): Promise<VerifyResult> {
  try {
    const response = await fetch(
      `https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`,
      {
        headers: { Authorization: `Bearer ${secret}` },
        signal: AbortSignal.timeout(8000)
      }
    );
    if (!response.ok) return { kind: "transient" };
    const payload = await response.json() as { status?: boolean; data?: PaystackData };
    if (!payload?.status || !payload?.data) return { kind: "transient" };
    if (String(payload.data.reference || "") !== reference) return { kind: "invalid" };
    const status = String(payload.data.status || "").toLowerCase();
    if (status !== "success" && status !== "failed" && status !== "abandoned") {
      return { kind: "transient" };
    }
    return { kind: "terminal", data: payload.data };
  } catch {
    return { kind: "transient" };
  }
}

function isTerminalFailure(data: PaystackData) {
  const status = String(data.status || "").toLowerCase();
  return status === "failed" || status === "abandoned";
}

async function ownerEmailMatches(admin: ReturnType<typeof createClient>, userId: string, providerEmail: unknown) {
  if (typeof providerEmail !== "string" || !providerEmail.trim()) return false;
  const { data, error } = await admin.auth.admin.getUserById(userId);
  if (error || !data.user?.email) return false;
  return data.user.email.toLowerCase() === providerEmail.toLowerCase();
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) return respond({ error: "Origin not allowed." }, 403, null);
    return respond({ ok: true }, 200, origin);
  }
  if (req.method !== "POST") return respond({ error: "Method not allowed." }, 405, origin);
  if (origin && !allowedOrigins.has(origin)) return respond({ error: "Origin not allowed." }, 403, null);

  const token = (req.headers.get("Authorization") || "").match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return respond({ error: "Please sign in as an Amora administrator." }, 401, origin);

  const url = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const paystackSecret = Deno.env.get("PAYSTACK_SECRET_KEY");
  if (!url || !anonKey || !serviceKey || !paystackSecret) {
    return respond({ error: "Payment reconciliation is not configured." }, 503, origin);
  }

  const userClient = createClient(url, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } }
  });
  const { data: userData, error: userError } = await userClient.auth.getUser(token);
  if (userError || !userData.user) return respond({ error: "Your session is invalid." }, 401, origin);

  const { data: isAdmin, error: adminCheckError } = await userClient.rpc("is_amora_admin");
  if (adminCheckError || isAdmin !== true) return respond({ error: "Administrator access required." }, 403, origin);

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const cutoff = new Date(Date.now() - 10 * 60 * 1000).toISOString();
  const summary = {
    scanned: 0,
    processed: 0,
    failed: 0,
    capturedUnapplied: 0,
    stillPending: 0,
    manualReview: 0,
    errors: 0
  };
  const reviewReferences: string[] = [];

  const { data: memberships, error: membershipQueryError } = await admin
    .from("membership_payments")
    .select("id,user_id,plan,amount_kes,currency,reference,status,created_at")
    .eq("status", "pending")
    .lt("created_at", cutoff)
    .order("created_at", { ascending: true })
    .limit(20);
  if (membershipQueryError) return respond({ error: "Could not read pending membership payments." }, 500, origin);

  const { data: skinAttempts, error: skinAttemptQueryError } = await admin
    .from("profile_skin_payment_attempts")
    .select("id,user_id,skin_id,amount_kes,currency,reference,status,created_at")
    .eq("status", "pending")
    .lt("created_at", cutoff)
    .order("created_at", { ascending: true })
    .limit(20);
  if (skinAttemptQueryError) return respond({ error: "Could not read pending skin payment attempts." }, 500, origin);

  const { data: legacySkins, error: legacySkinQueryError } = await admin
    .from("profile_skin_purchases")
    .select("id,user_id,skin_id,amount_kes,currency,reference,status,created_at")
    .eq("status", "pending")
    .lt("created_at", cutoff)
    .order("created_at", { ascending: true })
    .limit(20);
  if (legacySkinQueryError) return respond({ error: "Could not read legacy pending skin purchases." }, 500, origin);

  async function verifyAndClassify(reference: string) {
    summary.scanned++;
    const result = await verifyPaystack(reference, paystackSecret);
    if (result.kind === "transient") {
      summary.stillPending++;
      return null;
    }
    if (result.kind === "invalid") {
      summary.manualReview++;
      reviewReferences.push(reference);
      return null;
    }
    return result.data;
  }

  for (const payment of memberships || []) {
    try {
      const data = await verifyAndClassify(payment.reference);
      if (!data) continue;
      if (isTerminalFailure(data)) {
        const { data: changed, error } = await admin.from("membership_payments")
          .update({ status: "failed" })
          .eq("id", payment.id).eq("status", "pending")
          .select("id").maybeSingle();
        if (error) throw error;
        if (changed) summary.failed++;
        continue;
      }

      const expectedKobo = Number(payment.amount_kes) * 100;
      if (payment.currency !== "KES" || Number(data.amount) !== expectedKobo || data.currency !== "KES") {
        summary.manualReview++;
        reviewReferences.push(payment.reference);
        continue;
      }
      if (payment.user_id === null) {
        const { data: changed, error } = await admin.from("membership_payments")
          .update({ status: "captured_unapplied", paid_at: data.paid_at || new Date().toISOString() })
          .eq("id", payment.id).eq("status", "pending").is("user_id", null)
          .select("id").maybeSingle();
        if (error) throw error;
        if (changed) summary.capturedUnapplied++;
        continue;
      }
      if (!await ownerEmailMatches(admin, payment.user_id, data.customer?.email)) {
        summary.manualReview++;
        reviewReferences.push(payment.reference);
        continue;
      }
      const { data: processed, error } = await admin.rpc("process_amora_membership_payment", {
        p_reference: payment.reference,
        p_paid_at: data.paid_at || new Date().toISOString()
      });
      if (error) throw error;
      if (processed) summary.processed++;
    } catch (error) {
      console.error("Membership reconciliation item failed:", payment.reference, error);
      summary.errors++;
    }
  }

  for (const attempt of skinAttempts || []) {
    try {
      const data = await verifyAndClassify(attempt.reference);
      if (!data) continue;
      if (isTerminalFailure(data)) {
        const { data: changed, error } = await admin.from("profile_skin_payment_attempts")
          .update({ status: "failed" })
          .eq("id", attempt.id).eq("status", "pending")
          .select("id").maybeSingle();
        if (error) throw error;
        if (changed) summary.failed++;
        continue;
      }
      if (attempt.skin_id !== "obsidian-diamond" || Number(attempt.amount_kes) !== 70 ||
          attempt.currency !== "KES" || Number(data.amount) !== 7000 || data.currency !== "KES") {
        summary.manualReview++;
        reviewReferences.push(attempt.reference);
        continue;
      }
      if (attempt.user_id && !await ownerEmailMatches(admin, attempt.user_id, data.customer?.email)) {
        summary.manualReview++;
        reviewReferences.push(attempt.reference);
        continue;
      }
      const { data: processed, error } = await admin.rpc("process_amora_skin_payment", {
        p_reference: attempt.reference,
        p_paid_at: data.paid_at || new Date().toISOString()
      });
      if (error) throw error;
      if (processed) summary.processed++;
      else if (attempt.user_id === null) summary.capturedUnapplied++;
    } catch (error) {
      console.error("Skin attempt reconciliation item failed:", attempt.reference, error);
      summary.errors++;
    }
  }

  const legacyReferences = (legacySkins || []).map((purchase) => purchase.reference);
  const { data: linkedAttempts, error: linkedAttemptsError } = legacyReferences.length
    ? await admin.from("profile_skin_payment_attempts")
        .select("reference,status,paid_at")
        .in("reference", legacyReferences)
    : { data: [], error: null };
  if (linkedAttemptsError) return respond({ error: "Could not reconcile legacy skin attempt links." }, 500, origin);
  const linkedAttemptByReference = new Map((linkedAttempts || []).map((attempt) => [attempt.reference, attempt]));

  for (const purchase of legacySkins || []) {
    const linkedAttempt = linkedAttemptByReference.get(purchase.reference);
    if (linkedAttempt) {
      if (["failed","successful","captured_unapplied"].includes(linkedAttempt.status)) {
        const { error } = await admin.from("profile_skin_purchases")
          .update({
            status: linkedAttempt.status,
            paid_at: linkedAttempt.status === 'failed' ? null : linkedAttempt.paid_at
          })
          .eq("id", purchase.id).eq("status", "pending");
        if (error) {
          console.error("Legacy skin summary sync failed:", purchase.reference, error);
          summary.errors++;
        }
      }
      continue;
    }
    try {
      const data = await verifyAndClassify(purchase.reference);
      if (!data) continue;
      if (isTerminalFailure(data)) {
        const { data: changed, error } = await admin.from("profile_skin_purchases")
          .update({ status: "failed" })
          .eq("id", purchase.id).eq("status", "pending")
          .select("id").maybeSingle();
        if (error) throw error;
        if (changed) summary.failed++;
        continue;
      }
      if (purchase.skin_id !== "obsidian-diamond" || Number(purchase.amount_kes) !== 70 ||
          purchase.currency !== "KES" || Number(data.amount) !== 7000 || data.currency !== "KES") {
        summary.manualReview++;
        reviewReferences.push(purchase.reference);
        continue;
      }
      if (purchase.user_id === null) {
        const { data: changed, error } = await admin.from("profile_skin_purchases")
          .update({ status: "captured_unapplied", paid_at: data.paid_at || new Date().toISOString() })
          .eq("id", purchase.id).eq("status", "pending").is("user_id", null)
          .select("id").maybeSingle();
        if (error) throw error;
        if (changed) summary.capturedUnapplied++;
        continue;
      }
      if (!await ownerEmailMatches(admin, purchase.user_id, data.customer?.email)) {
        summary.manualReview++;
        reviewReferences.push(purchase.reference);
        continue;
      }
      const { data: changed, error } = await admin.from("profile_skin_purchases")
        .update({ status: "successful", paid_at: data.paid_at || new Date().toISOString() })
        .eq("id", purchase.id).eq("status", "pending")
        .select("id").maybeSingle();
      if (error) throw error;
      if (changed) summary.processed++;
    } catch (error) {
      console.error("Legacy skin reconciliation item failed:", purchase.reference, error);
      summary.errors++;
    }
  }

  return respond({
    ok: true,
    cutoff,
    batchLimitPerTable: 20,
    summary,
    manualReviewReferences: [...new Set(reviewReferences)]
  }, 200, origin);
});
