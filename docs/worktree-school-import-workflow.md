# School Import Worktree Workflow

This project is currently in a majors-first phase.

That means the active completion focus is:

- broad major coverage for schools
- official catalog major overrides where needed

Secondary-path expansion is deferred for now unless explicitly prioritized.

The authoritative design is documented in
`/Users/lukelemay/Documents/ProjectGrad/docs/official-catalog-completion-plan.md`.

## Branch model

- `main`: integration branch
- `school/<slug>`: one branch per school or per small batch
- `codex/school-split-workflow`: initial workflow refactor branch

Examples:

```bash
git branch school/university-of-iowa
git branch school/utah-state-university
git branch school/university-of-kentucky
```

## Worktree setup

From the main repo:

```bash
git worktree add ../ProjectGrad-university-of-iowa school/university-of-iowa
git worktree add ../ProjectGrad-utah-state-university school/utah-state-university
git worktree add ../ProjectGrad-university-of-kentucky school/university-of-kentucky
```

## Candidate discovery

Before assigning new schools, generate a ranked discovery queue:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/generate_secondary_path_candidates.py --limit 150
```

That command reads:

- `/Users/lukelemay/Documents/ProjectGrad/docs/supabase-institution-programs-seed.sql`
- `/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths/*.json`

And writes:

- `/Users/lukelemay/Documents/ProjectGrad/docs/secondary-path-candidate-queue.json`
- `/Users/lukelemay/Documents/ProjectGrad/docs/secondary-path-candidate-queue.md`

Use the generated queue only to prioritize manual research. It is not production
truth and must not be imported directly into Supabase.

## Ownership rules

- Each school worktree should only edit its own school-scoped files.
- For the current phase, that usually means:
  - `data/official_catalog_majors/<slug>.json`
- Keep notes or temporary research scoped to that worktree or to a school-specific
  notes file.
- Do not hand-edit `docs/supabase-secondary-paths-seed.sql`.
- Do not hand-edit `data/official_secondary_paths.json`.

## Research rules for agents

- Use official school-owned sources only.
- Prefer program pages, catalog pages, or official A-Z listings over a generic
  search page.
- If you must use a broad official index page, keep the file reviewable and note
  that the source is broad in your handoff.
- Use the exact `institution_name` already present in
  `docs/supabase-reference-seed.sql`.
- Match the repo schema exactly:

```json
[
  {
    "institution_name": "University of Iowa",
    "path_type": "minor",
    "source": "https://catalog.registrar.uiowa.edu/your-program/your-program.pdf",
    "labels": [
      "Computer Science"
    ]
  }
]
```

## Path type rules

- `minor`: use for official minors only.
- `certificate`: use for academic undergraduate or non-degree certificates that
  the institution itself presents as certificates.
- `graduate`: use for graduate certificates or clearly graduate-only secondary
  paths.
- Do not place licenses, endorsements, apprenticeships, training academies,
  prep tracks, or generic concentrations into `certificate` unless the official
  source explicitly calls them certificates.
- Do not invent new `path_type` values without updating shared logic first.

## Label normalization rules

- Copy labels exactly from the official source, then fix only obvious extraction
  mistakes such as doubled spaces or broken punctuation.
- Do not silently rename programs into a more convenient internal style.
- Remove duplicate labels within the same `path_type`.
- Exclude options clearly marked discontinued, suspended, archived, or not
  currently offered.
- Watch for OCR or scraping mistakes, especially typos, missing punctuation, and
  cut-off titles.

## Worker handoff checklist

Before an agent finishes a school file, it should verify:

- the file parses as JSON
- `institution_name` exactly matches the seed name
- every label comes from an official source
- no duplicate labels exist within a `path_type`
- no obviously wrong bucketed items exist, especially non-certificate items in
  `certificate`
- the source URL is as specific as practical
- the global generated SQL was not edited
- `python3 tools/validate_secondary_paths.py <school-json>` returns no errors

## Recommended worker prompt

Use this prompt pattern when spawning a school worker:

```text
You are working in the ProjectGrad repo on a dedicated school branch/worktree.
Ownership: only modify files for <SCHOOL> inside <WORKTREE_PATH>. You are not
alone in the codebase; do not revert or interfere with edits made by others.

Task: research official catalog majors for <SCHOOL> using official
school-owned sources only when an override is needed.

Create or update:

- <WORKTREE_PATH>/data/official_catalog_majors/<slug>.json

Requirements:
- Use the exact institution_name already present in docs/supabase-reference-seed.sql.
- Treat catalog majors as a high-quality override source.
- For majors, capture only official catalog majors or degree-bearing primary
  programs as the school presents them.
- Prefer specific official catalog/program URLs over a broad index page.
- Keep labels clean, deduped within the same degree type, and copied from the
  official source. Fix obvious scraping typos only.
- Do not regenerate the global SQL.

Before finishing, validate:
- each file parses as JSON
- the official major file uses the exact institution_name
- `python3 tools/validate_official_catalog_majors.py <major-json>` returns no errors

In your final response, report:
- the exact official source URLs used
- counts for official majors
- any ambiguous items you excluded
- the file paths you changed
```

## Integration

After school branches are merged into `main`, regenerate the shared artifacts.

For official majors:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/generate_official_catalog_majors_seed.py
```

That command will regenerate:

- `/Users/lukelemay/Documents/ProjectGrad/data/official_catalog_majors.json`
- `/Users/lukelemay/Documents/ProjectGrad/docs/supabase-official-majors-seed.sql`

Secondary-path regeneration remains available but is not the current expansion
priority:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/generate_secondary_paths_seed.py
```

That command:

- reads all school JSON files in deterministic filename order
- regenerates the aggregate
  `/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths.json`
- regenerates
  `/Users/lukelemay/Documents/ProjectGrad/docs/supabase-secondary-paths-seed.sql`

For the current phase, school completion means the official-major seed is
regenerated and loadable when an override file exists for that school.
