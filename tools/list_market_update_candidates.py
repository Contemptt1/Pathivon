#!/usr/bin/env python3

from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CANDIDATE_DIR = ROOT / "data/market_update_candidates"
VALID_STATUSES = {
    "imported_unreviewed",
    "reviewed",
    "promoted",
    "rejected",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="List Pathivon market update candidate files by review status."
    )
    parser.add_argument(
        "--status",
        choices=sorted(VALID_STATUSES),
        help="Only show candidates with this review status.",
    )
    parser.add_argument(
        "--summary-only",
        action="store_true",
        help="Only print status counts.",
    )
    return parser.parse_args()


def load_candidate(path: Path) -> dict:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, dict):
        raise ValueError(f"{path} must contain one JSON object.")
    return payload


def main() -> None:
    args = parse_args()
    paths = sorted(CANDIDATE_DIR.glob("*.json"))
    counts: Counter[str] = Counter()
    rows: list[tuple[str, str, str, str]] = []

    for path in paths:
        payload = load_candidate(path)
        status = payload.get("review_status", "unknown")
        title = payload.get("title", "")
        source_name = payload.get("source_name", "")
        counts[status] += 1

        if args.status and status != args.status:
            continue

        rows.append((status, path.stem, source_name, title))

    print("Candidate status counts:")
    for status in ["imported_unreviewed", "reviewed", "promoted", "rejected", "unknown"]:
        if counts[status]:
            print(f"  {status}: {counts[status]}")

    if args.summary_only:
        return

    if args.status:
        print(f"\nCandidates with status={args.status}:")
    else:
        print("\nAll candidate files:")

    if not rows:
        print("  none")
        return

    for status, slug, source_name, title in rows:
        print(f"- [{status}] {slug}")
        print(f"  source: {source_name}")
        print(f"  title: {title}")


if __name__ == "__main__":
    main()
