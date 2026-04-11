#!/usr/bin/env python3

import json
import re
import ssl
import time
import urllib.request
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlencode

from import_institutions import DATA_HOME_URL, resolve_api_key


PER_PAGE = 50
BASE_URL = "https://api.data.gov/ed/collegescorecard/v1/schools"
REFERENCE_SEED_PATH = Path("/Users/lukelemay/Documents/ProjectGrad/docs/supabase-reference-seed.sql")
PROGRAM_SEED_PATH = Path("/Users/lukelemay/Documents/ProjectGrad/docs/supabase-institution-programs-seed.sql")


@dataclass(frozen=True)
class ProgramRecord:
    cip_code: str
    title: str
    credential_level: int
    credential_title: str


@dataclass(frozen=True)
class InstitutionRecord:
    unitid: int
    name: str
    city: str
    state: str
    programs: tuple[ProgramRecord, ...]

    @property
    def normalized_name(self) -> str:
        return self.name.casefold()


def clean_program_title(value: str) -> str:
    return re.sub(r"\.+$", "", value).strip()


def fetch_page(page_num: int, context: ssl.SSLContext, api_key: str) -> dict:
    query = urlencode(
        {
            "api_key": api_key,
            "fields": "id,school.name,school.city,school.state,school.operating,latest.programs.cip_4_digit",
            "per_page": PER_PAGE,
            "page": page_num,
            "school.operating": 1,
            "keys_nested": "true",
        }
    )
    url = f"{BASE_URL}?{query}"
    delay = 3.0

    for attempt in range(12):
        try:
            request = urllib.request.Request(
                url,
                headers={
                    "Referer": DATA_HOME_URL,
                    "User-Agent": "Mozilla/5.0",
                },
            )
            with urllib.request.urlopen(request, context=context, timeout=90) as response:
                return json.load(response)
        except HTTPError as error:
            if error.code != 429 or attempt == 11:
                raise
            retry_after = error.headers.get("Retry-After")
            if retry_after and retry_after.isdigit():
                time.sleep(float(retry_after))
            else:
                time.sleep(delay)
            delay *= 1.75

    raise RuntimeError("Failed to fetch institution programs")


def build_display_name_map(records: list[InstitutionRecord]) -> dict[int, str]:
    name_counts = Counter(record.normalized_name for record in records)
    display_names: dict[int, str] = {}
    seen: set[str] = set()

    for record in sorted(records, key=lambda value: (value.name.casefold(), value.state, value.city, value.unitid)):
        if name_counts[record.normalized_name] == 1:
            display_name = record.name
        else:
            location = ", ".join(part for part in [record.city, record.state] if part)
            display_name = f"{record.name} ({location or f'UNITID {record.unitid}'})"

        if display_name in seen:
            display_name = f"{display_name} [UNITID {record.unitid}]"

        seen.add(display_name)
        display_names[record.unitid] = display_name

    return display_names


def sql_escape(value: str) -> str:
    return value.replace("'", "''")


def write_chunked_insert(file, header: str, rows: list[str], chunk_size: int = 500) -> None:
    for index in range(0, len(rows), chunk_size):
        chunk = rows[index:index + chunk_size]
        file.write(header)
        file.write("\n")
        file.write(",\n".join(chunk))
        file.write(";\n\n")


def write_reference_seed(records: list[InstitutionRecord], display_name_map: dict[int, str]) -> None:
    taxonomy_by_cip: dict[str, str] = {}
    institution_rows: list[str] = []

    for record in sorted(records, key=lambda value: display_name_map[value.unitid].casefold()):
        display_name = display_name_map[record.unitid]
        institution_rows.append(
            f"  ({record.unitid}, '{sql_escape(display_name)}')"
        )

        for program in record.programs:
            taxonomy_by_cip.setdefault(program.cip_code, program.title)

    taxonomy_rows = [
        f"  ('{sql_escape(cip_code)}', '{sql_escape(title)}')"
        for cip_code, title in sorted(taxonomy_by_cip.items(), key=lambda item: (item[1].casefold(), item[0]))
    ]

    with REFERENCE_SEED_PATH.open("w", encoding="utf-8") as file:
        file.write("delete from public.institution_programs;\n")
        file.write("delete from public.program_taxonomy;\n")
        file.write("delete from public.institutions;\n\n")

        write_chunked_insert(
            file,
            "insert into public.institutions (unitid, name)\nvalues",
            institution_rows,
        )
        file.write(
            "update public.institutions set unitid = null where unitid is not null and unitid < 0;\n\n"
        )

        write_chunked_insert(
            file,
            "insert into public.program_taxonomy (cip_code, name)\nvalues",
            taxonomy_rows,
        )


def write_program_seed(records: list[InstitutionRecord], display_name_map: dict[int, str]) -> None:
    program_rows: list[str] = []
    seen: set[tuple[str, str, int]] = set()

    for record in sorted(records, key=lambda value: display_name_map[value.unitid].casefold()):
        display_name = display_name_map[record.unitid]

        for program in sorted(record.programs, key=lambda value: (value.title.casefold(), value.credential_level, value.cip_code)):
            key = (display_name.casefold(), program.cip_code, program.credential_level)
            if key in seen:
                continue

            seen.add(key)
            program_rows.append(
                "  ("
                f"'{sql_escape(display_name)}', "
                f"'{sql_escape(program.title)}', "
                f"'{sql_escape(program.cip_code)}', "
                f"{program.credential_level}, "
                f"'{sql_escape(program.credential_title)}'"
                ")"
            )

    with PROGRAM_SEED_PATH.open("w", encoding="utf-8") as file:
        write_chunked_insert(
            file,
            "insert into public.institution_programs (\n"
            "  institution_name,\n"
            "  program_name,\n"
            "  cip_code,\n"
            "  credential_level,\n"
            "  credential_title\n"
            ")\nvalues",
            program_rows,
        )


def main() -> None:
    context = ssl.create_default_context()
    api_key = resolve_api_key(context)
    first_page = fetch_page(0, context, api_key)
    total = first_page["metadata"]["total"]
    pages = (total + PER_PAGE - 1) // PER_PAGE

    seen_unitids: set[int] = set()
    institutions: list[InstitutionRecord] = []

    def collect(results: list[dict]) -> None:
        for result in results:
            unitid = result.get("id")
            school = result.get("school") or {}
            latest = result.get("latest") or {}
            programs_container = latest.get("programs") or {}
            programs = programs_container.get("cip_4_digit") or []

            name = (school.get("name") or "").strip()
            city = (school.get("city") or "").strip()
            state = (school.get("state") or "").strip()

            if not isinstance(unitid, int) or unitid in seen_unitids:
                continue
            if not name or not state:
                continue

            seen_unitids.add(unitid)

            deduped_programs: dict[tuple[str, int], ProgramRecord] = {}
            for program in programs:
                cip_code = str(program.get("code") or "").strip()
                title = clean_program_title(str(program.get("title") or ""))
                credential = program.get("credential") or {}
                credential_level = credential.get("level")
                credential_title = str(credential.get("title") or "").strip()

                if not cip_code or not title or not isinstance(credential_level, int) or not credential_title:
                    continue

                deduped_programs[(cip_code, credential_level)] = ProgramRecord(
                    cip_code=cip_code,
                    title=title,
                    credential_level=credential_level,
                    credential_title=credential_title,
                )

            institutions.append(
                InstitutionRecord(
                    unitid=unitid,
                    name=name,
                    city=city,
                    state=state,
                    programs=tuple(deduped_programs.values()),
                )
            )

    collect(first_page["results"])

    for page in range(1, pages):
        payload = fetch_page(page, context, api_key)
        collect(payload["results"])
        if page % 10 == 0 or page == pages - 1:
            print(f"Fetched {page + 1}/{pages} pages...", flush=True)
        time.sleep(0.35)

    display_name_map = build_display_name_map(institutions)
    write_reference_seed(institutions, display_name_map)
    write_program_seed(institutions, display_name_map)
    total_programs = sum(len(record.programs) for record in institutions)
    print(
        f"Wrote {len(institutions)} institutions to {REFERENCE_SEED_PATH} "
        f"and {total_programs} institution programs to {PROGRAM_SEED_PATH}"
    )


if __name__ == "__main__":
    main()
