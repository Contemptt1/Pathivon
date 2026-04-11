#!/usr/bin/env python3

import json
from pathlib import Path
import re
from typing import Optional, Tuple


ROOT = Path("/Users/lukelemay/Documents/ProjectGrad")
PROGRAM_SEED_FILE = ROOT / "docs/supabase-institution-programs-seed.sql"
OFFICIAL_PATHS_FILE = ROOT / "data/official_secondary_paths.json"
OUTPUT_FILE = ROOT / "docs/supabase-secondary-paths-seed.sql"

ROW_PATTERN = re.compile(
    r"\('((?:[^']|'')*)',\s*'((?:[^']|'')*)',\s*'((?:[^']|'')*)',\s*(\d+),\s*'((?:[^']|'')*)'\)"
)


def sql_unescape(value: str) -> str:
    return value.replace("''", "'")


def sql_escape(value: str) -> str:
    return value.replace("'", "''")


def infer_path_type_and_label(program_name: str, credential_title: str) -> Optional[Tuple[str, str]]:
    lowered_credential = credential_title.lower()

    if "certificate" in lowered_credential or "diploma" in lowered_credential:
        return ("certificate", f"Certificate in {program_name}")

    if "associate" in lowered_credential or "bachelor" in lowered_credential:
        return ("major", f"Alternative major in {program_name}")

    if "master" in lowered_credential or "doctoral" in lowered_credential or "professional" in lowered_credential:
        return ("graduate", f"Graduate path in {program_name}")

    return None


def main() -> None:
    sql = PROGRAM_SEED_FILE.read_text(encoding="utf-8")
    matches = ROW_PATTERN.findall(sql)

    seen: set[tuple[str, str, str]] = set()
    rows: list[str] = []

    for institution_name, program_name, _cip_code, _credential_level, credential_title in matches:
        institution_name = sql_unescape(institution_name)
        program_name = sql_unescape(program_name)
        credential_title = sql_unescape(credential_title)

        inferred = infer_path_type_and_label(program_name, credential_title)
        if inferred is None:
            continue

        path_type, path_label = inferred
        key = (institution_name.casefold(), path_label.casefold(), path_type)
        if key in seen:
            continue

        seen.add(key)
        rows.append(
            "  ("
            f"'{sql_escape(institution_name)}', "
            f"'{sql_escape(path_label)}', "
            f"'{path_type}', "
            "'derived-from-institution-programs'"
            ")"
        )

    if OFFICIAL_PATHS_FILE.exists():
        official_groups = json.loads(OFFICIAL_PATHS_FILE.read_text(encoding="utf-8"))
        for group in official_groups:
            institution_name = group["institution_name"]
            path_type = group["path_type"]
            source = group.get("source", "official-catalog")
            labels = group.get("labels", [])

            for label in labels:
                key = (institution_name.casefold(), label.casefold(), path_type)
                if key in seen:
                    continue

                seen.add(key)
                rows.append(
                    "  ("
                    f"'{sql_escape(institution_name)}', "
                    f"'{sql_escape(label)}', "
                    f"'{path_type}', "
                    f"'{sql_escape(source)}'"
                    ")"
                )

    header = """delete from public.institution_secondary_paths;

insert into public.institution_secondary_paths (
  institution_name,
  path_label,
  path_type,
  source
)
values
"""

    with OUTPUT_FILE.open("w", encoding="utf-8") as file:
        file.write(header)
        file.write(",\n".join(rows))
        file.write(";\n")

    print(f"Wrote {len(rows)} secondary path rows to {OUTPUT_FILE}")


if __name__ == "__main__":
    main()
