#!/usr/bin/env python3

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse


ROOT = Path(__file__).resolve().parents[1]
OFFICIAL_PATHS_DIR = ROOT / "data/official_secondary_paths"
REFERENCE_SEED_FILE = ROOT / "docs/supabase-reference-seed.sql"
ALLOWED_PATH_TYPES = {"minor", "certificate", "graduate"}
INSTITUTION_ROW_PATTERNS = (
    re.compile(r"\((?:-?\d+|null), '((?:[^']|'')+)'\)"),
    re.compile(r"\('((?:[^']|'')+)'\)"),
)

WEAK_SOURCE_PATTERNS = (
    "selector.aspx",
    "/browse/",
    "/azindex/",
)
NON_CERTIFICATE_HINTS = (
    "license",
    "licensure",
    "apprentice",
    "apprenticeship",
    "endorsement",
    "training",
    "academy",
    "post",
    "cdl",
)
DISCONTINUED_HINTS = (
    "discontinued",
    "suspended",
    "archived",
    "teach-out",
    "moratorium",
    "not currently offered",
    "paused",
)


@dataclass
class Finding:
    severity: str
    file_path: Path
    message: str


def sql_unescape(value: str) -> str:
    return value.replace("''", "'")


def load_seed_institutions() -> set[str]:
    sql = REFERENCE_SEED_FILE.read_text(encoding="utf-8")
    institutions: set[str] = set()
    for pattern in INSTITUTION_ROW_PATTERNS:
        institutions.update(sql_unescape(match.group(1)) for match in pattern.finditer(sql))
    return institutions


def slugify(value: str) -> str:
    value = value.lower()
    value = re.sub(r"[^a-z0-9]+", "-", value)
    return value.strip("-")


def normalize_whitespace(value: str) -> str:
    return re.sub(r"\s+", " ", value.strip())


def iter_target_files(paths: list[str]) -> list[Path]:
    if not paths:
        return sorted(OFFICIAL_PATHS_DIR.glob("*.json"))

    resolved: list[Path] = []
    for raw_path in paths:
        path = Path(raw_path).resolve()
        if path.is_dir():
            resolved.extend(sorted(path.glob("*.json")))
        else:
            resolved.append(path)
    return resolved


def is_school_owned_source(url: str) -> bool:
    host = urlparse(url).netloc.lower()
    if not host:
        return False

    blocked_hosts = {
        "wikipedia.org",
        "www.wikipedia.org",
        "reddit.com",
        "www.reddit.com",
        "facebook.com",
        "www.facebook.com",
        "instagram.com",
        "www.instagram.com",
        "linkedin.com",
        "www.linkedin.com",
    }
    return not any(host == blocked or host.endswith(f".{blocked}") for blocked in blocked_hosts)


def validate_file(path: Path, seed_institutions: set[str]) -> list[Finding]:
    findings: list[Finding] = []

    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:
        return [Finding("error", path, f"JSON parse failed: {exc}")]

    if not isinstance(data, list):
        return [Finding("error", path, "File must contain a JSON list of source blocks.")]

    expected_slug = path.stem
    seen_labels_by_type: dict[str, dict[str, str]] = {}

    for index, block in enumerate(data, start=1):
        if not isinstance(block, dict):
            findings.append(Finding("error", path, f"Block {index} is not a JSON object."))
            continue

        required_keys = {"institution_name", "path_type", "source", "labels"}
        missing = required_keys - set(block.keys())
        if missing:
            findings.append(Finding("error", path, f"Block {index} is missing keys: {sorted(missing)}"))
            continue

        institution_name = block["institution_name"]
        path_type = block["path_type"]
        source = block["source"]
        labels = block["labels"]

        if not isinstance(institution_name, str) or not institution_name.strip():
            findings.append(Finding("error", path, f"Block {index} has an invalid institution_name."))
            continue

        if institution_name not in seed_institutions:
            findings.append(
                Finding("error", path, f"Block {index} institution_name is not present in docs/supabase-reference-seed.sql: {institution_name}")
            )

        actual_slug = slugify(institution_name)
        if actual_slug != expected_slug:
            findings.append(
                Finding("warning", path, f"Filename slug '{expected_slug}' does not match institution_name slug '{actual_slug}'.")
            )

        if path_type not in ALLOWED_PATH_TYPES:
            findings.append(
                Finding("error", path, f"Block {index} uses unsupported path_type '{path_type}'.")
            )

        if not isinstance(source, str) or not source.startswith(("http://", "https://")):
            findings.append(Finding("error", path, f"Block {index} has an invalid source URL."))
        else:
            if not is_school_owned_source(source):
                findings.append(Finding("error", path, f"Block {index} source does not look school-owned: {source}"))
            lowered_source = source.lower()
            if any(pattern in lowered_source for pattern in WEAK_SOURCE_PATTERNS):
                findings.append(Finding("warning", path, f"Block {index} uses a broad or weak source page: {source}"))

        if not isinstance(labels, list) or not labels:
            findings.append(Finding("error", path, f"Block {index} labels must be a non-empty list."))
            continue

        label_map = seen_labels_by_type.setdefault(path_type, {})
        for label in labels:
            if not isinstance(label, str) or not normalize_whitespace(label):
                findings.append(Finding("error", path, f"Block {index} contains an empty or invalid label."))
                continue

            normalized = normalize_whitespace(label)
            if normalized != label:
                findings.append(Finding("warning", path, f"Block {index} label has extra whitespace: '{label}'"))

            key = normalized.casefold()
            if key in label_map:
                findings.append(
                    Finding("error", path, f"Duplicate label within path_type '{path_type}': '{label}' and '{label_map[key]}'")
                )
            else:
                label_map[key] = label

            lowered_label = normalized.casefold()
            if path_type == "certificate" and any(hint in lowered_label for hint in NON_CERTIFICATE_HINTS):
                findings.append(
                    Finding("warning", path, f"Certificate label may be misclassified or non-academic: '{label}'")
                )
            if any(hint in lowered_label for hint in DISCONTINUED_HINTS):
                findings.append(
                    Finding("warning", path, f"Label may represent a discontinued or paused option: '{label}'")
                )

    return findings


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Validate official secondary path school JSON files."
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Optional JSON files or directories to validate. Defaults to data/official_secondary_paths/.",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Exit non-zero on warnings as well as errors.",
    )
    args = parser.parse_args()

    seed_institutions = load_seed_institutions()
    files = iter_target_files(args.paths)
    if not files:
        print("No files found to validate.", file=sys.stderr)
        return 1

    findings: list[Finding] = []
    for path in files:
        findings.extend(validate_file(path, seed_institutions))

    error_count = sum(1 for finding in findings if finding.severity == "error")
    warning_count = sum(1 for finding in findings if finding.severity == "warning")

    for finding in findings:
        print(f"[{finding.severity.upper()}] {finding.file_path}: {finding.message}")

    print(
        f"Validated {len(files)} file(s): {error_count} error(s), {warning_count} warning(s)."
    )

    if error_count:
        return 1
    if args.strict and warning_count:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
