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
  try {
    const rawBody = await req.text();
    if (rawBody.length > 8192) return json({ error: "Webhook payload is too large." }, 413);
    const parsedBody: unknown = JSON.parse(rawBody);
    if (!parsedBody || typeof parsedBody !== "object" || Array.isArray(parsedBody)) {
      return json({ error: "Invalid webhook payload." }, 400);
    }
    body = parsedBody as Record<string, unknown>;
  } catch {
    return json({ error: "Invalid webhook payload." }, 400);
  }
  const recordValue = body.record;
  if (recordValue !== undefined && (!recordValue || typeof recordValue !== "object" || Array.isArray(recordValue))) {
    return json({ error: "Invalid webhook notification record." }, 400);
  }
  const record = (recordValue || body) as Record<string, unknown>;
  const notificationId = typeof record.id === "string" ? record.id : "";
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(notificationId)) {
    return json({ error: "A valid notification record is required." }, 400);
  }

  const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: platformSettings, error: platformSettingsError } = await admin.rpc("get_amora_public_settings");
  if (platformSettingsError) return json({ error: "Could not load platform settings." }, 500);
  if (platformSettings?.maintenance_mode === true) {
    return json({ ok: true, sent: 0, skipped: "maintenance_mode" }, 200);
  }
  const { data: notification, error: notificationError } = await admin
    .from("notifications").select("id,user_id,type").eq("id", notificationId).maybeSingle();
  if (notificationError) return json({ error: "Could not load notification." }, 500);
  if (!notification?.user_id) return json({ ok: true, skipped: "notification_not_found" }, 200);

  // Respect each member's notification categories and quiet hours before sending push.
  const { data: preferences, error: preferencesError } = await admin
    .from("member_notification_preferences")
    .select("likes_matches,messages,moments,community_activity,music_discovery,product_updates,group_notifications,quiet_hours_enabled,quiet_hours_start,quiet_hours_end,quiet_hours_timezone")
    .eq("user_id", notification.user_id)
    .maybeSingle();
  if (preferencesError) return json({ error: "Could not load notification preferences." }, 500);

  const type = String(notification.type || "");
  const featureKey = type === "new_match" ? "discover_enabled"
    : type === "moment_like" || type === "moment_comment" ? "moments_enabled"
    : type === "community_post" || type === "community_join" ? "communities_enabled"
    : type === "event_rsvp" || type === "event_cancelled" ? "events_enabled"
    : type === "music_share" ? "music_enabled"
    : type.startsWith("group_") || type.startsWith("group_date") ? "group_dates_enabled"
    : null;
  if (featureKey && platformSettings?.[featureKey] === false) {
    return json({ ok: true, sent: 0, skipped: "feature_disabled" }, 200);
  }
  let preferenceKey = "product_updates";
  if (type === "new_match") preferenceKey = "likes_matches";
  else if (type === "new_message") preferenceKey = "messages";
  else if (type === "moment_like" || type === "moment_comment") preferenceKey = "moments";
  else if (["community_post","community_join","event_rsvp","event_cancelled"].includes(type)) preferenceKey = "community_activity";
  else if (type === "music_share") preferenceKey = "music_discovery";
  else if (type.startsWith("group_") || type.startsWith("group_date")) preferenceKey = "group_notifications";

  // Match the settings UI defaults: all social categories on, product updates off.
  const defaultEnabled = preferenceKey !== "product_updates";
  const preferenceValues: Record<string, unknown> = preferences || {};
  const categoryValue = preferenceValues[preferenceKey];
  const categoryEnabled = typeof categoryValue === "boolean"
    ? categoryValue
    : defaultEnabled;
  if (!categoryEnabled) {
    return json({ ok: true, sent: 0, skipped: "category_disabled" }, 200);
  }

  if (preferences?.quiet_hours_enabled === true) {
    const start = typeof preferences.quiet_hours_start === "string" ? preferences.quiet_hours_start : "22:00";
    const end = typeof preferences.quiet_hours_end === "string" ? preferences.quiet_hours_end : "08:00";
    const timezone = typeof preferences.quiet_hours_timezone === "string" ? preferences.quiet_hours_timezone : "UTC";
    const validTime = (value: string) => /^([01]\d|2[0-3]):[0-5]\d$/.test(value);
    if (validTime(start) && validTime(end) && start !== end) {
      let localMinutes = 0;
      try {
        const parts = new Intl.DateTimeFormat("en-GB", {
          timeZone: timezone, hour: "2-digit", minute: "2-digit", hourCycle: "h23"
        }).formatToParts(new Date());
        const hour = Number(parts.find(part => part.type === "hour")?.value || 0);
        const minute = Number(parts.find(part => part.type === "minute")?.value || 0);
        localMinutes = hour * 60 + minute;
      } catch {
        return json({ error: "Member quiet-hours timezone is invalid." }, 500);
      }
      const [startHour,startMinute] = start.split(":").map(Number);
      const [endHour,endMinute] = end.split(":").map(Number);
      const startMinutes = startHour * 60 + startMinute;
      const endMinutes = endHour * 60 + endMinute;
      const inQuietHours = startMinutes < endMinutes
        ? localMinutes >= startMinutes && localMinutes < endMinutes
        : localMinutes >= startMinutes || localMinutes < endMinutes;
      if (inQuietHours) return json({ ok: true, sent: 0, skipped: "quiet_hours" }, 200);
    }
  }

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
