import re
import urllib.request
from html import unescape
from pathlib import Path


SOURCE_URL = "https://bigfuture.collegeboard.org/colleges"
ROOT = Path(__file__).resolve().parents[1]
OUTPUT_PATH = ROOT / "main/ios/App/InstitutionDirectory.swift"


def fetch_html() -> str:
    request = urllib.request.Request(
        SOURCE_URL,
        headers={
            "User-Agent": "Mozilla/5.0"
        },
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read().decode("utf-8", errors="replace")


def extract_names(html: str) -> list[str]:
    matches = re.findall(r">([^<>]+)</a>", html)
    names: list[str] = []
    skip_values = {
        "College Search",
        "Back to Top",
        "Export Directory",
    }

    for raw in matches:
        name = unescape(raw).strip()
        if not name or name in skip_values:
            continue
        if len(name) == 1 and name.isalpha():
            continue
        if name.startswith("Saved College"):
            continue
        names.append(name)

    deduped = sorted(set(names))
    return deduped


def write_swift_file(names: list[str]) -> None:
    with OUTPUT_PATH.open("w", encoding="utf-8") as file:
        file.write("import Foundation\n\n")
        file.write("enum InstitutionDirectory {\n")
        file.write("    static let schools: [String] = [\n")
        for name in names:
            escaped = name.replace("\\", "\\\\").replace("\"", "\\\"")
            file.write(f"        \"{escaped}\",\n")
        file.write("    ]\n")
        file.write("}\n")


def main() -> None:
    html = fetch_html()
    names = extract_names(html)
    write_swift_file(names)
    print(f"Wrote {len(names)} institutions to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
