#!/usr/bin/env python3

from pathlib import Path
import re


ROOT = Path("/Users/lukelemay/Documents/ProjectGrad")
INSTITUTIONS_FILE = ROOT / "main/ios/App/InstitutionDirectory.swift"
STUDENT_MODELS_FILE = ROOT / "main/ios/App/StudentModels.swift"
OUTPUT_FILE = ROOT / "docs/supabase-reference-seed.sql"


def extract_array_block(source: str, marker: str) -> str:
    start = source.index(marker)
    equals_index = source.index("=", start)
    bracket_start = source.index("[", equals_index)
    depth = 0

    for index in range(bracket_start, len(source)):
        character = source[index]
        if character == "[":
            depth += 1
        elif character == "]":
            depth -= 1
            if depth == 0:
                return source[bracket_start:index + 1]

    raise ValueError(f"Could not find closing bracket for {marker!r}")


def extract_strings(array_block: str) -> list[str]:
    return re.findall(r'"((?:[^"\\]|\\.)*)"', array_block)


def sql_escape(value: str) -> str:
    return value.replace("'", "''")


def values_sql(items: list[str]) -> str:
    return ",\n".join(f"  ('{sql_escape(item)}')" for item in items)


def main() -> None:
    institution_source = INSTITUTIONS_FILE.read_text()
    student_models_source = STUDENT_MODELS_FILE.read_text()

    schools = sorted(set(extract_strings(extract_array_block(
        institution_source,
        "static let schools: [String] ="
    ))))

    majors = sorted(set(extract_strings(extract_array_block(
        student_models_source,
        "static let majors ="
    ))))

    sql = f"""delete from public.institutions;

insert into public.institutions (name)
values
{values_sql(schools)}
on conflict (name) do nothing;

insert into public.program_taxonomy (name)
values
{values_sql(majors)}
on conflict (name) do nothing;
"""

    OUTPUT_FILE.write_text(sql)


if __name__ == "__main__":
    main()
