# Market Updates Source Files

This directory is the source of truth for Pathivon's source-backed market/news updates.

## Format

Use one JSON file per update. File names should be slug-based and stable, for example:

- `data/market_updates/data-heavy-roles-proof-of-work.json`
- `data/market_updates/healthcare-secondary-credentials.json`

Each file must contain one JSON object with this shape:

```json
{
  "slug": "data-heavy-roles-proof-of-work",
  "update_type": "market_update",
  "ingestion_source": "manual",
  "source_name": "Pathivon Signals",
  "source_url": "https://pathivon.app/signals/data-heavy-roles-proof-of-work",
  "title": "Data-heavy roles are rewarding proof-of-work earlier in the recruiting cycle",
  "summary": "Students leaning toward analytics, information systems, or product-adjacent paths are seeing stronger traction when they can show one applied project before internship recruiting peaks.",
  "pathivon_takeaway": "Students leaning toward analytics, information systems, or product-adjacent paths are seeing stronger traction when they can show one applied project before internship recruiting peaks.",
  "published_at": "2026-04-29T12:00:00Z",
  "is_featured": true,
  "is_active": true,
  "tags": [
    { "tag_type": "topic", "tag_value": "job-market" },
    { "tag_type": "topic", "tag_value": "internships" },
    { "tag_type": "topic", "tag_value": "technology" }
  ]
}
```

## Workflow

1. Only place curated, approved updates in this directory.
2. Run:

```bash
python3 tools/generate_market_updates_seed.py
```

3. This regenerates:

- `docs/supabase-market-updates-seed.sql`

4. Run that SQL in Supabase.

## Candidate review path

For broader source-backed news ingestion, use:

```bash
export GNEWS_API_KEY=YOUR_KEY
python3 tools/import_gnews_market_updates.py
```

This importer:

- reads query definitions from `data/market_update_sources/gnews_queries.json`
- writes normalized JSON files into `data/market_update_candidates/`
- marks imported records as `review_status: "imported_unreviewed"`

After review, promote approved records:

```bash
python3 tools/promote_market_update_candidates.py --slug YOUR_SLUG
python3 tools/generate_market_updates_seed.py
```

Recommended workflow:

1. Import from GNews
2. Review/edit candidate JSON files in `data/market_update_candidates/`
3. Promote approved records into `data/market_updates/`
4. Regenerate `docs/supabase-market-updates-seed.sql`
5. Load the SQL into Supabase

## Notes

- IDs are generated deterministically from `slug`, so re-running the generator updates the same rows.
- This workflow is for curated market/news content only.
- `creator_profiles` / `creator_posts` remain a separate system for trusted voices.
