# Market Update Candidates

This directory is the staging area for imported market/news updates that are **not yet approved** for the live Pathivon feed.

Imported API content should land here first.

## Workflow

1. Import article candidates:

```bash
export GNEWS_API_KEY=YOUR_KEY
python3 tools/import_gnews_market_updates.py
```

2. Review candidate JSON files in this directory:
- fix titles if needed
- tighten summaries
- rewrite `pathivon_takeaway`
- remove weak/noisy items
- adjust tags

The importer already blocks obvious junk with keyword exclusions and minimum relevance checks, but review is still required.

To see the queue quickly:

```bash
python3 tools/list_market_update_candidates.py
```

Only unreviewed:

```bash
python3 tools/list_market_update_candidates.py --status imported_unreviewed
```

3. Promote approved candidates into the live source directory:

```bash
python3 tools/promote_market_update_candidates.py --slug YOUR_SLUG
```

Or promote all reviewed candidates at once:

```bash
python3 tools/promote_market_update_candidates.py --all
```

4. Regenerate SQL:

```bash
python3 tools/generate_market_updates_seed.py
```

5. Load:

- `docs/supabase-market-updates-seed.sql`

## Review status

Candidate files should use one of these values:

- `imported_unreviewed`
- `reviewed`
- `promoted`
- `rejected`

Only candidates marked `reviewed` should be promoted.
