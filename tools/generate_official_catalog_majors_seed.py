#!/usr/bin/env python3

import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OFFICIAL_MAJORS_DIR = ROOT / "data/official_catalog_majors"
AGGREGATE_FILE = ROOT / "data/official_catalog_majors.json"
OUTPUT_FILE = ROOT / "docs/supabase-official-majors-seed.sql"


def sql_escape(value: str) -> str:
    return value.replace("'", "''")


def load_major_groups() -> list[dict]:
    groups: list[dict] = []
    if not OFFICIAL_MAJORS_DIR.exists():
        return groups

    for path in sorted(OFFICIAL_MAJORS_DIR.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(data, list):
            raise ValueError(f"{path} must contain a JSON list.")

        for group in data:
            if not isinstance(group, dict):
                raise ValueError(f"{path} contains a non-object group.")
            groups.append(group)

    return groups


def write_aggregate(groups: list[dict]) -> None:
    AGGREGATE_FILE.write_text(
        json.dumps(groups, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def main() -> None:
    groups = load_major_groups()
    rows: list[str] = []
    seen: set[tuple[str, str, str]] = set()

    for group in groups:
        institution_name = group["institution_name"]
        source = group.get("source", "official-catalog")
        degree_type = group.get("degree_type")
        labels = group.get("labels", [])

        for label in labels:
            normalized_degree_type = str(degree_type or "").casefold()
            key = (institution_name.casefold(), label.casefold(), normalized_degree_type)
            if key in seen:
                continue

            seen.add(key)
            degree_value = "null" if not degree_type else f"'{sql_escape(degree_type)}'"
            rows.append(
                "  ("
                f"'{sql_escape(institution_name)}', "
                f"'{sql_escape(label)}', "
                f"'{sql_escape(source)}', "
                f"{degree_value}"
                ")"
            )

    delete_statement = "delete from public.official_institution_majors;\n\n"
    insert_header = """insert into public.official_institution_majors (
  institution_name,
  major_name,
  source,
  degree_type
)
values
"""

    with OUTPUT_FILE.open("w", encoding="utf-8") as file:
        file.write(delete_statement)
        if rows:
            file.write(insert_header)
            file.write(",\n".join(rows))
            file.write(";\n")
        else:
            file.write("-- No official catalog major rows yet.\n")

    write_aggregate(groups)
    print(f"Wrote {len(rows)} official catalog major rows to {OUTPUT_FILE}")


if __name__ == "__main__":
    main()
