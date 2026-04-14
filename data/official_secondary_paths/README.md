## Official Secondary Paths

This directory is the source of truth for school-specific secondary paths used by
`tools/generate_secondary_paths_seed.py`.

### File ownership

- Use one JSON file per institution.
- Keep the file name deterministic and slug-based.
- Each school branch or worktree should only edit its own school file.
- Do not hand-edit `/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths.json`.
  That file is regenerated as an aggregate for inspection only.

### File format

Each file must contain a JSON list of source blocks:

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

### Allowed path types

- `minor`
- `certificate`
- `graduate`

Use these conservatively:

- `minor` is only for official minors.
- `certificate` is only for items the school explicitly presents as certificates.
- `graduate` is for graduate certificates or clearly graduate-only secondary
  paths.

Do not put licenses, apprenticeships, endorsements, prep tracks, or generic
training programs into `certificate` unless the official source explicitly calls
them certificates.

### Source quality

- Use official school-owned URLs only.
- Prefer specific catalog or program URLs over a generic browse page.
- Copy labels from the official source and fix only obvious extraction mistakes.
- Remove duplicates within the same `path_type`.
- Exclude entries marked discontinued, suspended, archived, or not currently
  offered.

### Workflow

1. Create or update one school file in your branch or worktree.
2. Avoid regenerating the aggregate SQL during active parallel school research.
3. Merge school branches back into `main`.
4. Run `python3 tools/generate_secondary_paths_seed.py` once on `main`.
