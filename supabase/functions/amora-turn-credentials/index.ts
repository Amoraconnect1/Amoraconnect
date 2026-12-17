import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app"
]);

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function json(body: Record<string, unknown>, status: number, origin: string | null) {
  const headers = new Headers({
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
    "Vary": "Origin"
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Headers", "authorization, x-client-info, apikey, content-type");
    headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  return new Response(JSON.stringify(body), { status, headers });
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (origin && !allowedOrigins.has(origin)) {
    return json({ error: "Origin not allowed." }, 403, null);
  }
  if (req.method === "OPTIONS") return json({ ok: true }, 200, origin);
  if (req.method !== "POST") return json({ error: "Method not allowed." }, 405, origin);

  const authorization = req.headers.get("Authorization") || "";
  const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json({ error: "Please sign in to use voice/video calling." }, 401, origin);

  const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") || "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return json({ error: "Call credential service is not configured." }, 503, origin);
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const { data: userData, error: userError } = await authClient.auth.getUser(token);
  const userId = userData?.user?.id;
  if (userError || !userId) {
    return json({ error: "Your session is invalid. Please sign in again." }, 401, origin);
  }

  let body: Record<string, unknown>;
  try {
    const rawBody = await req.text();
    if (rawBody.length > 2048) return json({ error: "Call context payload is too large." }, 413, origin);
    const parsedBody: unknown = JSON.parse(rawBody);
    if (!parsedBody || typeof parsedBody !== "object" || Array.isArray(parsedBody)) {
      return json({ error: "Invalid call context." }, 400, origin);
    }
    body = parsedBody as Record<string, unknown>;
  } catch {
    return json({ error: "Invalid call context." }, 400, origin);
  }

  const contextType = body.contextType;
  const contextId = typeof body.contextId === "string" ? body.contextId : "";
  const partnerId = typeof body.partnerId === "string" ? body.partnerId : "";
  if (
    (contextType !== "conversation" && contextType !== "speed_date") ||
    !UUID_RE.test(contextId) ||
    !UUID_RE.test(partnerId) ||
    partnerId === userId
  ) {
    return json({ error: "A valid call context and partner are required." }, 400, origin);
  }

  const turnKeyId = Deno.env.get("TURN_KEY_ID") || "";
  const turnKeySecret = Deno.env.get("TURN_KEY_API_TOKEN") || "";
  if (!turnKeyId || !turnKeySecret) {
    return json({ error: "TURN relay has not been configured for this Amora environment." }, 503, origin);
  }

  // The caller identity is derived from the verified bearer token. The client
  // cannot choose the user ID passed to the reservation/authorization RPC.
  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const { error: reservationError } = await admin.rpc("reserve_amora_turn_credentials", {
    p_user_id: userId,
    p_context_type: contextType,
    p_context_id: contextId,
    p_partner_id: partnerId
  });

  if (reservationError) {
    if (reservationError.code === "42501") {
      return json({ error: "You are not an active participant in this call." }, 403, origin);
    }
    if (reservationError.code === "22023") {
      return json({ error: "Invalid call context." }, 400, origin);
    }
    if ((reservationError.message || "").includes("Too many call credential requests")) {
      return json({ error: "Too many call connection attempts. Please wait a moment and try again." }, 429, origin);
    }
    console.error("TURN authorization reservation failed:", reservationError.code || "unknown");
    return json({ error: "Call authorization is temporarily unavailable." }, 503, origin);
  }

  try {
    const upstream = await fetch(
      `https://rtc.live.cloudflare.com/v1/turn/keys/${encodeURIComponent(turnKeyId)}/credentials/generate-ice-servers`,
      {
        method: "POST",
        headers: {
          "Authorization": `Bearer ${turnKeySecret}`,
          "Content-Type": "application/json"
        },
        body: JSON.stringify({ ttl: 3600 })
      }
    );

    if (!upstream.ok) {
      console.error("Cloudflare TURN credential request failed:", upstream.status);
      return json({ error: "TURN credentials are temporarily unavailable." }, 502, origin);
    }

    const result = await upstream.json();
    if (!Array.isArray(result?.iceServers) || result.iceServers.length === 0) {
      return json({ error: "TURN provider returned an invalid ICE configuration." }, 502, origin);
    }

    return json({ iceServers: result.iceServers }, 200, origin);
  } catch (error) {
    console.error("Amora TURN credential service error:", error);
    return json({ error: "TURN credentials are temporarily unavailable." }, 502, origin);
  }
});
