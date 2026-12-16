#!/usr/bin/env python3
"""Build a disposable PostgreSQL baseline from a read-only Supabase catalog snapshot.

This reconstructs schema metadata only. It never copies production rows, credentials,
Auth identities, Storage objects, or secrets. It is a compatibility harness and not
a replacement for a managed Supabase branch or an actual pg_dump restore.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path


def qi(value: str) -> str:
    return '"' + value.replace('"', '""') + '"'


def ql(value: str) -> str:
    return "'" + value.replace("'", "''") + "'"


def arr(values: list[str] | None) -> str:
    if values is None:
        return "NULL"
    return "ARRAY[" + ", ".join(ql(v) for v in values) + "]::text[]"


def function_signature(routine: dict) -> str:
    raw = routine.get("identity_arguments") or ""
    arg_types = []
    for argument in raw.split(",") if raw else []:
        parts = argument.strip().split(None, 1)
        if not parts:
            continue
        arg_types.append(parts[-1])
    args = ", ".join(arg_types)
    return f"{qi(routine['schema'])}.{qi(routine['name'])}({args})"


def role_name(value: str) -> str:
    return "PUBLIC" if value.lower() in ("public", "") else qi(value)


def build(snapshot: dict) -> str:
    out: list[str] = []
    add = out.append
    add("-- GENERATED FILE: do not edit by hand.")
    add("-- Reconstructed from schema-only production catalog metadata.")
    add("BEGIN;")
    add("""
DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN
    CREATE ROLE service_role NOLOGIN BYPASSRLS;
  END IF;
END
$roles$;
""")
    for schema in ("auth", "private", "storage"):
        add(f"CREATE SCHEMA IF NOT EXISTS {qi(schema)};")

    for typ in snapshot.get("types", []):
        if typ.get("kind") == "enum":
            labels = ", ".join(ql(v) for v in typ["labels"])
            add(f"CREATE TYPE {qi(typ['schema'])}.{qi(typ['name'])} AS ENUM ({labels});")

    # Minimal Auth API contract required by the production foreign keys and signup trigger.
    add("""
CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  email text,
  raw_user_meta_data jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql STABLE
AS $function$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$function$;
CREATE OR REPLACE FUNCTION storage.foldername(p_name text)
RETURNS text[]
LANGUAGE sql IMMUTABLE
AS $function$
  SELECT string_to_array(p_name, '/')
$function$;
GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA storage TO authenticated, service_role;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
""")

    tables = snapshot["tables"]
    table_by_key = {(t["schema"], t["name"]): t for t in tables}

    # Create all base tables before adding foreign keys, policies, routines or triggers.
    for table in tables:
        if table.get("kind") == "v":
            continue
        defs = []
        for col in table["columns"]:
            name = qi(col["name"])
            typ = col["type"]
            part = f"{name} {typ}"
            generated = col.get("generated") or ""
            identity = col.get("identity") or ""
            if generated:
                expression = col.get("default")
                if not expression:
                    raise ValueError(f"Missing generated expression: {table['schema']}.{table['name']}.{col['name']}")
                part += f" GENERATED ALWAYS AS ({expression}) STORED"
            elif identity:
                mode = "ALWAYS" if identity == "a" else "BY DEFAULT"
                part += f" GENERATED {mode} AS IDENTITY"
            elif col.get("default") is not None:
                part += f" DEFAULT {col['default']}"
            if col.get("not_null"):
                part += " NOT NULL"
            defs.append(part)
        add(f"CREATE TABLE {qi(table['schema'])}.{qi(table['name'])} (\n  " + ",\n  ".join(defs) + "\n);")

    # Establish every primary/unique key before adding any foreign key. A
    # referenced table may appear later in the snapshot's table ordering.
    for key_phase in (True, False):
        for table in tables:
            if table.get("kind") == "v":
                continue
            for con in table.get("constraints", []):
                is_key = con.get("type") in ("p", "u")
                if is_key != key_phase:
                    continue
                add(
                    f"ALTER TABLE {qi(table['schema'])}.{qi(table['name'])} "
                    f"ADD CONSTRAINT {qi(con['name'])} {con['definition']};"
                )

    # Create routines after tables; all production routines use public/private schemas.
    for routine in snapshot.get("routines", []):
        definition = routine["definition"].strip()
        add(definition if definition.endswith(";") else definition + ";")

    # Restore function EXECUTE ACLs. A NULL proacl means PostgreSQL's default
    # PUBLIC EXECUTE remains in force; explicit ACL arrays are recreated exactly.
    for routine in snapshot.get("routines", []):
        acl = routine.get("acl")
        if acl is None:
            continue
        signature = function_signature(routine)
        add(
            f"REVOKE ALL ON FUNCTION {signature} "
            "FROM PUBLIC, anon, authenticated, service_role;"
        )
        for entry in acl:
            left = entry.split("/", 1)[0]
            grantee, privileges = left.split("=", 1)
            if "X" in privileges and grantee.lower() != "postgres":
                add(f"GRANT EXECUTE ON FUNCTION {signature} TO {role_name(grantee)};")

    # Recreate indexes that are not already backing PRIMARY KEY / UNIQUE constraints.
    for table in tables:
        if table.get("kind") == "v":
            continue
        constraint_indexes = {
            c["name"] for c in table.get("constraints", [])
            if c.get("type") in ("p", "u")
        }
        for index in table.get("indexes", []):
            if index["name"] not in constraint_indexes:
                add(index["definition"] + ";")

    # Restore RLS state and policies after all policy helper functions exist.
    for table in tables:
        if table.get("kind") == "v":
            continue
        full_name = f"{qi(table['schema'])}.{qi(table['name'])}"
        if table.get("rls_enabled"):
            add(f"ALTER TABLE {full_name} ENABLE ROW LEVEL SECURITY;")
        if table.get("rls_forced"):
            add(f"ALTER TABLE {full_name} FORCE ROW LEVEL SECURITY;")

    for table in tables:
        if table.get("kind") == "v":
            continue
        for policy in table.get("policies", []):
            roles = policy.get("roles") or ["public"]
            role_sql = ", ".join("PUBLIC" if r.lower() == "public" else qi(r) for r in roles)
            command = policy.get("command", "ALL").upper()
            permissive = policy.get("permissive", "PERMISSIVE").upper()
            sql = (
                f"CREATE POLICY {qi(policy['name'])} ON {qi(table['schema'])}.{qi(table['name'])} "
                f"AS {permissive} FOR {command} TO {role_sql}"
            )
            if policy.get("using") is not None:
                sql += f" USING ({policy['using']})"
            if policy.get("check") is not None:
                sql += f" WITH CHECK ({policy['check']})"
            add(sql + ";")

    # Restore table and column grants for API roles and service_role.
    for table in tables:
        if table.get("kind") == "v":
            continue
        for grant in table.get("grants", []):
            grantee = grant["grantee"]
            if grantee == "postgres":
                continue
            add(
                f"GRANT {grant['privilege']} ON TABLE {qi(table['schema'])}.{qi(table['name'])} "
                f"TO {role_name(grantee)}" + (" WITH GRANT OPTION" if grant.get("grantable") == "YES" or grant.get("is_grantable") is True else "") + ";"
            )
        grouped: dict[tuple[str, str, bool], list[str]] = {}
        for grant in table.get("column_grants", []):
            grantee = grant["grantee"]
            if grantee == "postgres":
                continue
            grouped.setdefault((grantee, grant["privilege"], grant.get("grantable") == "YES"), []).append(grant["column"])
        for (grantee, privilege, grantable), columns in grouped.items():
            col_sql = ", ".join(qi(v) for v in sorted(set(columns)))
            add(
                f"GRANT {privilege} ({col_sql}) ON TABLE "
                f"{qi(table['schema'])}.{qi(table['name'])} TO {role_name(grantee)}" + (" WITH GRANT OPTION" if grantable else "") + ";"
            )

    # Restore application triggers. Supabase-managed Storage lifecycle
    # triggers are deliberately omitted: this schema-only snapshot does not
    # include the full Storage system catalog (e.g. lifecycle state tables and
    # all dependent routines), so recreating only a subset would be misleading.
    add("-- NOTE: Supabase-managed storage.* triggers are intentionally not reconstructed.")
    for table in tables:
        if table.get("kind") == "v" or table.get("schema") == "storage":
            continue
        for trigger in table.get("triggers", []):
            add(trigger["definition"] + ";")

    # Auth.users is a small stand-in; its actual trigger function body is preserved.
    for trigger in snapshot.get("auth_triggers", []):
        function_definition = trigger["function_definition"].strip()
        add(function_definition if function_definition.endswith(";") else function_definition + ";")
        add(trigger["definition"] + ";")

    # Storage bucket configuration is schema metadata, not member object data.
    for bucket in snapshot.get("storage_buckets", []):
        add(
            "INSERT INTO storage.buckets (id,name,public,file_size_limit,allowed_mime_types) "
            f"VALUES ({ql(bucket['id'])},{ql(bucket['name'])},"
            f"{'true' if bucket.get('public') else 'false'},"
            f"{'NULL' if bucket.get('file_size_limit') is None else int(bucket['file_size_limit'])},"
            f"{arr(bucket.get('allowed_mime_types'))}) "
            "ON CONFLICT (id) DO NOTHING;"
        )

    # Preserve column comments where they explain compatibility-sensitive fields.
    for table in tables:
        for col in table["columns"]:
            if col.get("comment"):
                add(
                    f"COMMENT ON COLUMN {qi(table['schema'])}.{qi(table['name'])}.{qi(col['name'])} "
                    f"IS {ql(col['comment'])};"
                )

    add("COMMIT;")
    return "\n".join(out) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--snapshot",
        default="supabase/production/evidence/PRODUCTION_CATALOG_SNAPSHOT_2026-12-16.json",
    )
    parser.add_argument("--output", default="/tmp/amora-production-baseline.sql")
    args = parser.parse_args()
    snapshot = json.loads(Path(args.snapshot).read_text(encoding="utf-8"))
    sql = build(snapshot)
    Path(args.output).write_text(sql, encoding="utf-8")
    print(
        f"Generated schema-only baseline: {len(snapshot['tables'])} tables/views, "
        f"{len(snapshot.get('routines', []))} routines, "
        f"{sum(len(t.get('policies', [])) for t in snapshot['tables'])} RLS policies, "
        f"{len(snapshot.get('auth_triggers', []))} Auth triggers; {len(sql)} SQL characters."
    )


if __name__ == "__main__":
    main()
