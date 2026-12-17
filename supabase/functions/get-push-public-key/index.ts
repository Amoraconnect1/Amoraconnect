const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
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

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) return respond({ error: "Origin not allowed." }, 403, null);
    return respond({ ok: true }, 200, origin);
  }
  if (req.method !== "POST") return respond({ error: "Method not allowed." }, 405, origin);
  if (origin && !allowedOrigins.has(origin)) return respond({ error: "Origin not allowed." }, 403, null);

  const publicKey = Deno.env.get("VAPID_PUBLIC_KEY") || "";
  if (!publicKey) return respond({ error: "Push notifications are not configured yet." }, 503, origin);
  if (!/^[A-Za-z0-9_-]{80,100}$/.test(publicKey)) {
    return respond({ error: "Push notification public key is invalid." }, 503, origin);
  }
  return respond({ publicKey }, 200, origin);
});
