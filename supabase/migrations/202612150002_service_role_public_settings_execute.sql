-- Allow trusted Edge Functions using service_role to read the same safe feature flags.
-- The function exposes only public feature availability, never private admin settings.
grant execute on function public.get_amora_public_settings() to service_role;
