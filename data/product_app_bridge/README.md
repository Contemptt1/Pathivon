# product_app_bridge — Stage 9 Staging Area

This directory holds Stage 9 bridge artifacts produced by the Pathivon Ops Console.

## What this is
Each file under `programs/[slug]/` is a local copy of a Stage 8 product-ready dataset,
wrapped in a Stage 9 bridge envelope. Every record is labeled:
  not_yet_in_product_app: true
  bridged_but_not_live: true
  live_in_production: false

## What this is NOT
- These files are NOT consumed by tools/generate_official_catalog_majors_seed.py or any
  other seed script. They are NOT wired into the Supabase seed pipeline.
- Placing files here does NOT make data live in the iOS app or production database.
- This is a staging area only.

## Promotion (out of scope for Stage 9)
A future, separately-approved Step 10 will review these bridge artifacts and promote
selected records into data/official_catalog_majors/ and data/official_secondary_paths/,
then run the seed scripts and apply the SQL to Supabase. That step requires explicit
founder approval and is NOT triggered automatically.