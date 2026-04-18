#!/usr/bin/env python3

import argparse
import json
import re
import urllib.request
from pathlib import Path
from typing import Optional


MAJOR_LINK_PATTERN = re.compile(
    r'preview_program\.php\?catoid=\d+&poid=\d+&returnto=\d+">([^<]+)</a>'
)

UTRACK_PATTERN = re.compile(r"\s*\(uTrack Requirements\)\s*$", re.IGNORECASE)
MAJOR_SPLIT_PATTERN = re.compile(r"\s+Major,\s+", re.IGNORECASE)
TRAILING_CONCENTRATION_PATTERN = re.compile(
    r"\s+-\s+(?:.*?Concentration.*|Five-Year.*|Accelerated.*|Pre-Professional.*|Traditional Track|Master of .* Preparatory Track|Honors Concentration.*)$",
    re.IGNORECASE,
)


def fetch_html(url: str) -> str:
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": "Mozilla/5.0",
        },
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read().decode("utf-8", errors="replace")


def normalize_major_label(raw_label: str) -> Optional[str]:
    label = raw_label.strip()

    if " Major," not in label:
        return None
    if " Minor" in label or " Certificate" in label:
        return None

    label = UTRACK_PATTERN.sub("", label)
    label = MAJOR_SPLIT_PATTERN.split(label, maxsplit=1)[0].strip()
    label = TRAILING_CONCENTRATION_PATTERN.sub("", label).strip()

    if not label:
        return None
    return label


def extract_labels(html: str) -> list[str]:
    labels: list[str] = []
    seen: set[str] = set()

    for match in MAJOR_LINK_PATTERN.finditer(html):
        normalized = normalize_major_label(match.group(1))
        if not normalized:
            continue

        key = normalized.casefold()
        if key in seen:
            continue

        seen.add(key)
        labels.append(normalized)

    return labels


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Extract official major labels from an Acalog-style catalog index page."
    )
    parser.add_argument("--institution-name", required=True)
    parser.add_argument("--source-url", required=True)
    parser.add_argument("--degree-type", default="undergraduate")
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    html = fetch_html(args.source_url)
    labels = extract_labels(html)
    payload = [
        {
            "institution_name": args.institution_name,
            "source": args.source_url,
            "degree_type": args.degree_type,
            "labels": labels,
        }
    ]

    output_path = Path(args.output)
    output_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {len(labels)} labels to {output_path}")


if __name__ == "__main__":
    main()
