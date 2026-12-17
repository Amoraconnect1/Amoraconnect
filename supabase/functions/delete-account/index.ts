import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect-git-amora-prelaunch-amoraconnect.vercel.app",
  "http://localhost:4173",
  "http://127.0.0.1:4173"
]);

function response(body: Record<string, unknown>, status: number, origin: string | null) {
  const headers = new Headers({
    "Content-Type": "application/json",
    "Vary": "Origin"
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Headers", "authorization, apikey, content-type, x-client-info, x-retry-count, traceparent, tracestate, baggage");
    headers.set("Access-Control-Allow-Methods", "POST, OPTIONS");
  }
  return new Response(JSON.stringify(body), { status, headers });
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    if (origin && !allowedOrigins.has(origin)) return response({ error: "Origin not allowed." }, 403, null);
    return response({ ok: true }, 200, origin);
  }
  if (req.method !== "POST") return response({ error: "Method not allowed." }, 405, origin);
  if (origin && !allowedOrigins.has(origin)) return response({ error: "Origin not allowed." }, 403, null);

  const authorization = req.headers.get("Authorization") || "";
  const tokenMatch = authorization.match(/^Bearer\s+(.+)$/i);
  if (!tokenMatch) return response({ error: "Sign in again before deleting your account." }, 401, origin);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return response({ error: "Account deletion is not configured yet. No account data was deleted." }, 503, origin);
  }

  const token = tokenMatch[1];
  const userClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
    global: { headers: { Authorization: authorization } }
  });
  const { data: userData, error: userError } = await userClient.auth.getUser(token);
  const user = userData?.user;
  if (userError || !user?.id || !user.email) {
    return response({ error: "Your session could not be verified. Please sign in again." }, 401, origin);
  }

  let claims: Record<string, unknown>;
  try {
    const payload = token.split(".")[1];
    if (!payload) throw new Error("Missing token claims.");
    const normalized = payload.replace(/-/g, "+").replace(/_/g, "/");
    claims = JSON.parse(atob(normalized.padEnd(Math.ceil(normalized.length / 4) * 4, "=")));
  } catch {
    return response({ error: "Your session could not be verified. Please sign in again." }, 401, origin);
  }

  const authTime = Number(claims.auth_time);
  if (!Number.isFinite(authTime) || Date.now() / 1000 - authTime > 10 * 60 || authTime > Date.now() / 1000 + 60) {
    return response({ error: "For your protection, sign in again and retry within 10 minutes." },  reauthStatus(), origin);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return response({ error: "Invalid deletion confirmation." }, 400, origin);
  }
  const typedEmail = typeof body.confirmationEmail === "string" ? body.confirmationEmail.trim().toLowerCase() : "";
  if (body.confirmationPhrase !== "DELETE MY AMORA ACCOUNT" || typedEmail !== user.email.toLowerCase()) {
    return response({ error: "The confirmation phrase or account email did not match." }, 400, origin);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false }
  });

  // Enumerate every owned Storage object first. Fail closed if the ownership
  // lookup is unavailable; never delete the Auth user while owned media remains.
  const ownedObjects: Array<{ bucket_id: string; name: string }> = [];
  const pageSize = 500;
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await admin.rpc("amora_list_owned_storage_objects", {
      p_user_id: user.id
    }).range(offset, offset + pageSize - 1);
    if (error) {
      return response({ error: "Amora could not safely inspect your uploaded media. No account was deleted; please contact support." }, 503, origin);
    }
    const page = (data || []) as Array<{ bucket_id: string; name: string }>;
    ownedObjects.push(...page);
    if (page.length < pageSize) break;
  }

  const grouped = new Map<string, string[]>();
  for (const object of ownedObjects) {
    if (!object.bucket_id || !object.name) continue;
    const names = grouped.get(object.bucket_id) || [];
    names.push(object.name);
    grouped.set(object.bucket_id, names);
  }

  for (const [bucketId, names] of grouped) {
    for (let index = 0; index < names.length; index += 100) {
      const { error } = await admin.storage.from(bucketId).remove(names.slice(index, index + 100));
      if (error) {
        return response({ error: "Amora could not finish removing your uploaded media. Your account is still active; please retry or contact support." }, 503, origin);
      }
    }
  }

  // Anonymize moderation records before deleting Auth. This preserves the
  // report category/status/timestamps without retaining either participant ID,
  // free-text details, reviewer identity or moderator notes.
  const { error: reportAnonymizeError } = await admin.rpc("amora_anonymize_member_reports", {
    p_user_id: user.id
  });
  if (reportAnonymizeError) {
    console.error("Report anonymization failed:", reportAnonymizeError.code || "unknown");
    return response({ error: "Amora could not safely anonymize moderation history. Your account is still active; please contact support." }, 503, origin);
  }

  const { error: deleteError } = await admin.auth.admin.deleteUser(user.id, false);
  if (deleteError) {
    return response({ error: "Amora could not complete account deletion. Your account is still active; please contact support." }, 409, origin);
  }

  return response({
    ok: true,
    message: "Your Amora account has been deleted. Eligible payment audit records were retained without your account link. Completed purchases are not refunded."
  }, 200, origin);
});

function reauthStatus() {
  return 403;
}
