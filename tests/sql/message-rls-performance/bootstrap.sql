-- Minimal disposable RLS fixture for the message auth.uid() initPlan optimization.
-- This is a policy-behavior test, not a production schema clone.
CREATE ROLE anon NOLOGIN;
CREATE ROLE authenticated NOLOGIN;

CREATE SCHEMA auth;
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql STABLE
AS $$ SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
GRANT USAGE ON SCHEMA auth TO authenticated;

CREATE TABLE public.matches (
  id uuid PRIMARY KEY,
  user_a uuid NOT NULL,
  user_b uuid NOT NULL
);
CREATE TABLE public.conversations (
  id uuid PRIMARY KEY,
  match_id uuid NOT NULL REFERENCES public.matches(id)
);
CREATE TABLE public.user_blocks (
  blocker_id uuid NOT NULL,
  blocked_user_id uuid NOT NULL,
  PRIMARY KEY(blocker_id,blocked_user_id)
);
CREATE TABLE public.messages (
  id uuid PRIMARY KEY,
  conversation_id uuid NOT NULL REFERENCES public.conversations(id),
  sender_id uuid NOT NULL,
  body text NOT NULL
);
ALTER TABLE public.messages ENABLE ROW LEVEL SECURITY;
GRANT USAGE ON SCHEMA public TO authenticated;
-- The policy subqueries need the same table-level SELECT rights as production.
GRANT SELECT ON public.matches, public.conversations TO authenticated;
GRANT SELECT, INSERT ON public.messages TO authenticated;

CREATE OR REPLACE FUNCTION public.are_users_blocked(user_one uuid,user_two uuid)
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path=''
AS $function$
  select auth.uid() is not null
    and auth.uid() in (user_one,user_two)
    and exists (
      select 1 from public.user_blocks b
      where (b.blocker_id=user_one and b.blocked_user_id=user_two)
         or (b.blocker_id=user_two and b.blocked_user_id=user_one)
    );
$function$;

-- Match the legacy production policy expressions before applying the candidate.
CREATE POLICY "Matched members can read conversation messages"
ON public.messages FOR SELECT TO authenticated
USING (
  exists (
    select 1 from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id=messages.conversation_id
      and (auth.uid()=m.user_a or auth.uid()=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);
CREATE POLICY "Matched members can send conversation messages"
ON public.messages FOR INSERT TO authenticated
WITH CHECK (
  sender_id=auth.uid()
  and exists (
    select 1 from public.conversations c
    join public.matches m on m.id=c.match_id
    where c.id=messages.conversation_id
      and (auth.uid()=m.user_a or auth.uid()=m.user_b)
      and not public.are_users_blocked(m.user_a,m.user_b)
  )
);

INSERT INTO public.matches(id,user_a,user_b) VALUES
('dddddddd-dddd-4ddd-8ddd-ddddddddddd1','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2'),
('dddddddd-dddd-4ddd-8ddd-ddddddddddd2','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','cccccccc-cccc-4ccc-8ccc-ccccccccccc3');
INSERT INTO public.conversations(id,match_id) VALUES
('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1','dddddddd-dddd-4ddd-8ddd-ddddddddddd1'),
('eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2','dddddddd-dddd-4ddd-8ddd-ddddddddddd2');
INSERT INTO public.messages(id,conversation_id,sender_id,body) VALUES
('ffffffff-ffff-4fff-8fff-fffffffffff1','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee1','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1','A to B'),
('ffffffff-ffff-4fff-8fff-fffffffffff2','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeee2','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2','B to C');
