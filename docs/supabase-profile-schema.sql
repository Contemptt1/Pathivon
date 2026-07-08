create extension if not exists pgcrypto;

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table if not exists public.user_profiles (
  auth_user_id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  email text not null default '',
  username text,
  preferred_name text not null default '',
  avatar_image_base64 text,
  first_name text not null default '',
  last_name text not null default '',
  middle_initial text not null default '',
  date_of_birth date,
  school_email text not null default '',
  home_city text not null default '',
  home_state text not null default '',
  school text not null default '',
  verified_school_name text not null default '',
  is_school_verified boolean not null default false,
  standing text not null default '',
  academic_starting_point text,
  current_major text,
  alternate_major text not null default '',
  alternate_major_type text not null default 'major',
  graduation_year text not null default '',
  career_interests text not null default '',
  primary_goal text not null default '',
  preferred_region text not null default '',
  willing_to_relocate text,
  cost_sensitivity text,
  is_onboarded boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_alternative_paths (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  position integer not null,
  path_label text not null default '',
  path_type text not null default 'other',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (auth_user_id, position)
);

create index if not exists user_alternative_paths_auth_user_id_idx
  on public.user_alternative_paths (auth_user_id, position);

create table if not exists public.user_saved_scenarios (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  title text not null default '',
  primary_path_label text not null default '',
  backup_path_label text,
  scenario_payload text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists user_saved_scenarios_auth_user_id_idx
  on public.user_saved_scenarios (auth_user_id, created_at desc);

create table if not exists public.user_recommendation_runs (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  engine_version text not null default 'pathivon-mvp-v1',
  source text not null default 'profile_update',
  starting_point text,
  current_major text,
  primary_path_label text not null default '',
  backup_path_label text,
  confidence_label text not null default '',
  confidence_value integer not null default 0,
  profile_snapshot text not null default '',
  scenario_payload text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists user_recommendation_runs_auth_user_id_idx
  on public.user_recommendation_runs (auth_user_id, created_at desc);

create table if not exists public.institutions (
  id uuid primary key default gen_random_uuid(),
  unitid bigint,
  name text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.program_taxonomy (
  id uuid primary key default gen_random_uuid(),
  cip_code text,
  name text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.institution_programs (
  id uuid primary key default gen_random_uuid(),
  institution_name text not null references public.institutions (name) on delete cascade,
  program_name text not null,
  cip_code text,
  credential_level integer not null,
  credential_title text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_name, program_name, credential_level)
);

create table if not exists public.institution_secondary_paths (
  id uuid primary key default gen_random_uuid(),
  institution_name text not null references public.institutions (name) on delete cascade,
  path_label text not null,
  path_type text not null,
  source text not null default 'curated',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_name, path_label, path_type)
);

create table if not exists public.official_institution_majors (
  id uuid primary key default gen_random_uuid(),
  institution_name text not null references public.institutions (name) on delete cascade,
  major_name text not null,
  source text not null,
  degree_type text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (institution_name, major_name, degree_type)
);

alter table public.institutions
  add column if not exists unitid bigint;

alter table public.program_taxonomy
  add column if not exists cip_code text;

alter table public.user_profiles
  add column if not exists alternate_major_type text not null default 'major';

alter table public.user_profiles
  add column if not exists username text;

alter table public.user_profiles
  add column if not exists preferred_name text not null default '';

alter table public.user_profiles
  add column if not exists avatar_image_base64 text;

alter table public.user_profiles
  add column if not exists first_name text not null default '';

alter table public.user_profiles
  add column if not exists last_name text not null default '';

alter table public.user_profiles
  add column if not exists middle_initial text not null default '';

alter table public.user_profiles
  add column if not exists date_of_birth date;

alter table public.user_profiles
  add column if not exists school_email text not null default '';

alter table public.user_profiles
  add column if not exists home_city text not null default '';

alter table public.user_profiles
  add column if not exists home_state text not null default '';

alter table public.user_profiles
  add column if not exists primary_goal text not null default '';

alter table public.user_profiles
  add column if not exists academic_starting_point text;

alter table public.user_profiles
  add column if not exists current_major text;

alter table public.user_profiles
  alter column current_major drop not null;

alter table public.user_profiles
  alter column current_major drop default;

alter table public.user_profiles
  add column if not exists preferred_region text not null default '';

alter table public.user_profiles
  add column if not exists willing_to_relocate text;

alter table public.user_profiles
  add column if not exists cost_sensitivity text;

-- D12 email OTP verification — documented target column, NOT yet applied to
-- production. See operations/approvals/2026-07-07-email-otp-verification-decision.md.
-- Nullable timestamp: null = never OTP-verified, non-null = the moment the
-- 6-digit code was confirmed. Distinct from is_school_verified (the domain
-- check above), which is unaffected by this addition. No RLS policy change
-- is needed: profiles_update_own already gates this table row-level.
alter table public.user_profiles
  add column if not exists school_email_verified_at timestamptz;

alter table public.user_alternative_paths
  add column if not exists path_type text not null default 'other';

alter table public.user_saved_scenarios
  add column if not exists title text not null default '';

alter table public.user_saved_scenarios
  add column if not exists primary_path_label text not null default '';

alter table public.user_saved_scenarios
  add column if not exists backup_path_label text;

alter table public.user_saved_scenarios
  add column if not exists scenario_payload text not null default '';

alter table public.user_recommendation_runs
  add column if not exists engine_version text not null default 'pathivon-mvp-v1';

alter table public.user_recommendation_runs
  add column if not exists source text not null default 'profile_update';

alter table public.user_recommendation_runs
  add column if not exists starting_point text;

alter table public.user_recommendation_runs
  add column if not exists current_major text;

alter table public.user_recommendation_runs
  add column if not exists primary_path_label text not null default '';

alter table public.user_recommendation_runs
  add column if not exists backup_path_label text;

alter table public.user_recommendation_runs
  add column if not exists confidence_label text not null default '';

alter table public.user_recommendation_runs
  add column if not exists confidence_value integer not null default 0;

alter table public.user_recommendation_runs
  add column if not exists profile_snapshot text not null default '';

alter table public.user_recommendation_runs
  add column if not exists scenario_payload text not null default '';

alter table public.user_recommendation_runs
  add column if not exists created_at timestamptz not null default now();

create index if not exists institutions_name_idx
  on public.institutions (name);

create unique index if not exists institutions_unitid_idx
  on public.institutions (unitid)
  where unitid is not null;

create index if not exists program_taxonomy_name_idx
  on public.program_taxonomy (name);

create unique index if not exists program_taxonomy_cip_code_idx
  on public.program_taxonomy (cip_code)
  where cip_code is not null;

create index if not exists institution_programs_institution_name_idx
  on public.institution_programs (institution_name);

create index if not exists institution_programs_program_name_idx
  on public.institution_programs (program_name);

create index if not exists institution_secondary_paths_institution_name_idx
  on public.institution_secondary_paths (institution_name);

create index if not exists institution_secondary_paths_path_type_idx
  on public.institution_secondary_paths (path_type);

create index if not exists official_institution_majors_institution_name_idx
  on public.official_institution_majors (institution_name);

create index if not exists official_institution_majors_major_name_idx
  on public.official_institution_majors (major_name);

drop trigger if exists user_profiles_set_updated_at on public.user_profiles;
create trigger user_profiles_set_updated_at
before update on public.user_profiles
for each row execute function public.set_updated_at();

drop trigger if exists user_alternative_paths_set_updated_at on public.user_alternative_paths;
create trigger user_alternative_paths_set_updated_at
before update on public.user_alternative_paths
for each row execute function public.set_updated_at();

drop trigger if exists user_saved_scenarios_set_updated_at on public.user_saved_scenarios;
create trigger user_saved_scenarios_set_updated_at
before update on public.user_saved_scenarios
for each row execute function public.set_updated_at();

drop trigger if exists institutions_set_updated_at on public.institutions;
create trigger institutions_set_updated_at
before update on public.institutions
for each row execute function public.set_updated_at();

drop trigger if exists program_taxonomy_set_updated_at on public.program_taxonomy;
create trigger program_taxonomy_set_updated_at
before update on public.program_taxonomy
for each row execute function public.set_updated_at();

drop trigger if exists institution_programs_set_updated_at on public.institution_programs;
create trigger institution_programs_set_updated_at
before update on public.institution_programs
for each row execute function public.set_updated_at();

drop trigger if exists institution_secondary_paths_set_updated_at on public.institution_secondary_paths;
create trigger institution_secondary_paths_set_updated_at
before update on public.institution_secondary_paths
for each row execute function public.set_updated_at();

drop trigger if exists official_institution_majors_set_updated_at on public.official_institution_majors;
create trigger official_institution_majors_set_updated_at
before update on public.official_institution_majors
for each row execute function public.set_updated_at();

alter table public.user_profiles enable row level security;
alter table public.user_alternative_paths enable row level security;
alter table public.user_saved_scenarios enable row level security;
alter table public.user_recommendation_runs enable row level security;
alter table public.institutions enable row level security;
alter table public.program_taxonomy enable row level security;
alter table public.institution_programs enable row level security;
alter table public.institution_secondary_paths enable row level security;
alter table public.official_institution_majors enable row level security;

drop policy if exists "profiles_select_own" on public.user_profiles;
create policy "profiles_select_own"
on public.user_profiles
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "profiles_insert_own" on public.user_profiles;
create policy "profiles_insert_own"
on public.user_profiles
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "profiles_update_own" on public.user_profiles;
create policy "profiles_update_own"
on public.user_profiles
for update
to authenticated
using (auth.uid() = auth_user_id)
with check (auth.uid() = auth_user_id);

drop policy if exists "alternative_paths_select_own" on public.user_alternative_paths;
create policy "alternative_paths_select_own"
on public.user_alternative_paths
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "alternative_paths_insert_own" on public.user_alternative_paths;
create policy "alternative_paths_insert_own"
on public.user_alternative_paths
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "alternative_paths_update_own" on public.user_alternative_paths;
create policy "alternative_paths_update_own"
on public.user_alternative_paths
for update
to authenticated
using (auth.uid() = auth_user_id)
with check (auth.uid() = auth_user_id);

drop policy if exists "alternative_paths_delete_own" on public.user_alternative_paths;
create policy "alternative_paths_delete_own"
on public.user_alternative_paths
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "saved_scenarios_select_own" on public.user_saved_scenarios;
create policy "saved_scenarios_select_own"
on public.user_saved_scenarios
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "saved_scenarios_insert_own" on public.user_saved_scenarios;
create policy "saved_scenarios_insert_own"
on public.user_saved_scenarios
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "saved_scenarios_update_own" on public.user_saved_scenarios;
create policy "saved_scenarios_update_own"
on public.user_saved_scenarios
for update
to authenticated
using (auth.uid() = auth_user_id)
with check (auth.uid() = auth_user_id);

drop policy if exists "saved_scenarios_delete_own" on public.user_saved_scenarios;
create policy "saved_scenarios_delete_own"
on public.user_saved_scenarios
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "recommendation_runs_select_own" on public.user_recommendation_runs;
create policy "recommendation_runs_select_own"
on public.user_recommendation_runs
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "recommendation_runs_insert_own" on public.user_recommendation_runs;
create policy "recommendation_runs_insert_own"
on public.user_recommendation_runs
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "recommendation_runs_delete_own" on public.user_recommendation_runs;
create policy "recommendation_runs_delete_own"
on public.user_recommendation_runs
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "institutions_select_public" on public.institutions;
create policy "institutions_select_public"
on public.institutions
for select
to anon, authenticated
using (true);

drop policy if exists "program_taxonomy_select_public" on public.program_taxonomy;
create policy "program_taxonomy_select_public"
on public.program_taxonomy
for select
to anon, authenticated
using (true);

drop policy if exists "institution_programs_select_public" on public.institution_programs;
create policy "institution_programs_select_public"
on public.institution_programs
for select
to anon, authenticated
using (true);

drop policy if exists "institution_secondary_paths_select_public" on public.institution_secondary_paths;
create policy "institution_secondary_paths_select_public"
on public.institution_secondary_paths
for select
to anon, authenticated
using (true);

drop policy if exists "official_institution_majors_select_public" on public.official_institution_majors;
create policy "official_institution_majors_select_public"
on public.official_institution_majors
for select
to anon, authenticated
using (true);
