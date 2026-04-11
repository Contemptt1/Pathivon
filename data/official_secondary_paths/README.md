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

### Workflow

1. Create or update one school file in your branch or worktree.
2. Avoid regenerating the aggregate SQL during active parallel school research.
3. Merge school branches back into `main`.
4. Run `python3 tools/generate_secondary_paths_seed.py` once on `main`.

