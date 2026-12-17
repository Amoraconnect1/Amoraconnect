import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const allowedOrigins = new Set([
  "https://amoraconnect1.github.io",
  "https://amoraconnect.vercel.app",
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
    const rawBody = await req.text();
    if (rawBody.length > 4096) return response({ error: "Deletion confirmation is too large." }, 413, origin);
    const parsedBody: unknown = JSON.parse(rawBody);
    if (!parsedBody || typeof parsedBody !== "object" || Array.isArray(parsedBody)) {
      return response({ error: "Invalid deletion confirmation." }, 400, origin);
    }
    body = parsedBody as Record<string, unknown>;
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

  // Lock member uploads before enumerating media. The database lock uses the same
  // transaction advisory lock as upload policies, so in-flight uploads finish first
  // and new uploads are denied until deletion succeeds or the lock is cancelled.
  const deletionRequestId = crypto.randomUUID();
  const cancelDeletionLock = async () => {
    try {
      const { error } = await admin.rpc("amora_cancel_account_deletion", {
        p_user_id: user.id,
        p_request_id: deletionRequestId
      });
      if (error) console.error("Could not release account deletion lock:", error);
      return !error;
    } catch (error) {
      console.error("Could not release account deletion lock:", error);
      return false;
    }
  };

  const renewDeletionLock = async () => {
    const { data, error } = await admin.rpc("amora_renew_account_deletion", {
      p_user_id: user.id,
      p_request_id: deletionRequestId
    });
    if (error || data !== true) {
      throw new Error("DELETION_LOCK_RENEWAL_FAILED");
    }
  };

  let lockStarted = false;
  try {
    const { data, error } = await admin.rpc("amora_begin_account_deletion", {
      p_user_id: user.id,
      p_request_id: deletionRequestId
    });
    if (error) {
      const unlocked = await cancelDeletionLock();
      return response({
        error: unlocked
          ? "Amora could not safely prepare account deletion. No account data was deleted."
          : "Amora could not prepare account deletion or release its temporary upload lock. Please contact support."
      }, 503, origin);
    }
    lockStarted = data === true;
  } catch (error) {
    const unlocked = await cancelDeletionLock();
    console.error("Could not begin account deletion:", error);
    return response({
      error: unlocked
        ? "Amora could not safely prepare account deletion. No account data was deleted."
        : "Amora could not prepare account deletion or release its temporary upload lock. Please contact support."
    }, 503, origin);
  }

  if (!lockStarted) {
    return response({ error: "An account deletion is already being processed. If you did not start it, contact support." }, 409, origin);
  }

  try {
    const ownedObjects: Array<{ bucket_id: string; name: string }> = [];
    const pageSize = 500;
    for (let offset = 0; ; offset += pageSize) {
      await renewDeletionLock();
      const { data, error } = await admin.rpc("amora_list_owned_storage_objects", {
        p_user_id: user.id
      }).range(offset, offset + pageSize - 1);
      if (error) throw new Error("STORAGE_INVENTORY_FAILED");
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
        await renewDeletionLock();
        const { error } = await admin.storage.from(bucketId).remove(names.slice(index, index + 100));
        if (error) throw new Error("STORAGE_CLEANUP_FAILED");
      }
    }

    await renewDeletionLock();
    const { error: deleteError } = await admin.auth.admin.deleteUser(user.id, false);
    if (deleteError) {
      const unlocked = await cancelDeletionLock();
      return response({
        error: unlocked
          ? "Amora could not complete account deletion. Your account is still active; please retry or contact support."
          : "Amora could not complete account deletion and could not release the upload lock. Your account is still active; please contact support."
      }, 409, origin);
    }
  } catch (error) {
    const unlocked = await cancelDeletionLock();
    console.error("delete-account cleanup failed:", error);
    return response({
      error: unlocked
        ? "Amora could not safely finish account deletion. Your account is still active; please retry or contact support."
        : "Amora could not finish account deletion or release the upload lock. Your account is still active; please contact support."
    }, 503, origin);
  }

  return response({
    ok: true,
    message: "Your Amora account has been deleted. Membership and skin payment audit records were retained without your account link. Completed purchases are not refunded."
  }, 200, origin);
});

function reauthStatus() {
  return 403;
}
