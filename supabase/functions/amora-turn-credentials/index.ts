import { createClient } from "npm:@supabase/supabase-js@2";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app"
]);

function headers(origin: string | null) {
  const allowed = !origin || allowedOrigins.has(origin);
  return {
    "Access-Control-Allow-Origin": origin && allowed ? origin : "https://amoraconnect1.github.io",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
    "Content-Type": "application/json",
    "Cache-Control": "no-store"
  };
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const cors = headers(origin);

  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) {
      return new Response(JSON.stringify({ error: "Origin not allowed." }), { status: 403, headers: cors });
    }
    return new Response("ok", { headers: cors });
  }
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), { status: 405, headers: cors });
  }
  if (origin && !allowedOrigins.has(origin)) {
    return new Response(JSON.stringify({ error: "Origin not allowed." }), { status: 403, headers: cors });
  }

  // The gateway validates the JWT signature. Verify that it belongs to a real
  // signed-in member rather than accepting the public anon API key as a user.
  const authorization = req.headers.get("Authorization") || "";
  const tokenMatch = authorization.match(/^Bearer\s+(.+)$/i);
  if (!tokenMatch) {
    return new Response(JSON.stringify({ error: "Please sign in to use video calling." }), { status: 401, headers: cors });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!supabaseUrl || !anonKey) {
    return new Response(JSON.stringify({ error: "Authentication service is unavailable." }), { status: 503, headers: cors });
  }

  const authClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });
  const { data: userData, error: userError } = await authClient.auth.getUser(tokenMatch[1]);
  if (userError || !userData.user?.id) {
    return new Response(JSON.stringify({ error: "Your session is invalid. Please sign in again." }), { status: 401, headers: cors });
  }

  // TURN key material remains server-side; only short-lived ICE credentials
  // are returned to authenticated members.
  const turnKeyId = Deno.env.get("TURN_KEY_ID");
  const turnKeySecret = Deno.env.get("TURN_KEY_API_TOKEN");
  if (!turnKeyId || !turnKeySecret) {
    return new Response(JSON.stringify({
      error: "TURN relay has not been configured for this Amora environment."
    }), { status: 503, headers: cors });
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
        body: JSON.stringify({ ttl: 21600 })
      }
    );

    if (!upstream.ok) {
      console.error("Cloudflare TURN credential request failed:", upstream.status);
      return new Response(JSON.stringify({ error: "TURN credentials are temporarily unavailable." }), {
        status: 502, headers: cors
      });
    }

    const result = await upstream.json();
    if (!Array.isArray(result?.iceServers) || result.iceServers.length === 0) {
      return new Response(JSON.stringify({ error: "TURN provider returned an invalid ICE configuration." }), {
        status: 502, headers: cors
      });
    }

    return new Response(JSON.stringify({ iceServers: result.iceServers }), {
      status: 200, headers: cors
    });
  } catch (error) {
    console.error("Amora TURN credential service error:", error);
    return new Response(JSON.stringify({ error: "TURN credentials are temporarily unavailable." }), {
      status: 502, headers: cors
    });
  }
});
