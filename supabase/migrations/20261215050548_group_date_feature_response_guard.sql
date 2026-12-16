-- When Group Dates are switched off, members may decline existing invites
-- but cannot accept new participation. Hosts can still cancel dates.
begin;
CREATE OR REPLACE FUNCTION public.respond_amora_group_date(p_group_date_id uuid, p_response text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare v_user uuid := auth.uid();
begin
  if not public.is_amora_app_available() then
    raise exception 'Amora is temporarily under maintenance.' using errcode='55000';
  end if;
  if v_user is null then raise exception 'Sign in first.'; end if;
  if p_response not in ('accepted','declined') then raise exception 'Invalid invitation response.'; end if;
  if p_response='accepted' and not public.is_amora_admin()
     and not public.is_amora_feature_enabled('group_dates_enabled') then
    raise exception 'Group Dates are temporarily unavailable.' using errcode='55000';
  end if;
  update public.amora_group_date_members m
  set status = p_response, responded_at = now()
  from public.amora_group_dates d
  where m.group_date_id = d.id
    and m.group_date_id = p_group_date_id
    and m.user_id = v_user
    and m.status = 'invited'
    and d.status = 'planned'
    and d.starts_at > now();
  if not found then raise exception 'This invitation is no longer available.'; end if;
end;
$function$;
commit;
