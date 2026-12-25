\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql

CREATE TABLE IF NOT EXISTS storage.buckets (
  id text PRIMARY KEY,
  name text NOT NULL,
  public boolean NOT NULL DEFAULT false,
  file_size_limit bigint,
  allowed_mime_types text[]
);

INSERT INTO public.matches(id,user_a,user_b)
VALUES ('80000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-000000000002');
INSERT INTO public.conversations(id,match_id)
VALUES ('90000000-0000-0000-0000-000000000001',
        '80000000-0000-0000-0000-000000000001');

DROP POLICY IF EXISTS "Matched members can view conversation messages" ON public.messages;
CREATE POLICY "Matched members can view conversation messages"
ON public.messages FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.conversations c
    JOIN public.matches m ON m.id=c.match_id
    WHERE c.id=messages.conversation_id
      AND ((SELECT auth.uid())=m.user_a OR (SELECT auth.uid())=m.user_b)
      AND NOT public.are_users_blocked(m.user_a,m.user_b)
  )
);
DROP POLICY IF EXISTS "Matched members can send conversation messages" ON public.messages;
CREATE POLICY "Matched members can send conversation messages"
ON public.messages FOR INSERT TO authenticated
WITH CHECK (
  sender_id=(SELECT auth.uid())
  AND EXISTS (
    SELECT 1 FROM public.conversations c
    JOIN public.matches m ON m.id=c.match_id
    WHERE c.id=messages.conversation_id
      AND ((SELECT auth.uid())=m.user_a OR (SELECT auth.uid())=m.user_b)
      AND NOT public.are_users_blocked(m.user_a,m.user_b)
  )
);
