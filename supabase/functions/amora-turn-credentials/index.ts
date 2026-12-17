import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app",
  "http://localhost:4173",
  "http://127.0.0.1:4173"
]);

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function response(
  body: Record<string, unknown>,
  status: number,
  origin: string | null,
  extraHeaders: Record<string, string> = {}
) {
  const headers = new Headers({
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
    "Vary": "Origin",
    ...extraHeaders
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
    if (origin && !allowedOrigins.has(origin)) {
      return response({ error: "Origin not allowed." }, 403, null);
    }
    return response({ ok: true }, 200, origin);
  }

  if (req.method !== "POST") {
    return response({ error: "Method not allowed." }, 405, origin);
  }
  if (origin && !allowedOrigins.has(origin)) {
    return response({ error: "Origin not allowed." }, 403, null);
  }

  const authorization = req.headers.get("Authorization") || "";
  const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) {
    return response({ error: "Please sign in to use video calling." }, 401, origin);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return response({ error: "Video calling is not configured for this Amora environment." }, 503, origin);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const { data: userData, error: userError } = await userClient.auth.getUser(token);
  const userId = userData.user?.id;
  if (userError || !userId) {
    return response({ error: "Your session is invalid. Please sign in again." }, 401, origin);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return response({ error: "Invalid request body." }, 400, origin);
  }

  const conversationId = typeof body.conversationId === "string"
    ? body.conversationId.trim()
    : "";
  if (!UUID_PATTERN.test(conversationId)) {
    return response({ error: "A valid conversation ID is required." }, 400, origin);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });

  // This service-role-only RPC rechecks match participation, two-way blocks,
  // maintenance mode and an atomic per-user request limit before TURN is called.
  const { data: authorizationStatus, error: authorizationError } = await admin.rpc(
    "authorize_amora_turn_credentials",
    { p_user_id: userId, p_conversation_id: conversationId }
  );
  if (authorizationError) {
    console.error("TURN authorization check failed:", authorizationError.code || "database_error");
    return response({ error: "Video calling authorization is temporarily unavailable." }, 503, origin);
  }

  if (authorizationStatus !== "allowed") {
    if (authorizationStatus === "rate_limited") {
      return response(
        { error: "Too many video-call credential requests. Please wait before trying again." },
        429,
        origin,
        { "Retry-After": "300" }
      );
    }
    if (authorizationStatus === "maintenance") {
      return response({ error: "Video calling is temporarily unavailable during maintenance." }, 503, origin);
    }
    if (authorizationStatus === "invalid_request") {
      return response({ error: "A valid conversation is required." }, 400, origin);
    }
    return response({ error: "A current, unblocked match is required for video calling." }, 403, origin);
  }

  const turnKeyId = Deno.env.get("TURN_KEY_ID");
  const turnKeySecret = Deno.env.get("TURN_KEY_API_TOKEN");
  if (!turnKeyId || !turnKeySecret) {
    return response({ error: "TURN relay has not been configured for this Amora environment." }, 503, origin);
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
        body: JSON.stringify({ ttl: 3600 }),
        signal: AbortSignal.timeout(8000)
      }
    );

    if (!upstream.ok) {
      console.error("Cloudflare TURN credential request failed:", upstream.status);
      return response({ error: "TURN credentials are temporarily unavailable." }, 502, origin);
    }

    const result = await upstream.json();
    if (!Array.isArray(result?.iceServers) || result.iceServers.length === 0) {
      return response({ error: "TURN provider returned an invalid ICE configuration." }, 502, origin);
    }

    return response({ iceServers: result.iceServers }, 200, origin);
  } catch (error) {
    console.error("Amora TURN credential service error:", error);
    return response({ error: "TURN credentials are temporarily unavailable." }, 502, origin);
  }
});
