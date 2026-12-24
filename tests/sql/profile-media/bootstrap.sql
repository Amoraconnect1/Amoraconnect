\set ON_ERROR_STOP on
\i tests/sql/release-foundation/bootstrap.sql
INSERT INTO auth.users(id) VALUES ('00000000-0000-0000-0000-000000000002');
INSERT INTO public.profiles(id,username,display_name,visibility,is_discoverable)
VALUES
 ('00000000-0000-0000-0000-000000000001','member_a','Member A','private',false),
 ('00000000-0000-0000-0000-000000000002','member_b','Member B','members',true);
