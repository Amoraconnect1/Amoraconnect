create or replace function public.get_amora_astrology_compatibility(p_user_ids uuid[])
returns table(user_id uuid,zodiac_sign text,is_compatible boolean)
language sql
stable
security definer
set search_path = ''
as $function$
with me as (
  select m.birth_date,
    case
      when (extract(month from m.birth_date)=3 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=4 and extract(day from m.birth_date)<=19) then 'Aries'
      when (extract(month from m.birth_date)=4 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=5 and extract(day from m.birth_date)<=20) then 'Taurus'
      when (extract(month from m.birth_date)=5 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=6 and extract(day from m.birth_date)<=20) then 'Gemini'
      when (extract(month from m.birth_date)=6 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=7 and extract(day from m.birth_date)<=22) then 'Cancer'
      when (extract(month from m.birth_date)=7 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=8 and extract(day from m.birth_date)<=22) then 'Leo'
      when (extract(month from m.birth_date)=8 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=9 and extract(day from m.birth_date)<=22) then 'Virgo'
      when (extract(month from m.birth_date)=9 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=10 and extract(day from m.birth_date)<=22) then 'Libra'
      when (extract(month from m.birth_date)=10 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=11 and extract(day from m.birth_date)<=21) then 'Scorpio'
      when (extract(month from m.birth_date)=11 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=12 and extract(day from m.birth_date)<=21) then 'Sagittarius'
      when (extract(month from m.birth_date)=12 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=1 and extract(day from m.birth_date)<=19) then 'Capricorn'
      when (extract(month from m.birth_date)=1 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=2 and extract(day from m.birth_date)<=18) then 'Aquarius'
      else 'Pisces'
    end as sign
  from public.member_match_profiles m
  join public.private_user_details d on d.user_id=m.user_id
  where m.user_id=(select auth.uid())
    and m.birth_date is not null
    and d.date_of_birth <= (current_date - interval '18 years')::date
), candidates as (
  select p.id,m.birth_date,
    case
      when (extract(month from m.birth_date)=3 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=4 and extract(day from m.birth_date)<=19) then 'Aries'
      when (extract(month from m.birth_date)=4 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=5 and extract(day from m.birth_date)<=20) then 'Taurus'
      when (extract(month from m.birth_date)=5 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=6 and extract(day from m.birth_date)<=20) then 'Gemini'
      when (extract(month from m.birth_date)=6 and extract(day from m.birth_date)>=21) or (extract(month from m.birth_date)=7 and extract(day from m.birth_date)<=22) then 'Cancer'
      when (extract(month from m.birth_date)=7 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=8 and extract(day from m.birth_date)<=22) then 'Leo'
      when (extract(month from m.birth_date)=8 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=9 and extract(day from m.birth_date)<=22) then 'Virgo'
      when (extract(month from m.birth_date)=9 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=10 and extract(day from m.birth_date)<=22) then 'Libra'
      when (extract(month from m.birth_date)=10 and extract(day from m.birth_date)>=23) or (extract(month from m.birth_date)=11 and extract(day from m.birth_date)<=21) then 'Scorpio'
      when (extract(month from m.birth_date)=11 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=12 and extract(day from m.birth_date)<=21) then 'Sagittarius'
      when (extract(month from m.birth_date)=12 and extract(day from m.birth_date)>=22) or (extract(month from m.birth_date)=1 and extract(day from m.birth_date)<=19) then 'Capricorn'
      when (extract(month from m.birth_date)=1 and extract(day from m.birth_date)>=20) or (extract(month from m.birth_date)=2 and extract(day from m.birth_date)<=18) then 'Aquarius'
      else 'Pisces'
    end as sign
  from public.profiles p
  join public.member_match_profiles m on m.user_id=p.id
  join public.private_user_details d on d.user_id=p.id
  where p.id=any(coalesce(p_user_ids,'{}'::uuid[]))
    and p.id<>(select auth.uid())
    and p.is_discoverable=true
    and coalesce(p.incognito_enabled,false)=false
    and p.visibility in ('public','members')
    and m.birth_date is not null
    and d.date_of_birth <= (current_date - interval '18 years')::date
    and not exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=p.id and b.blocked_user_id=(select auth.uid()))
         or (b.blocker_id=(select auth.uid()) and b.blocked_user_id=p.id)
    )
), elements as (
  select c.id,c.sign,
    case when c.sign in ('Aries','Leo','Sagittarius') then 'fire'
         when c.sign in ('Taurus','Virgo','Capricorn') then 'earth'
         when c.sign in ('Gemini','Libra','Aquarius') then 'air'
         else 'water' end as candidate_element,
    case when me.sign in ('Aries','Leo','Sagittarius') then 'fire'
         when me.sign in ('Taurus','Virgo','Capricorn') then 'earth'
         when me.sign in ('Gemini','Libra','Aquarius') then 'air'
         else 'water' end as my_element
  from candidates c cross join me
)
select e.id,e.sign,
  (e.my_element=e.candidate_element
    or (e.my_element in ('fire','air') and e.candidate_element in ('fire','air'))
    or (e.my_element in ('earth','water') and e.candidate_element in ('earth','water'))) as is_compatible
from elements e;
$function$;
