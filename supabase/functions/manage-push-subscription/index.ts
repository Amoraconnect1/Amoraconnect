import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app",
  "http://localhost:4173",
  "http://127.0.0.1:4173"
]);
const allowedPushHosts = new Set([
  "fcm.googleapis.com",
  "updates.push.services.mozilla.com",
  "push.services.mozilla.com",
  "web.push.apple.com"
]);

function respond(body: Record<string, unknown>, status: number, origin: string | null) {
  const headers = new Headers({ "Content-Type": "application/json", "Vary": "Origin" });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Headers", "authorization, apikey, content-type, x-client-info");
    headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  return new Response(JSON.stringify(body), { status, headers });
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
  if (!token) return respond({ error: "Please sign in first." }, 401, origin);

  const url = Deno.env.get("SUPABASE_URL");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !anon || !service) return respond({ error: "Push subscription service is not configured." }, 503, origin);

  const userClient = createClient(url, anon, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: `Bearer ${token}` } }
  });
  const { data: authData, error: authError } = await userClient.auth.getUser(token);
  if (authError || !authData.user) return respond({ error: "Your session expired. Sign in again." }, 401, origin);

  let body: Record<string, unknown>;
  try {
    const rawBody = await req.text();
    if (rawBody.length > 8192) return respond({ error: "Request body is too large." }, 413, origin);
    const parsedBody: unknown = JSON.parse(rawBody);
    if (!parsedBody || typeof parsedBody !== "object" || Array.isArray(parsedBody)) {
      return respond({ error: "Invalid request body." }, 400, origin);
    }
    body = parsedBody as Record<string, unknown>;
  } catch {
    return respond({ error: "Invalid request body." }, 400, origin);
  }
  const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });

  if (body.action === "remove") {
    const endpoint = typeof body.endpoint === "string" ? body.endpoint : "";
    if (endpoint.length < 20 || endpoint.length > 2048) return respond({ error: "Invalid push endpoint." }, 400, origin);
    const { error } = await admin.from("amora_push_subscriptions")
      .delete().eq("user_id", authData.user.id).eq("endpoint", endpoint);
    if (error) return respond({ error: "Could not remove this device subscription." }, 500, origin);
    return respond({ ok: true, message: "This device has been disconnected from push alerts." }, 200, origin);
  }

  if (body.action !== "save" || !body.subscription || typeof body.subscription !== "object" || Array.isArray(body.subscription)) {
    return respond({ error: "Unsupported subscription action." }, 400, origin);
  }
  const sub = body.subscription as Record<string, unknown>;
  const endpoint = typeof sub.endpoint === "string" ? sub.endpoint : "";
  let parsed: URL;
  try { parsed = new URL(endpoint); } catch { return respond({ error: "Invalid push endpoint." }, 400, origin); }
  if (
    parsed.protocol !== "https:" ||
    !allowedPushHosts.has(parsed.hostname) ||
    parsed.username !== "" ||
    parsed.password !== "" ||
    (parsed.port !== "" && parsed.port !== "443") ||
    endpoint.length < 20 ||
    endpoint.length > 2048
  ) {
    return respond({ error: "This browser push provider is not supported." }, 400, origin);
  }
  const keys = sub.keys as Record<string, unknown> | undefined;
  const p256dh = typeof keys?.p256dh === "string" ? keys.p256dh : "";
  const authKey = typeof keys?.auth === "string" ? keys.auth : "";
  const base64UrlKey = /^[A-Za-z0-9_-]+$/;
  if (
    p256dh.length < 20 || p256dh.length > 256 || !base64UrlKey.test(p256dh) ||
    authKey.length < 8 || authKey.length > 256 || !base64UrlKey.test(authKey)
  ) {
    return respond({ error: "The browser returned an invalid push subscription." }, 400, origin);
  }

  const { data: existing, error: lookupError } = await admin.from("amora_push_subscriptions")
    .select("user_id").eq("endpoint", endpoint).maybeSingle();
  if (lookupError) return respond({ error: "Could not verify this device subscription." }, 500, origin);
  if (existing && existing.user_id !== authData.user.id) {
    return respond({ error: "This device subscription is already linked to another account. Disconnect it there first." }, 409, origin);
  }

  if (!existing) {
    const { count, error: countError } = await admin.from("amora_push_subscriptions")
      .select("id", { count: "exact", head: true })
      .eq("user_id", authData.user.id);
    if (countError) return respond({ error: "Could not check this account's device limit." }, 500, origin);
    if ((count ?? 0) >= 20) {
      return respond({ error: "This account already has the maximum number of registered devices. Remove an old device first." }, 429, origin);
    }
  }

  const expiration = typeof sub.expirationTime === "number" && Number.isFinite(sub.expirationTime)
    ? Math.trunc(sub.expirationTime) : null;
  const userAgent = (req.headers.get("user-agent") || "").slice(0, 512);
  const subscriptionRow = {
    user_id: authData.user.id, endpoint, p256dh, auth_key: authKey,
    expiration_time: expiration, user_agent: userAgent,
    updated_at: new Date().toISOString(), last_seen_at: new Date().toISOString()
  };

  // Avoid an upsert race that could transfer an endpoint between accounts.
  // Insert is attempted only when no row exists; a unique conflict is re-read
  // and accepted only when the endpoint still belongs to this authenticated user.
  if (existing?.user_id === authData.user.id) {
    const { data: updated, error: updateError } = await admin.from("amora_push_subscriptions")
      .update(subscriptionRow)
      .eq("user_id", authData.user.id)
      .eq("endpoint", endpoint)
      .select("id")
      .maybeSingle();
    if (updateError || !updated) {
      return respond({ error: "Could not securely update this device subscription." }, 500, origin);
    }
  } else {
    const { error: insertError } = await admin.from("amora_push_subscriptions").insert(subscriptionRow);
    if (insertError) {
      const { data: conflict, error: conflictError } = await admin.from("amora_push_subscriptions")
        .select("user_id")
        .eq("endpoint", endpoint)
        .maybeSingle();
      if (conflictError || !conflict) return respond({ error: "Could not verify this device subscription." }, 500, origin);
      if (conflict.user_id !== authData.user.id) {
        return respond({ error: "This device subscription is already linked to another account. Disconnect it there first." }, 409, origin);
      }
      const { data: updated, error: updateError } = await admin.from("amora_push_subscriptions")
        .update(subscriptionRow)
        .eq("user_id", authData.user.id)
        .eq("endpoint", endpoint)
        .select("id")
        .maybeSingle();
      if (updateError || !updated) {
        return respond({ error: "Could not securely update this device subscription." }, 500, origin);
      }
    }
  }

  return respond({ ok: true, message: "This device is registered for Amora push alerts." }, 200, origin);
});
