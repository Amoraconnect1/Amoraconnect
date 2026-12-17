-- Disposable fixture for production notification compatibility drafts.
create table public.notifications (
  id bigint generated always as identity primary key,
  user_id uuid not null,
  type text not null,
  title text not null,
  body text not null,
  match_id uuid not null,
  created_at timestamptz not null default now(),
  constraint notifications_type_check check (type = 'new_match')
);
create unique index notifications_one_match_notice
  on public.notifications(user_id, match_id, type);
insert into public.notifications(user_id,type,title,body,match_id)
values ('00000000-0000-0000-0000-000000000001','new_match','Existing match','Existing row remains valid','00000000-0000-0000-0000-000000000010');
