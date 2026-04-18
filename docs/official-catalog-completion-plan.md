# Official Catalog Completion Plan

This document replaces the old assumption that broad federal program data is an
acceptable long-term source for school-specific majors.

For the current Pathivon phase, the immediate priority is national-scale major
coverage.

That means the active completion standard is now:

- majors first
- secondary credentials later

Official catalog secondary paths remain important, but they are deferred until
the major pipeline is stable at scale.

## 1. Problem Statement

The current repository mixes two different quality tiers:

- `institution_programs`: generated from College Scorecard CIP data
- `official_secondary_paths`: manually curated from school-owned catalog pages

That is acceptable for discovery, but it is not acceptable as the final product
standard.

Why this is a problem:

- College Scorecard program titles are not the same thing as official catalog
  majors.
- Users expect the "Current major" dropdown to reflect what their school
  actually offers.
- The app currently treats incomplete federal program data and curated official
  secondary-path data as if they are equivalent in completeness.
- This creates false confidence and forces expensive cleanup later.

## 2. New Product Standard

Going forward, the phased product standard is:

Phase 1:

- broad national major coverage
- official major overrides for priority schools where federal titles are too
  coarse or inaccurate

Phase 2:

- official complete catalog minors
- official complete catalog academic certificates
- official complete catalog graduate certificates or other clearly graduate-only
  secondary paths

For avoidance of doubt:

- "major" means an official catalog major or degree-bearing primary program
  offered by the institution.
- "minor" means an official catalog minor.
- "certificate" means an official academic certificate listed by the school.
- "graduate" means a clearly graduate-only certificate or secondary academic
  path officially listed by the school.

Non-goals for production truth:

- CIP reporting labels as the final user-facing major list
- concentrations, emphases, tracks, honors designations, or licensure pathways
  unless the school presents them as standalone catalog majors/minors/certificates
- prep pathways, endorsements, apprenticeships, and generic training items
  unless the institution explicitly presents them as academic certificates

## 3. New Definition Of Done

For the current majors-first phase, a school is considered major-complete when
all of the following are true:

- the institution name exactly matches the canonical name in
  `/Users/lukelemay/Documents/ProjectGrad/docs/supabase-reference-seed.sql`
- either:
  - structured national major data exists for the school
  - or an official catalog major file exists for the school
- the school’s major data validates cleanly
- seed generation succeeds
- the generated SQL can be loaded into Supabase without foreign-key failures
- the app can retrieve majors for that exact school name

Anything less than that is not complete. It is either:

- discovery data
- in-progress school work
- or fallback data

## 4. Source-Of-Truth Tiers

### Tier A: Production truth

For the current phase, production truth for majors may come from:

- structured national datasets such as College Scorecard/IPEDS
- school-owned catalog overrides when necessary

Production truth for secondary credentials still requires school-owned sources.

### Tier B: Discovery and fallback

This includes:

- generated candidate queues
- parser-family coverage tracking
- broad institutional lists used to prioritize work

This tier is useful for:

- finding schools to research next
- deciding where official catalog overrides are worth the effort

This tier must not define whether a school is "complete".

## 5. Required Data Model Change

The repo currently has:

- `public.institutions`
- `public.program_taxonomy`
- `public.institution_programs`
- `public.institution_secondary_paths`

That is not enough to separate official catalog majors from fallback program
data.

The corrected model for the current phase should be:

- `public.institutions`
- `public.official_institution_majors`
- `public.institution_secondary_paths`
- `public.institution_programs` as the broad major baseline

Recommended meaning:

- `official_institution_majors`
  - high-quality major override table
  - used when a school has official catalog major data loaded
  - one row per `(institution_name, major_name, degree_type)`
  - stores source URL and degree type

- `institution_secondary_paths`
  - source of truth for minors, certificates, and graduate secondary paths
  - one row per `(institution_name, path_label, path_type)`
  - sourced only from official school-owned catalog pages

- `institution_programs`
  - national-scale major baseline
  - sourced from College Scorecard/IPEDS-style data
  - acceptable for broad major coverage at scale
  - still not sufficient for secondary credentials

## 6. Recommended File Layout

Add a new directory:

- `/Users/lukelemay/Documents/ProjectGrad/data/official_catalog_majors/`

Keep the existing directory:

- `/Users/lukelemay/Documents/ProjectGrad/data/official_secondary_paths/`

For majors-first work, a school may have one authoritative major override file:

- `data/official_catalog_majors/<slug>.json`

Secondary-path files remain in:

- `data/official_secondary_paths/<slug>.json`

But new secondary-path expansion is not the priority right now.

Recommended major-file schema:

```json
[
  {
    "institution_name": "The University of Tennessee-Knoxville",
    "source": "https://catalog.utk.edu/content.php?catoid=56&navoid=12112",
    "labels": [
      "Accounting",
      "Aerospace Engineering"
    ]
  }
]
```

Recommended secondary-path schema stays:

```json
[
  {
    "institution_name": "The University of Tennessee-Knoxville",
    "path_type": "minor",
    "source": "https://catalog.utk.edu/content.php?catoid=56&navoid=12113",
    "labels": [
      "Addiction Counseling"
    ]
  }
]
```

## 7. Workflow Change

Current workflow:

1. Choose the school or parser family.
2. Confirm the canonical institution name already used in
   `supabase-reference-seed.sql`.
3. Use national structured major data as the broad baseline.
4. Add official catalog major overrides only where needed or where parser-family
   automation makes it cheap.
5. Validate the major file if one exists.
6. Regenerate shared seeds.
7. Load to Supabase.
8. Spot-check the app using the exact school name from the dropdown.
9. Mark the school major-complete.

## 8. Priority Repair Strategy

Do not try to redo every previously touched school immediately.

Instead:

### Priority 1

Repair schools that the user is actively testing or cares about now.

Examples:

- The University of Tennessee-Knoxville
- Volunteer State Community College
- other schools the user has manually searched in the simulator

### Priority 2

Repair high-traffic or flagship schools already in the curated set.

Examples:

- University of Arizona
- Columbia University in the City of New York
- University of Cincinnati-Main Campus

### Priority 3

Continue new school work only under the corrected majors-first definition of
done.

That prevents the backlog from getting worse.

## 9. Repository Changes Needed

### Code and schema

- add a new seed generator for official majors
- add a new validator for official major files
- extend `docs/supabase-profile-schema.sql` to add
  `public.official_institution_majors`
- update the iOS lookup service to fetch majors from
  `official_institution_majors` first
- keep `institution_programs` as the broad national baseline for majors
- build parser-family extraction tooling for official catalog major overrides

### Workflow docs

- update the worktree workflow so majors are the current focus
- defer new secondary-path expansion unless explicitly prioritized

## 10. Immediate Next Steps

The next technically correct implementation order is:

1. keep the national major baseline active
2. use `official_institution_majors` as a high-quality override layer
3. build parser families for common catalog systems
4. use UT Knoxville as the first official-major override school
5. expand parser-family coverage before resuming secondary-credential work

## 11. Decision

Pathivon should use:

- broad national major coverage as the current scalable baseline
- official catalog major overrides where needed
- official catalog secondary credentials later, after the major pipeline is
  stable
