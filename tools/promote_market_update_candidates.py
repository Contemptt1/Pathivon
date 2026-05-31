#!/usr/bin/env python3

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CANDIDATE_DIR = ROOT / "data/market_update_candidates"
LIVE_DIR = ROOT / "data/market_updates"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Promote reviewed market update candidates into the live market_updates source directory."
    )
    parser.add_argument("--slug", action="append", default=[], help="Candidate slug to promote. Repeat as needed.")
    parser.add_argument("--all", action="store_true", help="Promote all candidates marked review_status=reviewed.")
    return parser.parse_args()


def load_candidate(path: Path) -> dict:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(payload, dict):
        raise ValueError(f"{path} must contain one JSON object.")
    return payload


def validate_candidate(path: Path, payload: dict) -> None:
    if payload.get("review_status") != "reviewed":
        raise ValueError(
            f"{path.name} has review_status={payload.get('review_status')!r}; mark it as 'reviewed' before promotion."
        )

    required_fields = [
        "slug",
        "update_type",
        "ingestion_source",
        "source_name",
        "source_url",
        "title",
        "summary",
        "pathivon_takeaway",
        "published_at",
        "is_featured",
        "is_active",
        "tags",
    ]

    for field in required_fields:
        if field not in payload:
            raise ValueError(f"{path.name} missing required field {field!r}")


def promote(path: Path) -> Path:
    payload = load_candidate(path)
    validate_candidate(path, payload)

    promoted_payload = dict(payload)
    promoted_payload["review_status"] = "promoted"
    promoted_payload["promoted_at"] = datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

    live_path = LIVE_DIR / path.name
    live_path.write_text(json.dumps(promoted_payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    payload["review_status"] = "promoted"
    payload["promoted_at"] = promoted_payload["promoted_at"]
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return live_path


def main() -> None:
    args = parse_args()
    LIVE_DIR.mkdir(parents=True, exist_ok=True)

    candidate_paths: list[Path] = []
    if args.all:
        for path in sorted(CANDIDATE_DIR.glob("*.json")):
            payload = load_candidate(path)
            if payload.get("review_status") == "reviewed":
                candidate_paths.append(path)
    else:
        if not args.slug:
            raise ValueError("Provide --slug or use --all.")
        for slug in args.slug:
            candidate_paths.append(CANDIDATE_DIR / f"{slug}.json")

    if not candidate_paths:
        print("No candidate files selected for promotion.")
        return

    promoted = 0
    for path in candidate_paths:
        if not path.exists():
            raise FileNotFoundError(f"Missing candidate file: {path}")
        live_path = promote(path)
        promoted += 1
        print(f"Promoted {path.name} -> {live_path}")

    print(f"Promotion complete. {promoted} candidate file(s) promoted.")


if __name__ == "__main__":
    main()
