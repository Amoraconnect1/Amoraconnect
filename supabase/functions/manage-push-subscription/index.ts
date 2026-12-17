import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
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
    body = await req.json();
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

  if (body.action !== "save" || !body.subscription || typeof body.subscription !== "object") {
    return respond({ error: "Unsupported subscription action." }, 400, origin);
  }

  const sub = body.subscription as Record<string, unknown>;
  const endpoint = typeof sub.endpoint === "string" ? sub.endpoint : "";
  let parsed: URL;
  try {
    parsed = new URL(endpoint);
  } catch {
    return respond({ error: "Invalid push endpoint." }, 400, origin);
  }
  if (parsed.protocol !== "https:" || !allowedPushHosts.has(parsed.hostname) || endpoint.length > 2048) {
    return respond({ error: "This browser push provider is not supported." }, 400, origin);
  }

  const keys = sub.keys as Record<string, unknown> | undefined;
  const p256dh = typeof keys?.p256dh === "string" ? keys.p256dh : "";
  const authKey = typeof keys?.auth === "string" ? keys.auth : "";
  if (p256dh.length < 20 || p256dh.length > 256 || authKey.length < 8 || authKey.length > 256) {
    return respond({ error: "The browser returned an invalid push subscription." }, 400, origin);
  }

  const expiration = typeof sub.expirationTime === "number" && Number.isFinite(sub.expirationTime)
    ? Math.trunc(sub.expirationTime)
    : null;
  if (expiration !== null && expiration <= Date.now()) {
    return respond({ error: "This browser push subscription has expired. Subscribe again to refresh it." }, 400, origin);
  }

  const userAgent = (req.headers.get("user-agent") || "").slice(0, 512);
  const { data: saveStatus, error: saveError } = await admin.rpc("save_amora_push_subscription", {
    p_user_id: authData.user.id,
    p_endpoint: endpoint,
    p_p256dh: p256dh,
    p_auth_key: authKey,
    p_expiration_time: expiration,
    p_user_agent: userAgent
  });

  if (saveError) return respond({ error: "Could not securely save this device subscription." }, 500, origin);
  if (saveStatus === "already_linked") {
    return respond({ error: "This device subscription is already linked to another account. Disconnect it there first." }, 409, origin);
  }
  if (saveStatus !== "saved") {
    return respond({ error: "The browser returned an invalid push subscription." }, 400, origin);
  }

  return respond({ ok: true, message: "This device is registered for Amora push alerts." }, 200, origin);
});
