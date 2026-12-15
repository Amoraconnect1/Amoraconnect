const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json",
  "Cache-Control": "no-store"
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405, headers: corsHeaders
    });
  }

  // Supabase Edge Function JWT verification is enabled at deployment.
  // Keep Cloudflare TURN key material server-side; never return it to the browser.
  const turnKeyId = Deno.env.get("TURN_KEY_ID");
  const turnKeySecret = Deno.env.get("TURN_KEY_API_TOKEN");
  if (!turnKeyId || !turnKeySecret) {
    return new Response(JSON.stringify({
      error: "TURN relay has not been configured for this Amora environment."
    }), { status: 503, headers: corsHeaders });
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
        status: 502, headers: corsHeaders
      });
    }

    const result = await upstream.json();
    if (!Array.isArray(result?.iceServers) || result.iceServers.length === 0) {
      return new Response(JSON.stringify({ error: "TURN provider returned an invalid ICE configuration." }), {
        status: 502, headers: corsHeaders
      });
    }

    return new Response(JSON.stringify({ iceServers: result.iceServers }), {
      status: 200, headers: corsHeaders
    });
  } catch (error) {
    console.error("Amora TURN credential service error:", error);
    return new Response(JSON.stringify({ error: "TURN credentials are temporarily unavailable." }), {
      status: 502, headers: corsHeaders
    });
  }
});
