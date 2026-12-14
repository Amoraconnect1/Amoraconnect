-- Remove table privileges that bypass row-level security on every public table.
-- Server-side code retains only its required CRUD grants.
begin;

revoke all privileges on all tables in schema public from anon;
revoke truncate, references, trigger, maintain on all tables in schema public
  from authenticated, service_role;

commit;
