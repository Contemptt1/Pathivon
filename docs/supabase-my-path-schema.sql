-- ============================================================================
-- My Path schema (simulator remodel S3, plan §9)
--
-- FOUNDER CHECKPOINT — NOT YET APPLIED TO ANY DATABASE.
-- This migration is authored for review before it touches production. Do not
-- run it against a live Supabase project without founder sign-off. The iOS
-- client (MyPathSyncService) fails CLOSED to local-only storage until these
-- tables exist, so shipping the app before applying this is safe.
--
-- Owner-only RLS on every table, mirroring the existing user_profiles pattern
-- (docs/supabase-profile-schema.sql). All interview + check-in answers are
-- deletable with the account (on delete cascade from auth.users), disclosed at
-- interview start, and never sold.
-- ============================================================================

create extension if not exists pgcrypto;

-- Shared updated_at trigger fn (idempotent; also defined in the profile schema).
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ----------------------------------------------------------------------------
-- user_my_path — the active My Path context (one per account).
-- ----------------------------------------------------------------------------
create table if not exists public.user_my_path (
  auth_user_id uuid primary key references auth.users (id) on delete cascade,
  lifecycle_state text not null default 'empty',   -- empty | interviewing | active | rebuilding
  anchor_label text not null default '',
  anchor_type text not null default 'major',
  cluster text,                                    -- resolved interest cluster (null = general)
  interview_payload text not null default '',      -- encoded MyPathInterviewData (JSON)
  read_match_percent integer,                       -- last computed anchor match % (nullable)
  read_tier text,                                   -- strong | moderate | weak (nullable)
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- user_interview_answers — one row per answered question (resume + "what
-- shaped this"). Replace-all per account on each sync.
-- ----------------------------------------------------------------------------
create table if not exists public.user_interview_answers (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  question_id text not null,
  answer_payload text not null default '',
  position integer not null default 0,
  session_id uuid,
  created_at timestamptz not null default now(),
  unique (auth_user_id, question_id)
);

create index if not exists user_interview_answers_auth_user_id_idx
  on public.user_interview_answers (auth_user_id, position);

-- ----------------------------------------------------------------------------
-- user_path_checkins — milestone check-in answers (the trend source, S4/§8).
-- Append-only: history is never overwritten.
-- ----------------------------------------------------------------------------
create table if not exists public.user_path_checkins (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  window_id text not null default '',
  answers_payload text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists user_path_checkins_auth_user_id_idx
  on public.user_path_checkins (auth_user_id, created_at desc);

-- ----------------------------------------------------------------------------
-- user_my_path_archive — prior contexts, archived (not deleted) on a confirmed
-- path change (plan §3). Carries the interview snapshot for trend continuity.
-- ----------------------------------------------------------------------------
create table if not exists public.user_my_path_archive (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  anchor_label text not null default '',
  anchor_type text not null default 'major',
  cluster text,
  interview_payload text not null default '',
  archived_at timestamptz not null default now()
);

create index if not exists user_my_path_archive_auth_user_id_idx
  on public.user_my_path_archive (auth_user_id, archived_at desc);

-- ----------------------------------------------------------------------------
-- sim_access flag (plan §7·c): founder-granted access to the full simulator
-- pre-purchases, read (never written) by the iOS client. Lives on the profile
-- row. S5 reads it: hasMyPathAccess = plusEntitlement || sim_access.
--
-- OWNED BY THE PATHIVONOPS MIGRATION, NOT THIS FILE:
-- `PathivonOps/main/supabase/migrations/20260712000000_add_sim_access.sql`
-- adds BOTH `sim_access` and `sim_access_granted_at` (+ column comments); the
-- Ops grant console reads/writes `sim_access_granted_at`. Applying only the
-- single-column version here would leave the Ops console missing a column, so
-- this migration deliberately does NOT touch `sim_access` — apply the Ops
-- migration for that. (The iOS client reads `sim_access` fail-closed and never
-- writes it, so ordering between the two migrations is safe either way.)
-- ----------------------------------------------------------------------------

-- ----------------------------------------------------------------------------
-- updated_at triggers
-- ----------------------------------------------------------------------------
drop trigger if exists user_my_path_set_updated_at on public.user_my_path;
create trigger user_my_path_set_updated_at
before update on public.user_my_path
for each row execute function public.set_updated_at();

-- ----------------------------------------------------------------------------
-- Row Level Security — owner-only on every My Path table.
-- ----------------------------------------------------------------------------
alter table public.user_my_path enable row level security;
alter table public.user_interview_answers enable row level security;
alter table public.user_path_checkins enable row level security;
alter table public.user_my_path_archive enable row level security;

-- user_my_path
drop policy if exists "my_path_select_own" on public.user_my_path;
create policy "my_path_select_own" on public.user_my_path
  for select to authenticated using (auth.uid() = auth_user_id);

drop policy if exists "my_path_insert_own" on public.user_my_path;
create policy "my_path_insert_own" on public.user_my_path
  for insert to authenticated with check (auth.uid() = auth_user_id);

drop policy if exists "my_path_update_own" on public.user_my_path;
create policy "my_path_update_own" on public.user_my_path
  for update to authenticated using (auth.uid() = auth_user_id) with check (auth.uid() = auth_user_id);

drop policy if exists "my_path_delete_own" on public.user_my_path;
create policy "my_path_delete_own" on public.user_my_path
  for delete to authenticated using (auth.uid() = auth_user_id);

-- user_interview_answers
drop policy if exists "interview_answers_select_own" on public.user_interview_answers;
create policy "interview_answers_select_own" on public.user_interview_answers
  for select to authenticated using (auth.uid() = auth_user_id);

drop policy if exists "interview_answers_insert_own" on public.user_interview_answers;
create policy "interview_answers_insert_own" on public.user_interview_answers
  for insert to authenticated with check (auth.uid() = auth_user_id);

drop policy if exists "interview_answers_update_own" on public.user_interview_answers;
create policy "interview_answers_update_own" on public.user_interview_answers
  for update to authenticated using (auth.uid() = auth_user_id) with check (auth.uid() = auth_user_id);

drop policy if exists "interview_answers_delete_own" on public.user_interview_answers;
create policy "interview_answers_delete_own" on public.user_interview_answers
  for delete to authenticated using (auth.uid() = auth_user_id);

-- user_path_checkins
drop policy if exists "path_checkins_select_own" on public.user_path_checkins;
create policy "path_checkins_select_own" on public.user_path_checkins
  for select to authenticated using (auth.uid() = auth_user_id);

drop policy if exists "path_checkins_insert_own" on public.user_path_checkins;
create policy "path_checkins_insert_own" on public.user_path_checkins
  for insert to authenticated with check (auth.uid() = auth_user_id);

drop policy if exists "path_checkins_delete_own" on public.user_path_checkins;
create policy "path_checkins_delete_own" on public.user_path_checkins
  for delete to authenticated using (auth.uid() = auth_user_id);

-- user_my_path_archive
drop policy if exists "my_path_archive_select_own" on public.user_my_path_archive;
create policy "my_path_archive_select_own" on public.user_my_path_archive
  for select to authenticated using (auth.uid() = auth_user_id);

drop policy if exists "my_path_archive_insert_own" on public.user_my_path_archive;
create policy "my_path_archive_insert_own" on public.user_my_path_archive
  for insert to authenticated with check (auth.uid() = auth_user_id);

drop policy if exists "my_path_archive_delete_own" on public.user_my_path_archive;
create policy "my_path_archive_delete_own" on public.user_my_path_archive
  for delete to authenticated using (auth.uid() = auth_user_id);
