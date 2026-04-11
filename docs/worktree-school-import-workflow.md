# School Import Worktree Workflow

This project supports parallel school imports by splitting official secondary path
data into one file per institution under
`/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths/`.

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

## Ownership rules

- Each school worktree should only edit its own file in
  `data/official_secondary_paths/`.
- Keep notes or temporary research scoped to that worktree or to a school-specific
  notes file.
- Do not hand-edit `docs/supabase-secondary-paths-seed.sql`.
- Do not hand-edit `data/official_secondary_paths.json`.

## Integration

After school branches are merged into `main`, regenerate the shared artifacts:

```bash
python3 /Users/lukelemay/Documents/ProjectGrad/tools/generate_secondary_paths_seed.py
```

That command:

- reads all school JSON files in deterministic filename order
- regenerates the aggregate
  `/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths.json`
- regenerates
  `/Users/lukelemay/Documents/ProjectGrad/docs/supabase-secondary-paths-seed.sql`

