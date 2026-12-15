-- Apply maintenance and Moments feature gates to private object storage.
begin;

drop policy if exists amora_maintenance_gate_storage on storage.objects;
create policy amora_maintenance_gate_storage on storage.objects
 as restrictive for all to authenticated
 using (public.is_amora_app_available())
 with check (public.is_amora_app_available());

drop policy if exists amora_feature_moments_storage on storage.objects;
create policy amora_feature_moments_storage on storage.objects
 as restrictive for all to authenticated
 using (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
 )
 with check (
  bucket_id <> 'moments'
  or public.is_amora_admin()
  or public.is_amora_feature_enabled('moments_enabled')
 );

commit;
