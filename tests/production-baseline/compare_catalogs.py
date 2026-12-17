#!/usr/bin/env python3
"""Compare two schema-only Amora Supabase catalog snapshots.

The report contains schema metadata only. Do not include member rows, credentials,
Auth identities, Storage object paths, or secret values in catalog snapshots.
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any


def stable(value: Any) -> str:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def keyed(items: list[dict], key_fields: tuple[str, ...]) -> dict[str, dict]:
    result: dict[str, dict] = {}
    for item in items:
        key = ".".join(str(item.get(field, "")) for field in key_fields)
        result[key] = item
    return result


def compare_maps(before: dict[str, dict], after: dict[str, dict]) -> dict:
    before_keys, after_keys = set(before), set(after)
    added = sorted(after_keys - before_keys)
    removed = sorted(before_keys - after_keys)
    changed = []
    for key in sorted(before_keys & after_keys):
        if stable(before[key]) != stable(after[key]):
            changed.append({"key": key, "before": before[key], "after": after[key]})
    return {"added": added, "removed": removed, "changed": changed}


def table_map(snapshot: dict) -> dict[str, dict]:
    return keyed(snapshot.get("tables", []), ("schema", "name"))


def nested_map(tables: dict[str, dict], field: str, key_fields: tuple[str, ...]) -> dict[str, dict]:
    values: dict[str, dict] = {}
    for table_key, table in tables.items():
        for item in table.get(field, []):
            nested_key = ".".join(str(item.get(k, "")) for k in key_fields)
            values[f"{table_key}:{nested_key}"] = item
    return values


def compare_table_details(before: dict[str, dict], after: dict[str, dict]) -> dict:
    details: dict[str, dict] = {}
    for field, keys in (
        ("columns", ("name",)),
        ("constraints", ("name",)),
        ("indexes", ("name",)),
        ("policies", ("name",)),
        ("triggers", ("name",)),
        ("grants", ("grantee", "privilege", "grantable")),
        ("column_grants", ("grantee", "privilege", "column", "grantable")),
    ):
        details[field] = compare_maps(
            nested_map(before, field, keys),
            nested_map(after, field, keys),
        )
    rls_before = {k: {"rls_enabled": v.get("rls_enabled"), "rls_forced": v.get("rls_forced")}
                  for k, v in before.items()}
    rls_after = {k: {"rls_enabled": v.get("rls_enabled"), "rls_forced": v.get("rls_forced")}
                 for k, v in after.items()}
    details["rls_state"] = compare_maps(rls_before, rls_after)
    return details


def compare_snapshots(before: dict, after: dict) -> dict:
    before_tables, after_tables = table_map(before), table_map(after)
    before_routines = keyed(before.get("routines", []), ("schema", "name", "identity_arguments"))
    after_routines = keyed(after.get("routines", []), ("schema", "name", "identity_arguments"))
    before_types = keyed(before.get("types", []), ("schema", "name"))
    after_types = keyed(after.get("types", []), ("schema", "name"))
    before_buckets = keyed(before.get("storage_buckets", []), ("id",))
    after_buckets = keyed(after.get("storage_buckets", []), ("id",))
    before_auth_triggers = keyed(before.get("auth_triggers", []), ("name",))
    after_auth_triggers = keyed(after.get("auth_triggers", []), ("name",))

    return {
        "report_version": 1,
        "scope": "schema_metadata_only",
        "baseline": before.get("captured_at") or before.get("snapshot_date") or "unspecified",
        "candidate": after.get("captured_at") or after.get("snapshot_date") or "unspecified",
        "summary": {
            "baseline_tables": len(before_tables),
            "candidate_tables": len(after_tables),
            "baseline_routines": len(before_routines),
            "candidate_routines": len(after_routines),
            "baseline_storage_buckets": len(before_buckets),
            "candidate_storage_buckets": len(after_buckets),
        },
        "tables": compare_maps(before_tables, after_tables),
        "table_details": compare_table_details(before_tables, after_tables),
        "routines": compare_maps(before_routines, after_routines),
        "types": compare_maps(before_types, after_types),
        "storage_buckets": compare_maps(before_buckets, after_buckets),
        "auth_triggers": compare_maps(before_auth_triggers, after_auth_triggers),
        "notes": [
            "A metadata diff is not proof of runtime compatibility or security equivalence.",
            "Policy changes must be reviewed using command, roles, permissive mode, USING and WITH CHECK.",
            "Function changes must be reviewed for body, SECURITY DEFINER, search_path and EXECUTE ACLs.",
            "Storage bucket metadata does not include Storage object contents or prove object-policy safety.",
            "Review each FK delete action and each unique/check/index definition before migration generation.",
        ],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", required=True, help="Baseline schema-only catalog JSON")
    parser.add_argument("--candidate", required=True, help="Candidate schema-only catalog JSON")
    parser.add_argument("--output", help="Write JSON report to this path; stdout if omitted")
    parser.add_argument("--fail-on-diff", action="store_true",
                        help="Exit 1 when any catalog difference is found")
    args = parser.parse_args()

    baseline = json.loads(Path(args.baseline).read_text(encoding="utf-8"))
    candidate = json.loads(Path(args.candidate).read_text(encoding="utf-8"))
    report = compare_snapshots(baseline, candidate)
    rendered = json.dumps(report, indent=2, ensure_ascii=False) + "\n"

    if args.output:
        Path(args.output).write_text(rendered, encoding="utf-8")
    else:
        print(rendered, end="")

    has_diff = any(
        section.get("added") or section.get("removed") or section.get("changed")
        for section in (
            report["tables"], report["routines"], report["types"],
            report["storage_buckets"], report["auth_triggers"],
            *report["table_details"].values(),
        )
    )
    if args.fail_on_diff and has_diff:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
