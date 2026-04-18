#!/usr/bin/env python3

import argparse
import json
import re
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
PROGRAM_SEED_FILE = ROOT / "docs/supabase-institution-programs-seed.sql"
OFFICIAL_PATHS_DIR = ROOT / "data/official_secondary_paths"
OUTPUT_JSON_FILE = ROOT / "docs/secondary-path-candidate-queue.json"
OUTPUT_MD_FILE = ROOT / "docs/secondary-path-candidate-queue.md"

PROGRAM_ROW_PATTERN = re.compile(
    r"\s*\('((?:[^']|'')*)',\s*'((?:[^']|'')*)',\s*'((?:[^']|'')*)',\s*(\d+),\s*'((?:[^']|'')*)'\),?$"
)


def sql_unescape(value: str) -> str:
    return value.replace("''", "'")


def normalize_name(value: str) -> str:
    return value.casefold().strip()


@dataclass(frozen=True)
class ProgramRow:
    institution_name: str
    program_name: str
    cip_code: str
    credential_level: int
    credential_title: str


def load_program_rows() -> list[ProgramRow]:
    rows: list[ProgramRow] = []
    for line in PROGRAM_SEED_FILE.read_text(encoding="utf-8").splitlines():
        match = PROGRAM_ROW_PATTERN.match(line)
        if not match:
            continue

        rows.append(
            ProgramRow(
                institution_name=sql_unescape(match.group(1)),
                program_name=sql_unescape(match.group(2)),
                cip_code=sql_unescape(match.group(3)),
                credential_level=int(match.group(4)),
                credential_title=sql_unescape(match.group(5)),
            )
        )

    return rows


def load_covered_institutions() -> set[str]:
    covered: set[str] = set()
    for path in sorted(OFFICIAL_PATHS_DIR.glob("*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        if data:
            covered.add(data[0]["institution_name"])
    return covered


def classify_row(row: ProgramRow) -> set[str]:
    title = row.credential_title.casefold()
    classes: set[str] = set()

    if "certificate" in title or "diploma" in title:
        classes.add("certificate")
    if "post-baccalaureate" in title or "postgraduate" in title or "graduate/professional certificate" in title:
        classes.add("graduate_certificate")
    if "master" in title or "doctoral" in title or "professional degree" in title or "first professional degree" in title:
        classes.add("graduate_degree")
    if "associate" in title or "bachelor" in title:
        classes.add("undergraduate_degree")

    return classes


def build_candidates(limit: int) -> tuple[list[dict], dict]:
    rows = load_program_rows()
    covered = load_covered_institutions()

    by_school: dict[str, list[ProgramRow]] = defaultdict(list)
    for row in rows:
        by_school[row.institution_name].append(row)

    candidates: list[dict] = []
    for institution_name, school_rows in by_school.items():
        if institution_name in covered:
            continue

        distinct_programs = {row.program_name for row in school_rows}
        distinct_cips = {row.cip_code for row in school_rows if row.cip_code}

        certificate_programs: set[str] = set()
        graduate_certificate_programs: set[str] = set()
        graduate_degree_programs: set[str] = set()
        undergraduate_degree_programs: set[str] = set()

        for row in school_rows:
            classes = classify_row(row)
            if "certificate" in classes:
                certificate_programs.add(row.program_name)
            if "graduate_certificate" in classes:
                graduate_certificate_programs.add(row.program_name)
            if "graduate_degree" in classes:
                graduate_degree_programs.add(row.program_name)
            if "undergraduate_degree" in classes:
                undergraduate_degree_programs.add(row.program_name)

        score = (
            len(certificate_programs) * 5
            + len(graduate_certificate_programs) * 6
            + len(graduate_degree_programs) * 2
            + len(undergraduate_degree_programs)
            + min(len(distinct_programs), 60) * 0.25
        )

        reasons: list[str] = []
        if certificate_programs:
            reasons.append(f"{len(certificate_programs)} certificate-like program signals")
        if graduate_certificate_programs:
            reasons.append(f"{len(graduate_certificate_programs)} graduate-certificate signals")
        if graduate_degree_programs:
            reasons.append(f"{len(graduate_degree_programs)} graduate-degree signals")
        if len(distinct_programs) >= 100:
            reasons.append("broad program catalog")

        if score >= 120:
            tier = "high"
        elif score >= 60:
            tier = "medium"
        else:
            tier = "low"

        candidates.append(
            {
                "institution_name": institution_name,
                "score": round(score, 2),
                "priority_tier": tier,
                "distinct_program_count": len(distinct_programs),
                "distinct_cip_count": len(distinct_cips),
                "certificate_signal_count": len(certificate_programs),
                "graduate_certificate_signal_count": len(graduate_certificate_programs),
                "graduate_degree_signal_count": len(graduate_degree_programs),
                "undergraduate_degree_signal_count": len(undergraduate_degree_programs),
                "reasons": reasons,
            }
        )

    ordered = sorted(
        candidates,
        key=lambda item: (
            -item["score"],
            -item["graduate_certificate_signal_count"],
            -item["certificate_signal_count"],
            item["institution_name"].casefold(),
        ),
    )

    summary = {
        "covered_institutions": len(covered),
        "candidate_institutions": len(ordered),
        "limit": limit,
        "top_high_priority_count": sum(1 for item in ordered if item["priority_tier"] == "high"),
    }
    return ordered[:limit], summary


def write_outputs(candidates: list[dict], summary: dict) -> None:
    payload = {
        "summary": summary,
        "candidates": candidates,
    }
    OUTPUT_JSON_FILE.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    lines = [
        "# Secondary Path Candidate Queue",
        "",
        "This file is generated by `tools/generate_secondary_path_candidates.py`.",
        "",
        "It is a prioritization artifact, not production truth.",
        "",
        "## Summary",
        "",
        f"- Covered institutions with accepted official secondary-path files: `{summary['covered_institutions']}`",
        f"- Uncovered institutions with program-signal candidates: `{summary['candidate_institutions']}`",
        f"- Candidate rows emitted in this file: `{len(candidates)}`",
        f"- High-priority candidates in full uncovered set: `{summary['top_high_priority_count']}`",
        "",
        "## Top Candidates",
        "",
        "| Rank | Institution | Tier | Score | Cert Signals | Grad Cert Signals | Grad Degree Signals | Programs |",
        "| --- | --- | --- | ---: | ---: | ---: | ---: | ---: |",
    ]

    for index, candidate in enumerate(candidates, start=1):
        lines.append(
            "| "
            f"{index} | "
            f"{candidate['institution_name']} | "
            f"{candidate['priority_tier']} | "
            f"{candidate['score']} | "
            f"{candidate['certificate_signal_count']} | "
            f"{candidate['graduate_certificate_signal_count']} | "
            f"{candidate['graduate_degree_signal_count']} | "
            f"{candidate['distinct_program_count']} |"
        )

    lines.extend(
        [
            "",
            "## Interpretation",
            "",
            "- Use this queue to choose which schools to research next.",
            "- Higher score means stronger evidence that manual official review is likely to find meaningful certificate or graduate-path coverage.",
            "- This queue does not replace official-source verification, and it should not be imported into production tables directly.",
            "",
        ]
    )

    OUTPUT_MD_FILE.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate a ranked candidate queue for secondary path school research."
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=150,
        help="Number of candidate institutions to emit.",
    )
    args = parser.parse_args()

    candidates, summary = build_candidates(limit=args.limit)
    write_outputs(candidates, summary)
    print(
        f"Wrote {len(candidates)} candidates to {OUTPUT_JSON_FILE} and {OUTPUT_MD_FILE}"
    )


if __name__ == "__main__":
    main()
