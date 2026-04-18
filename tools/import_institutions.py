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
ROOT = Path(__file__).resolve().parents[1]
OUTPUT_PATH = ROOT / "main/ios/App/InstitutionDirectory.swift"

STATE_NAMES = {
    "AL": "Alabama",
    "AK": "Alaska",
    "AZ": "Arizona",
    "AR": "Arkansas",
    "CA": "California",
    "CO": "Colorado",
    "CT": "Connecticut",
    "DE": "Delaware",
    "DC": "District of Columbia",
    "FL": "Florida",
    "GA": "Georgia",
    "HI": "Hawaii",
    "ID": "Idaho",
    "IL": "Illinois",
    "IN": "Indiana",
    "IA": "Iowa",
    "KS": "Kansas",
    "KY": "Kentucky",
    "LA": "Louisiana",
    "ME": "Maine",
    "MD": "Maryland",
    "MA": "Massachusetts",
    "MI": "Michigan",
    "MN": "Minnesota",
    "MS": "Mississippi",
    "MO": "Missouri",
    "MT": "Montana",
    "NE": "Nebraska",
    "NV": "Nevada",
    "NH": "New Hampshire",
    "NJ": "New Jersey",
    "NM": "New Mexico",
    "NY": "New York",
    "NC": "North Carolina",
    "ND": "North Dakota",
    "OH": "Ohio",
    "OK": "Oklahoma",
    "OR": "Oregon",
    "PA": "Pennsylvania",
    "RI": "Rhode Island",
    "SC": "South Carolina",
    "SD": "South Dakota",
    "TN": "Tennessee",
    "TX": "Texas",
    "UT": "Utah",
    "VT": "Vermont",
    "VA": "Virginia",
    "WA": "Washington",
    "WV": "West Virginia",
    "WI": "Wisconsin",
    "WY": "Wyoming",
    "PR": "Puerto Rico",
    "VI": "U.S. Virgin Islands",
    "GU": "Guam",
    "MP": "Northern Mariana Islands",
    "AS": "American Samoa",
    "FM": "Federated States of Micronesia",
    "MH": "Marshall Islands",
    "PW": "Palau",
}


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


def build_cities_by_state(records: list[InstitutionRecord]) -> dict[str, list[str]]:
    cities_by_state: dict[str, set[str]] = {}

    for record in records:
        state_name = STATE_NAMES.get(record.state, record.state)
        city = record.city.strip()
        if not state_name or not city:
            continue

        cities_by_state.setdefault(state_name, set()).add(city)

    return {
        state_name: sorted(cities, key=str.casefold)
        for state_name, cities in sorted(cities_by_state.items(), key=lambda item: item[0].casefold())
    }


def escape_swift_string(value: str) -> str:
    return value.replace("\\", "\\\\").replace("\"", "\\\"")


def write_swift_file(names: list[str], cities_by_state: dict[str, list[str]]) -> None:
    with OUTPUT_PATH.open("w", encoding="utf-8") as file:
        file.write("import Foundation\n\n")
        file.write("enum InstitutionDirectory {\n")
        file.write('    static let source = "U.S. Department of Education College Scorecard API (active institutions)"\n')
        file.write("    static let schools: [String] = [\n")
        for name in names:
            file.write(f"        \"{escape_swift_string(name)}\",\n")
        file.write("    ]\n")
        file.write("\n")
        file.write("    static let citiesByState: [String: [String]] = [\n")
        for state_name, cities in cities_by_state.items():
            file.write(f"        \"{escape_swift_string(state_name)}\": [\n")
            for city in cities:
                file.write(f"            \"{escape_swift_string(city)}\",\n")
            file.write("        ],\n")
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
    cities_by_state = build_cities_by_state(institutions)
    write_swift_file(display_names, cities_by_state)
    print(f"Wrote {len(display_names)} institutions to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
