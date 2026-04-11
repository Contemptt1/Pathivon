import json
import os
import re
import ssl
import time
import urllib.request
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlencode


PER_PAGE = 100
BASE_URL = "https://api.data.gov/ed/collegescorecard/v1/schools"
DATA_HOME_URL = "https://collegescorecard.ed.gov/data/"
OUTPUT_PATH = Path("/Users/lukelemay/Documents/ProjectGrad/main/ios/App/InstitutionDirectory.swift")


@dataclass(frozen=True)
class InstitutionRecord:
    unitid: int
    name: str
    city: str
    state: str

    @property
    def normalized_name(self) -> str:
        return self.name.casefold()


def resolve_api_key(context: ssl.SSLContext) -> str:
    env_key = os.environ.get("COLLEGE_SCORECARD_API_KEY")
    if env_key:
        return env_key

    request = urllib.request.Request(
        DATA_HOME_URL,
        headers={"User-Agent": "Mozilla/5.0"},
    )

    with urllib.request.urlopen(request, context=context, timeout=60) as response:
        html = response.read().decode("utf-8", errors="replace")

    match = re.search(r'apiKey:"([^"]+)"', html)
    if match:
        return match.group(1)

    return "DEMO_KEY"


def fetch_page(page_num: int, context: ssl.SSLContext, api_key: str) -> dict:
    query = urlencode(
        {
            "api_key": api_key,
            "fields": "id,school.name,school.city,school.state,school.operating",
            "per_page": PER_PAGE,
            "page": page_num,
            "school.operating": 1,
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
            with urllib.request.urlopen(request, context=context, timeout=60) as response:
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

    raise RuntimeError("Failed to fetch institutions")


def build_display_names(records: list[InstitutionRecord]) -> list[str]:
    name_counts = Counter(record.normalized_name for record in records)
    display_names: list[str] = []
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
        display_names.append(display_name)

    return display_names


def write_swift_file(names: list[str]) -> None:
    with OUTPUT_PATH.open("w", encoding="utf-8") as file:
        file.write("import Foundation\n\n")
        file.write("enum InstitutionDirectory {\n")
        file.write('    static let source = "U.S. Department of Education College Scorecard API (active institutions)"\n')
        file.write("    static let schools: [String] = [\n")
        for name in names:
            escaped = name.replace("\\", "\\\\").replace("\"", "\\\"")
            file.write(f"        \"{escaped}\",\n")
        file.write("    ]\n")
        file.write("}\n")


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
            name = (result.get("school.name") or "").strip()
            city = (result.get("school.city") or "").strip()
            state = (result.get("school.state") or "").strip()
            operating = result.get("school.operating")

            if not isinstance(unitid, int) or unitid in seen_unitids:
                continue
            if not name or not state or operating != 1:
                continue

            seen_unitids.add(unitid)
            institutions.append(
                InstitutionRecord(
                    unitid=unitid,
                    name=name,
                    city=city,
                    state=state,
                )
            )

    collect(first_page["results"])

    for page in range(1, pages):
        payload = fetch_page(page, context, api_key)
        collect(payload["results"])
        time.sleep(0.35)

    display_names = build_display_names(institutions)
    write_swift_file(display_names)
    print(f"Wrote {len(display_names)} institutions to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
