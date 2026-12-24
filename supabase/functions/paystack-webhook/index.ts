import { createClient } from "npm:@supabase/supabase-js@2";
import { createPaystackWebhookHandler } from "./paystack-webhook-handler.ts";

Deno.serve(createPaystackWebhookHandler({
  getEnv: (name) => Deno.env.get(name),
  fetcher: fetch,
  createAdmin: () => {
    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) throw new Error("Supabase service configuration missing");
    return createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
  },
  now: () => new Date().toISOString(),
  logError: (...args) => console.error(...args),
}));
