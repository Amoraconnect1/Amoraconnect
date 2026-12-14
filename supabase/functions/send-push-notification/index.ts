import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const pageByType: Record<string, string> = {
  new_match: "discover",
  new_message: "messages",
  moment_like: "moments",
  moment_comment: "moments",
  community_post: "communities",
  event_rsvp: "events",
  event_cancelled: "events",
  music_share: "music-discovery"
};

function json(body: Record<string, unknown>, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" }
  });
}

function constantTimeEqual(left: string, right: string) {
  if (left.length !== right.length) return false;
  let mismatch = 0;
  for (let i = 0; i < left.length; i++) mismatch |= left.charCodeAt(i) ^ right.charCodeAt(i);
  return mismatch === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "Method not allowed." }, 405);

  const expectedSecret = Deno.env.get("AMORA_PUSH_WEBHOOK_SECRET") || "";
  const suppliedSecret = req.headers.get("x-amora-push-secret") || "";
  if (expectedSecret.length < 32 || !constantTimeEqual(suppliedSecret, expectedSecret)) {
    return json({ error: "Unauthorized webhook." }, 401);
  }

  const vapidPublic = Deno.env.get("VAPID_PUBLIC_KEY") || "";
  const vapidPrivate = Deno.env.get("VAPID_PRIVATE_KEY") || "";
  const vapidSubject = Deno.env.get("VAPID_SUBJECT") || "";
  const url = Deno.env.get("SUPABASE_URL") || "";
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  if (!vapidPublic || !vapidPrivate || !vapidSubject || !url || !service) {
    return json({ error: "Web Push sender secrets are not configured." }, 503);
  }

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return json({ error: "Invalid webhook payload." }, 400); }
  const record = (body.record && typeof body.record === "object" ? body.record : body) as Record<string, unknown>;
  const notificationId = typeof record.id === "string" ? record.id : "";
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(notificationId)) {
    return json({ error: "A valid notification record is required." }, 400);
  }

  const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: notification, error: notificationError } = await admin
    .from("notifications").select("id,user_id,type").eq("id", notificationId).maybeSingle();
  if (notificationError) return json({ error: "Could not load notification." }, 500);
  if (!notification?.user_id) return json({ ok: true, skipped: "notification_not_found" }, 200);

  const { data: subscriptions, error: subscriptionsError } = await admin
    .from("amora_push_subscriptions")
    .select("id,endpoint,p256dh,auth_key")
    .eq("user_id", notification.user_id);
  if (subscriptionsError) return json({ error: "Could not load device subscriptions." }, 500);
  if (!subscriptions?.length) return json({ ok: true, sent: 0, expired: 0 }, 200);

  webpush.setVapidDetails(vapidSubject, vapidPublic, vapidPrivate);
  const page = pageByType[String(notification.type)] || "notifications";
  const payload = JSON.stringify({
    title: "Amora update",
    body: "You have a new notification. Open Amora to see what's new.",
    page,
    tag: "amora-" + notificationId
  });

  let sent = 0;
  let expired = 0;
  const failures: string[] = [];
  for (const subscription of subscriptions) {
    try {
      await webpush.sendNotification({
        endpoint: subscription.endpoint,
        keys: { p256dh: subscription.p256dh, auth: subscription.auth_key }
      }, payload, { TTL: 60 * 60, urgency: "normal" });
      sent++;
    } catch (error) {
      const statusCode = Number((error as { statusCode?: number })?.statusCode || 0);
      if (statusCode === 404 || statusCode === 410) {
        const { error: removeError } = await admin.from("amora_push_subscriptions")
          .delete().eq("id", subscription.id);
        if (removeError) failures.push("expired_subscription_cleanup_failed");
        else expired++;
      } else {
        failures.push(statusCode ? "push_provider_" + statusCode : "push_delivery_failed");
      }
    }
  }

  return json({ ok: failures.length === 0, sent, expired, failed: failures.length, failures: [...new Set(failures)] }, failures.length ? 502 : 200);
});
