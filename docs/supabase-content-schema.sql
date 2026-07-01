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

-- ========================================
-- CREATOR / TRUSTED VOICES LAYER
-- ========================================

create table if not exists public.creator_profiles (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid unique references auth.users (id) on delete set null,
  handle text not null unique,
  display_name text not null,
  role_title text not null default '',
  organization text not null default '',
  bio text not null default '',
  creator_type text not null default 'educator',
  verification_status text not null default 'pending',
  is_verified boolean not null default false,
  can_publish boolean not null default false,
  profile_setup_completed boolean not null default false,
  avatar_url text,
  topic_summary text,
  website_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint creator_profiles_creator_type_chk check (
    creator_type in ('educator', 'advisor', 'institution', 'researcher', 'pathivon_team', 'other')
  ),
  constraint creator_profiles_verification_status_chk check (
    verification_status in ('pending', 'approved', 'rejected', 'suspended')
  )
);

create index if not exists creator_profiles_display_name_idx
  on public.creator_profiles (display_name);

create index if not exists creator_profiles_verified_idx
  on public.creator_profiles (is_verified, can_publish);

create table if not exists public.admin_users (
  auth_user_id uuid primary key references auth.users (id) on delete cascade,
  admin_role text not null default 'moderator',
  can_moderate_reports boolean not null default true,
  can_review_creators boolean not null default true,
  can_publish_posts boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint admin_users_role_chk check (
    admin_role in ('moderator', 'content_admin', 'super_admin')
  )
);

alter table public.admin_users
add column if not exists admin_role text not null default 'moderator';

alter table public.admin_users
add column if not exists can_moderate_reports boolean not null default true;

alter table public.admin_users
add column if not exists can_review_creators boolean not null default true;

alter table public.admin_users
add column if not exists can_publish_posts boolean not null default true;

alter table public.admin_users
add column if not exists created_at timestamptz not null default now();

alter table public.admin_users
add column if not exists updated_at timestamptz not null default now();

alter table public.admin_users
drop constraint if exists admin_users_role_chk;

alter table public.admin_users
add constraint admin_users_role_chk check (
  admin_role in ('moderator', 'content_admin', 'super_admin')
);

create table if not exists public.creator_access_requests (
  id uuid primary key default gen_random_uuid(),
  contact_email text not null,
  requested_handle text not null,
  display_name text not null,
  role_title text not null default '',
  organization text not null default '',
  applicant_type text not null default 'publisher',
  application_bio text not null default '',
  website_url text,
  credential_summary text not null default '',
  evidence_links jsonb not null default '[]'::jsonb,
  status text not null default 'submitted',
  reviewer_notes text not null default '',
  invited_auth_user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint creator_access_requests_applicant_type_chk check (
    applicant_type in ('publisher', 'educator', 'advisor', 'institution', 'researcher', 'other')
  ),
  constraint creator_access_requests_status_chk check (
    status in ('submitted', 'in_review', 'approved', 'rejected', 'withdrawn')
  )
);

create index if not exists creator_access_requests_contact_email_idx
  on public.creator_access_requests (contact_email, created_at desc);

create index if not exists creator_access_requests_status_idx
  on public.creator_access_requests (status, created_at desc);

create table if not exists public.creator_verification_applications (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  requested_handle text not null,
  display_name text not null,
  role_title text not null default '',
  organization text not null default '',
  application_bio text not null default '',
  website_url text,
  credential_summary text not null default '',
  evidence_links jsonb not null default '[]'::jsonb,
  status text not null default 'submitted',
  reviewer_notes text not null default '',
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint creator_verification_applications_status_chk check (
    status in ('submitted', 'in_review', 'approved', 'rejected', 'withdrawn')
  )
);

create index if not exists creator_verification_applications_auth_user_id_idx
  on public.creator_verification_applications (auth_user_id, created_at desc);

create index if not exists creator_verification_applications_status_idx
  on public.creator_verification_applications (status, created_at desc);

create table if not exists public.creator_posts (
  id uuid primary key default gen_random_uuid(),
  creator_profile_id uuid not null references public.creator_profiles (id) on delete cascade,
  post_type text not null default 'insight',
  content_format text not null default 'post',
  publication_status text not null default 'draft',
  title text not null,
  slug text unique,
  excerpt text not null default '',
  body text not null default '',
  cover_image_url text,
  source_url text,
  linked_study_url text,
  linked_study_title text,
  moderation_notes text not null default '',
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint creator_posts_post_type_chk check (
    post_type in ('insight', 'study', 'explainer', 'update', 'guide', 'other')
  ),
  constraint creator_posts_content_format_chk check (
    content_format in ('post', 'article')
  ),
  constraint creator_posts_publication_status_chk check (
    publication_status in ('draft', 'pending_review', 'published', 'rejected', 'archived')
  )
);

alter table public.creator_posts
add column if not exists content_format text not null default 'post';

alter table public.creator_posts
add column if not exists cover_image_url text;

alter table public.creator_posts
drop constraint if exists creator_posts_content_format_chk;

alter table public.creator_posts
add constraint creator_posts_content_format_chk check (
  content_format in ('post', 'article')
);

create index if not exists creator_posts_creator_profile_id_idx
  on public.creator_posts (creator_profile_id, created_at desc);

create index if not exists creator_posts_publication_status_idx
  on public.creator_posts (publication_status, published_at desc nulls last);

create index if not exists creator_posts_title_idx
  on public.creator_posts using gin (to_tsvector('english', coalesce(title, '') || ' ' || coalesce(excerpt, '') || ' ' || coalesce(body, '')));

create table if not exists public.creator_post_tags (
  id uuid primary key default gen_random_uuid(),
  creator_post_id uuid not null references public.creator_posts (id) on delete cascade,
  tag_type text not null default 'topic',
  tag_value text not null,
  created_at timestamptz not null default now(),
  unique (creator_post_id, tag_type, tag_value),
  constraint creator_post_tags_tag_type_chk check (
    tag_type in ('topic', 'industry', 'major', 'career', 'school', 'credential', 'location')
  )
);

create index if not exists creator_post_tags_tag_lookup_idx
  on public.creator_post_tags (tag_type, tag_value);

create table if not exists public.creator_post_media (
  id uuid primary key default gen_random_uuid(),
  creator_post_id uuid not null references public.creator_posts (id) on delete cascade,
  media_type text not null,
  url text not null,
  thumbnail_url text,
  width integer,
  height integer,
  duration_seconds double precision,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  constraint creator_post_media_type_chk check (
    media_type in ('image', 'gif', 'video')
  )
);

create index if not exists creator_post_media_post_id_idx
  on public.creator_post_media (creator_post_id, sort_order asc);

create table if not exists public.user_creator_follows (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  creator_profile_id uuid not null references public.creator_profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (auth_user_id, creator_profile_id)
);

create index if not exists user_creator_follows_auth_user_id_idx
  on public.user_creator_follows (auth_user_id, created_at desc);

create index if not exists user_creator_follows_creator_profile_id_idx
  on public.user_creator_follows (creator_profile_id, created_at desc);

create table if not exists public.user_student_follows (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  target_user_id uuid not null references public.user_profiles (auth_user_id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (auth_user_id, target_user_id),
  constraint user_student_follows_no_self check (auth_user_id <> target_user_id)
);

create index if not exists user_student_follows_auth_user_id_idx
  on public.user_student_follows (auth_user_id, created_at desc);

create index if not exists user_student_follows_target_user_id_idx
  on public.user_student_follows (target_user_id, created_at desc);

create table if not exists public.user_topic_follows (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  tag_type text not null default 'topic',
  tag_value text not null,
  created_at timestamptz not null default now(),
  unique (auth_user_id, tag_type, tag_value),
  constraint user_topic_follows_tag_type_chk check (
    tag_type in ('topic', 'industry', 'major', 'career', 'school', 'credential', 'location')
  )
);

create index if not exists user_topic_follows_auth_user_id_idx
  on public.user_topic_follows (auth_user_id, created_at desc);

create index if not exists user_topic_follows_tag_lookup_idx
  on public.user_topic_follows (tag_type, tag_value);

-- ========================================
-- SOURCE-BACKED MARKET / NEWS LAYER
-- ========================================

create table if not exists public.market_updates (
  id uuid primary key default gen_random_uuid(),
  update_type text not null default 'market_update',
  ingestion_source text not null default 'manual',
  source_name text not null,
  source_url text not null,
  title text not null,
  summary text not null default '',
  pathivon_takeaway text not null default '',
  image_url text,
  published_at timestamptz not null,
  is_featured boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint market_updates_update_type_chk check (
    update_type in ('market_update', 'news', 'internship_update', 'salary_signal', 'industry_shift', 'employer_news', 'academic_policy', 'other')
  ),
  constraint market_updates_ingestion_source_chk check (
    ingestion_source in ('manual', 'rss', 'api', 'partner', 'other')
  )
);

create index if not exists market_updates_published_at_idx
  on public.market_updates (is_active, published_at desc);

create index if not exists market_updates_featured_idx
  on public.market_updates (is_featured, published_at desc);

create index if not exists market_updates_search_idx
  on public.market_updates using gin (to_tsvector('english', coalesce(title, '') || ' ' || coalesce(summary, '') || ' ' || coalesce(pathivon_takeaway, '')));

create table if not exists public.market_update_tags (
  id uuid primary key default gen_random_uuid(),
  market_update_id uuid not null references public.market_updates (id) on delete cascade,
  tag_type text not null default 'topic',
  tag_value text not null,
  created_at timestamptz not null default now(),
  unique (market_update_id, tag_type, tag_value),
  constraint market_update_tags_tag_type_chk check (
    tag_type in ('topic', 'industry', 'major', 'career', 'school', 'credential', 'location')
  )
);

create index if not exists market_update_tags_lookup_idx
  on public.market_update_tags (tag_type, tag_value);

-- ========================================
-- OPTIONAL FEED / SAVED LAYER
-- ========================================

create table if not exists public.user_saved_content (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  content_type text not null,
  market_update_id uuid references public.market_updates (id) on delete cascade,
  creator_post_id uuid references public.creator_posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint user_saved_content_content_type_chk check (
    content_type in ('market_update', 'creator_post')
  ),
  constraint user_saved_content_target_chk check (
    (content_type = 'market_update' and market_update_id is not null and creator_post_id is null)
    or
    (content_type = 'creator_post' and creator_post_id is not null and market_update_id is null)
  )
);

create unique index if not exists user_saved_content_market_update_unique_idx
  on public.user_saved_content (auth_user_id, market_update_id)
  where market_update_id is not null;

create unique index if not exists user_saved_content_creator_post_unique_idx
  on public.user_saved_content (auth_user_id, creator_post_id)
  where creator_post_id is not null;

create table if not exists public.user_blocked_content (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  content_type text not null,
  market_update_id uuid references public.market_updates (id) on delete cascade,
  creator_post_id uuid references public.creator_posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint user_blocked_content_content_type_chk check (
    content_type in ('market_update', 'creator_post')
  ),
  constraint user_blocked_content_target_chk check (
    (content_type = 'market_update' and market_update_id is not null and creator_post_id is null)
    or
    (content_type = 'creator_post' and creator_post_id is not null and market_update_id is null)
  )
);

create unique index if not exists user_blocked_content_market_update_unique_idx
  on public.user_blocked_content (auth_user_id, market_update_id)
  where market_update_id is not null;

create unique index if not exists user_blocked_content_creator_post_unique_idx
  on public.user_blocked_content (auth_user_id, creator_post_id)
  where creator_post_id is not null;

create table if not exists public.user_blocked_creators (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  creator_profile_id uuid not null references public.creator_profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (auth_user_id, creator_profile_id)
);

create index if not exists user_blocked_creators_auth_user_id_idx
  on public.user_blocked_creators (auth_user_id, created_at desc);

create index if not exists user_blocked_creators_creator_profile_id_idx
  on public.user_blocked_creators (creator_profile_id, created_at desc);

create table if not exists public.user_content_interactions (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  content_type text not null,
  market_update_id uuid references public.market_updates (id) on delete cascade,
  creator_post_id uuid references public.creator_posts (id) on delete cascade,
  creator_profile_id uuid references public.creator_profiles (id) on delete set null,
  interaction_type text not null,
  tag_snapshot jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  constraint user_content_interactions_content_type_chk check (
    content_type in ('market_update', 'creator_post')
  ),
  constraint user_content_interactions_interaction_type_chk check (
    interaction_type in ('like', 'dislike', 'save', 'block', 'open')
  ),
  constraint user_content_interactions_target_chk check (
    (content_type = 'market_update' and market_update_id is not null and creator_post_id is null)
    or
    (content_type = 'creator_post' and creator_post_id is not null and market_update_id is null)
  )
);

create index if not exists user_content_interactions_auth_user_id_idx
  on public.user_content_interactions (auth_user_id, created_at desc);

create index if not exists user_content_interactions_auth_user_id_type_idx
  on public.user_content_interactions (auth_user_id, interaction_type, created_at desc);

create index if not exists user_content_interactions_creator_profile_id_idx
  on public.user_content_interactions (creator_profile_id, created_at desc);

create index if not exists user_content_interactions_market_update_id_idx
  on public.user_content_interactions (market_update_id, created_at desc)
  where market_update_id is not null;

create index if not exists user_content_interactions_creator_post_id_idx
  on public.user_content_interactions (creator_post_id, created_at desc)
  where creator_post_id is not null;

alter table public.user_content_interactions
drop constraint if exists user_content_interactions_tag_snapshot_array_chk;

alter table public.user_content_interactions
add constraint user_content_interactions_tag_snapshot_array_chk check (
  jsonb_typeof(tag_snapshot) = 'array'
);

create table if not exists public.post_comments (
  id uuid primary key default gen_random_uuid(),
  creator_post_id uuid not null references public.creator_posts (id) on delete cascade,
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  creator_profile_id uuid references public.creator_profiles (id) on delete set null,
  body text not null default '',
  status text not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint post_comments_status_chk check (
    status in ('active', 'hidden', 'deleted', 'reported')
  )
);

create index if not exists post_comments_creator_post_id_idx
  on public.post_comments (creator_post_id, created_at asc);

create index if not exists post_comments_auth_user_id_idx
  on public.post_comments (auth_user_id, created_at desc);

create table if not exists public.content_reports (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  creator_post_id uuid references public.creator_posts (id) on delete cascade,
  post_comment_id uuid references public.post_comments (id) on delete cascade,
  reason text not null,
  notes text,
  status text not null default 'submitted',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint content_reports_target_chk check (
    (creator_post_id is not null and post_comment_id is null)
    or
    (post_comment_id is not null and creator_post_id is null)
  ),
  constraint content_reports_status_chk check (
    status in ('submitted', 'in_review', 'resolved', 'dismissed')
  )
);

create index if not exists content_reports_auth_user_id_idx
  on public.content_reports (auth_user_id, created_at desc);

create table if not exists public.post_reactions (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  creator_post_id uuid not null references public.creator_posts (id) on delete cascade,
  reaction_type text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (auth_user_id, creator_post_id),
  constraint post_reactions_reaction_type_chk check (
    reaction_type in ('like', 'dislike')
  )
);

create index if not exists post_reactions_creator_post_id_idx
  on public.post_reactions (creator_post_id, created_at desc);

create table if not exists public.post_reposts (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users (id) on delete cascade,
  creator_post_id uuid not null references public.creator_posts (id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (auth_user_id, creator_post_id)
);

create index if not exists post_reposts_creator_post_id_idx
  on public.post_reposts (creator_post_id, created_at desc);

-- ========================================
-- ROW LEVEL SECURITY
-- ========================================

alter table public.admin_users enable row level security;
alter table public.creator_access_requests enable row level security;
alter table public.user_creator_follows enable row level security;
alter table public.user_student_follows enable row level security;
alter table public.user_saved_content enable row level security;
alter table public.user_blocked_content enable row level security;
alter table public.user_blocked_creators enable row level security;
alter table public.user_content_interactions enable row level security;
alter table public.post_comments enable row level security;
alter table public.content_reports enable row level security;
alter table public.post_reactions enable row level security;
alter table public.post_reposts enable row level security;

drop policy if exists "admin_users_select_own" on public.admin_users;
create policy "admin_users_select_own"
on public.admin_users
for select
to authenticated
using (auth.uid() = auth_user_id);

create or replace function public.is_admin_user()
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.admin_users
    where auth_user_id = auth.uid()
  );
$$;

create or replace function public.admin_has_capability(capability text)
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.admin_users
    where auth_user_id = auth.uid()
      and (
        admin_role = 'super_admin'
        or (capability = 'moderate_reports' and can_moderate_reports)
        or (capability = 'review_creators' and can_review_creators)
        or (capability = 'publish_posts' and can_publish_posts)
      )
  );
$$;

drop policy if exists "creator_access_requests_insert_public" on public.creator_access_requests;
create policy "creator_access_requests_insert_public"
on public.creator_access_requests
for insert
to anon, authenticated
with check (
  status = 'submitted'
);

drop policy if exists "creator_access_requests_select_admin" on public.creator_access_requests;
create policy "creator_access_requests_select_admin"
on public.creator_access_requests
for select
to authenticated
using (public.admin_has_capability('review_creators'));

drop policy if exists "user_creator_follows_select_authenticated" on public.user_creator_follows;
create policy "user_creator_follows_select_authenticated"
on public.user_creator_follows
for select
to authenticated
using (true);

drop policy if exists "user_creator_follows_insert_own" on public.user_creator_follows;
create policy "user_creator_follows_insert_own"
on public.user_creator_follows
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "user_creator_follows_delete_own" on public.user_creator_follows;
create policy "user_creator_follows_delete_own"
on public.user_creator_follows
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_student_follows_select_authenticated" on public.user_student_follows;
create policy "user_student_follows_select_authenticated"
on public.user_student_follows
for select
to authenticated
using (true);

drop policy if exists "user_student_follows_insert_own" on public.user_student_follows;
create policy "user_student_follows_insert_own"
on public.user_student_follows
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "user_student_follows_delete_own" on public.user_student_follows;
create policy "user_student_follows_delete_own"
on public.user_student_follows
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_saved_content_select_own" on public.user_saved_content;
create policy "user_saved_content_select_own"
on public.user_saved_content
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_saved_content_insert_own" on public.user_saved_content;
create policy "user_saved_content_insert_own"
on public.user_saved_content
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "user_saved_content_delete_own" on public.user_saved_content;
create policy "user_saved_content_delete_own"
on public.user_saved_content
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_blocked_content_select_own" on public.user_blocked_content;
create policy "user_blocked_content_select_own"
on public.user_blocked_content
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_blocked_content_insert_own" on public.user_blocked_content;
create policy "user_blocked_content_insert_own"
on public.user_blocked_content
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "user_blocked_content_delete_own" on public.user_blocked_content;
create policy "user_blocked_content_delete_own"
on public.user_blocked_content
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_blocked_creators_select_own" on public.user_blocked_creators;
create policy "user_blocked_creators_select_own"
on public.user_blocked_creators
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_blocked_creators_insert_own" on public.user_blocked_creators;
create policy "user_blocked_creators_insert_own"
on public.user_blocked_creators
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "user_blocked_creators_delete_own" on public.user_blocked_creators;
create policy "user_blocked_creators_delete_own"
on public.user_blocked_creators
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_content_interactions_select_own" on public.user_content_interactions;
create policy "user_content_interactions_select_own"
on public.user_content_interactions
for select
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "user_content_interactions_insert_own" on public.user_content_interactions;
create policy "user_content_interactions_insert_own"
on public.user_content_interactions
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "post_comments_select_authenticated" on public.post_comments;
create policy "post_comments_select_authenticated"
on public.post_comments
for select
to authenticated
using (status = 'active');

drop policy if exists "post_comments_insert_own" on public.post_comments;
create policy "post_comments_insert_own"
on public.post_comments
for insert
to authenticated
with check (auth.uid() = auth_user_id and status = 'active');

drop policy if exists "content_reports_insert_own" on public.content_reports;
create policy "content_reports_insert_own"
on public.content_reports
for insert
to authenticated
with check (auth.uid() = auth_user_id and status = 'submitted');

drop policy if exists "content_reports_select_admin" on public.content_reports;
create policy "content_reports_select_admin"
on public.content_reports
for select
to authenticated
using (public.admin_has_capability('moderate_reports'));

drop policy if exists "post_reactions_select_authenticated" on public.post_reactions;
create policy "post_reactions_select_authenticated"
on public.post_reactions
for select
to authenticated
using (true);

drop policy if exists "post_reactions_insert_own" on public.post_reactions;
create policy "post_reactions_insert_own"
on public.post_reactions
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "post_reactions_update_own" on public.post_reactions;
create policy "post_reactions_update_own"
on public.post_reactions
for update
to authenticated
using (auth.uid() = auth_user_id)
with check (auth.uid() = auth_user_id);

drop policy if exists "post_reactions_delete_own" on public.post_reactions;
create policy "post_reactions_delete_own"
on public.post_reactions
for delete
to authenticated
using (auth.uid() = auth_user_id);

drop policy if exists "post_reposts_select_authenticated" on public.post_reposts;
create policy "post_reposts_select_authenticated"
on public.post_reposts
for select
to authenticated
using (true);

drop policy if exists "post_reposts_insert_own" on public.post_reposts;
create policy "post_reposts_insert_own"
on public.post_reposts
for insert
to authenticated
with check (auth.uid() = auth_user_id);

drop policy if exists "post_reposts_delete_own" on public.post_reposts;
create policy "post_reposts_delete_own"
on public.post_reposts
for delete
to authenticated
using (auth.uid() = auth_user_id);

create or replace function public.claim_creator_access(request_email text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  current_auth_user_id uuid := auth.uid();
  approved_request public.creator_access_requests%rowtype;
begin
  if current_auth_user_id is null then
    raise exception 'Authentication required to claim creator access.';
  end if;

  select *
  into approved_request
  from public.creator_access_requests
  where lower(contact_email) = lower(trim(request_email))
    and status = 'approved'
  order by created_at desc
  limit 1;

  if not found then
    raise exception 'No approved non-student access request was found for this email.';
  end if;

  if approved_request.invited_auth_user_id is not null
     and approved_request.invited_auth_user_id <> current_auth_user_id then
    raise exception 'This approved access request is already linked to another account.';
  end if;

  if exists (
    select 1
    from public.creator_profiles
    where handle = approved_request.requested_handle
      and auth_user_id is not null
      and auth_user_id <> current_auth_user_id
  ) then
    raise exception 'This creator profile is already linked to another account.';
  end if;

  insert into public.creator_profiles (
    auth_user_id,
    handle,
    display_name,
    role_title,
    organization,
    bio,
    creator_type,
    verification_status,
    is_verified,
    can_publish,
    avatar_url,
    topic_summary,
    website_url
  )
  values (
    current_auth_user_id,
    approved_request.requested_handle,
    approved_request.display_name,
    approved_request.role_title,
    approved_request.organization,
    approved_request.application_bio,
    case approved_request.applicant_type
      when 'publisher' then 'other'
      when 'educator' then 'educator'
      when 'advisor' then 'advisor'
      when 'institution' then 'institution'
      when 'researcher' then 'researcher'
      else 'other'
    end,
    'approved',
    true,
    true,
    null,
    approved_request.credential_summary,
    approved_request.website_url
  )
  on conflict (handle) do update
  set
    auth_user_id = excluded.auth_user_id,
    display_name = excluded.display_name,
    role_title = excluded.role_title,
    organization = excluded.organization,
    bio = excluded.bio,
    creator_type = excluded.creator_type,
    verification_status = excluded.verification_status,
    is_verified = excluded.is_verified,
    can_publish = excluded.can_publish,
    topic_summary = excluded.topic_summary,
    website_url = excluded.website_url,
    updated_at = now();

  update public.creator_access_requests
  set invited_auth_user_id = current_auth_user_id
  where id = approved_request.id;
end;
$$;

drop function if exists public.get_my_creator_session();

create function public.get_my_creator_session()
returns table (
  id uuid,
  handle text,
  display_name text,
  role_title text,
  organization text,
  bio text,
  website_url text,
  verification_status text,
  is_verified boolean,
  can_publish boolean,
  profile_setup_completed boolean,
  created_at timestamptz,
  updated_at timestamptz
)
language sql
security definer
set search_path = public
as $$
  select
    cp.id,
    cp.handle,
    cp.display_name,
    cp.role_title,
    cp.organization,
    cp.bio,
    cp.website_url,
    cp.verification_status,
    cp.is_verified,
    cp.can_publish,
    cp.profile_setup_completed,
    cp.created_at,
    cp.updated_at
  from public.creator_profiles cp
  where cp.auth_user_id = auth.uid()
  limit 1;
$$;

drop function if exists public.update_my_creator_profile(text, text, text, text, text, boolean);

create function public.update_my_creator_profile(
  display_name_input text,
  role_title_input text,
  organization_input text,
  bio_input text,
  website_url_input text,
  profile_setup_completed_input boolean
)
returns table (
  id uuid,
  handle text,
  display_name text,
  role_title text,
  organization text,
  bio text,
  website_url text,
  verification_status text,
  is_verified boolean,
  can_publish boolean,
  profile_setup_completed boolean,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required to update creator profile.';
  end if;

  return query
  update public.creator_profiles cp
  set
    display_name = trim(display_name_input),
    role_title = trim(role_title_input),
    organization = trim(organization_input),
    bio = trim(bio_input),
    website_url = nullif(trim(coalesce(website_url_input, '')), ''),
    profile_setup_completed = profile_setup_completed_input,
    updated_at = now()
  where cp.auth_user_id = auth.uid()
  returning
    cp.id,
    cp.handle,
    cp.display_name,
    cp.role_title,
    cp.organization,
    cp.bio,
    cp.website_url,
    cp.verification_status,
    cp.is_verified,
    cp.can_publish,
    cp.profile_setup_completed,
    cp.created_at,
    cp.updated_at;
end;
$$;

drop function if exists public.get_public_student_profile(uuid);

create function public.get_public_student_profile(target_auth_user_id uuid)
returns table (
  auth_user_id uuid,
  display_name text,
  handle text,
  school text,
  standing text,
  current_major text,
  primary_goal text,
  follower_count integer,
  following_count integer,
  comment_count integer,
  repost_count integer
)
language sql
security definer
set search_path = public
as $$
  select
    up.auth_user_id,
    coalesce(
      nullif(trim(up.preferred_name), ''),
      nullif(trim(up.full_name), ''),
      nullif(trim(concat_ws(' ', up.first_name, up.last_name)), ''),
      nullif(trim(up.username), ''),
      'Student'
    ) as display_name,
    nullif(trim(up.username), '') as handle,
    coalesce(up.school, '') as school,
    coalesce(up.standing, '') as standing,
    coalesce(up.current_major, '') as current_major,
    coalesce(up.primary_goal, '') as primary_goal,
    (
      select count(*)::integer
      from public.user_student_follows usf
      where usf.target_user_id = up.auth_user_id
    ) as follower_count,
    (
      select (
        coalesce((select count(*) from public.user_student_follows usf where usf.auth_user_id = up.auth_user_id), 0) +
        coalesce((select count(*) from public.user_creator_follows ucf where ucf.auth_user_id = up.auth_user_id), 0)
      )::integer
    ) as following_count,
    (
      select count(*)::integer
      from public.post_comments pc
      where pc.auth_user_id = up.auth_user_id
        and pc.status = 'active'
    ) as comment_count,
    (
      select count(*)::integer
      from public.post_reposts pr
      where pr.auth_user_id = up.auth_user_id
    ) as repost_count
  from public.user_profiles up
  where up.auth_user_id = target_auth_user_id
  limit 1;
$$;

drop function if exists public.list_public_following(uuid);

create function public.list_public_following(target_auth_user_id uuid)
returns table (
  entry_kind text,
  auth_user_id uuid,
  creator_profile_id uuid,
  display_name text,
  handle text,
  subtitle text,
  is_verified boolean
)
language sql
security definer
set search_path = public
as $$
  select
    'student'::text as entry_kind,
    up.auth_user_id,
    null::uuid as creator_profile_id,
    coalesce(
      nullif(trim(up.preferred_name), ''),
      nullif(trim(up.full_name), ''),
      nullif(trim(concat_ws(' ', up.first_name, up.last_name)), ''),
      nullif(trim(up.username), ''),
      'Student'
    ) as display_name,
    nullif(trim(up.username), '') as handle,
    coalesce(
      nullif(trim(concat_ws(' • ', nullif(up.school, ''), nullif(up.standing, ''), nullif(up.current_major, ''))), ''),
      'Student'
    ) as subtitle,
    false as is_verified
  from public.user_student_follows usf
  join public.user_profiles up on up.auth_user_id = usf.target_user_id
  where usf.auth_user_id = target_auth_user_id

  union all

  select
    'creator'::text as entry_kind,
    cp.auth_user_id,
    cp.id as creator_profile_id,
    cp.display_name,
    cp.handle,
    coalesce(
      nullif(trim(concat_ws(' • ', nullif(cp.role_title, ''), nullif(cp.organization, ''))), ''),
      'Trusted voice'
    ) as subtitle,
    cp.is_verified
  from public.user_creator_follows ucf
  join public.creator_profiles cp on cp.id = ucf.creator_profile_id
  where ucf.auth_user_id = target_auth_user_id

  order by display_name;
$$;

drop function if exists public.list_public_student_followers(uuid);

create function public.list_public_student_followers(target_auth_user_id uuid)
returns table (
  entry_kind text,
  auth_user_id uuid,
  creator_profile_id uuid,
  display_name text,
  handle text,
  subtitle text,
  is_verified boolean
)
language sql
security definer
set search_path = public
as $$
  select
    case when cp.id is not null then 'creator' else 'student' end as entry_kind,
    coalesce(cp.auth_user_id, up.auth_user_id) as auth_user_id,
    cp.id as creator_profile_id,
    case
      when cp.id is not null then cp.display_name
      else coalesce(
        nullif(trim(up.preferred_name), ''),
        nullif(trim(up.full_name), ''),
        nullif(trim(concat_ws(' ', up.first_name, up.last_name)), ''),
        nullif(trim(up.username), ''),
        'Student'
      )
    end as display_name,
    case when cp.id is not null then cp.handle else nullif(trim(up.username), '') end as handle,
    case
      when cp.id is not null then coalesce(
        nullif(trim(concat_ws(' • ', nullif(cp.role_title, ''), nullif(cp.organization, ''))), ''),
        'Trusted voice'
      )
      else coalesce(
        nullif(trim(concat_ws(' • ', nullif(up.school, ''), nullif(up.standing, ''), nullif(up.current_major, ''))), ''),
        'Student'
      )
    end as subtitle,
    coalesce(cp.is_verified, false) as is_verified
  from public.user_student_follows usf
  left join public.creator_profiles cp
    on cp.auth_user_id = usf.auth_user_id
    and cp.is_verified = true
    and cp.can_publish = true
  left join public.user_profiles up
    on up.auth_user_id = usf.auth_user_id
  where usf.target_user_id = target_auth_user_id
  order by display_name;
$$;

drop function if exists public.list_public_creator_followers(uuid);

create function public.list_public_creator_followers(target_creator_profile_id uuid)
returns table (
  entry_kind text,
  auth_user_id uuid,
  creator_profile_id uuid,
  display_name text,
  handle text,
  subtitle text,
  is_verified boolean
)
language sql
security definer
set search_path = public
as $$
  select
    case when cp.id is not null then 'creator' else 'student' end as entry_kind,
    coalesce(cp.auth_user_id, up.auth_user_id) as auth_user_id,
    cp.id as creator_profile_id,
    case
      when cp.id is not null then cp.display_name
      else coalesce(
        nullif(trim(up.preferred_name), ''),
        nullif(trim(up.full_name), ''),
        nullif(trim(concat_ws(' ', up.first_name, up.last_name)), ''),
        nullif(trim(up.username), ''),
        'Student'
      )
    end as display_name,
    case when cp.id is not null then cp.handle else nullif(trim(up.username), '') end as handle,
    case
      when cp.id is not null then coalesce(
        nullif(trim(concat_ws(' • ', nullif(cp.role_title, ''), nullif(cp.organization, ''))), ''),
        'Trusted voice'
      )
      else coalesce(
        nullif(trim(concat_ws(' • ', nullif(up.school, ''), nullif(up.standing, ''), nullif(up.current_major, ''))), ''),
        'Student'
      )
    end as subtitle,
    coalesce(cp.is_verified, false) as is_verified
  from public.user_creator_follows ucf
  left join public.creator_profiles cp
    on cp.auth_user_id = ucf.auth_user_id
    and cp.is_verified = true
    and cp.can_publish = true
  left join public.user_profiles up
    on up.auth_user_id = ucf.auth_user_id
  where ucf.creator_profile_id = target_creator_profile_id
  order by display_name;
$$;

drop function if exists public.admin_review_creator_post(uuid, text, text);

create function public.admin_review_creator_post(
  target_post_id uuid,
  review_action text,
  moderation_notes text default ''
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.admin_has_capability('publish_posts') then
    raise exception 'Post publishing access required.';
  end if;

  if review_action = 'approve' then
    update public.creator_posts
    set
      publication_status = 'published',
      moderation_notes = trim(coalesce(moderation_notes, '')),
      published_at = coalesce(published_at, now()),
      updated_at = now()
    where id = target_post_id;
  elsif review_action = 'reject' then
    update public.creator_posts
    set
      publication_status = 'rejected',
      moderation_notes = trim(coalesce(moderation_notes, '')),
      updated_at = now()
    where id = target_post_id;
  elsif review_action = 'archive' then
    update public.creator_posts
    set
      publication_status = 'archived',
      moderation_notes = trim(coalesce(moderation_notes, '')),
      updated_at = now()
    where id = target_post_id;
  else
    raise exception 'Unsupported post review action: %', review_action;
  end if;

  if not found then
    raise exception 'Creator post not found.';
  end if;
end;
$$;

drop function if exists public.admin_review_content_report(uuid, text);

create function public.admin_review_content_report(
  target_report_id uuid,
  review_action text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null or not public.admin_has_capability('moderate_reports') then
    raise exception 'Report moderation access required.';
  end if;

  if review_action not in ('resolve', 'dismiss') then
    raise exception 'Unsupported report review action: %', review_action;
  end if;

  update public.content_reports
  set
    status = case
      when review_action = 'resolve' then 'resolved'
      else 'dismissed'
    end,
    updated_at = now()
  where id = target_report_id;

  if not found then
    raise exception 'Content report not found.';
  end if;
end;
$$;

drop function if exists public.admin_review_creator_access_request(uuid, text, text);

create function public.admin_review_creator_access_request(
  target_request_id uuid,
  review_action text,
  reviewer_notes_input text default ''
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  request_row public.creator_access_requests%rowtype;
begin
  if auth.uid() is null or not public.admin_has_capability('review_creators') then
    raise exception 'Creator review access required.';
  end if;

  select *
  into request_row
  from public.creator_access_requests
  where id = target_request_id
  limit 1;

  if not found then
    raise exception 'Creator access request not found.';
  end if;

  if review_action = 'approve' then
    update public.creator_access_requests
    set
      status = 'approved',
      reviewer_notes = trim(coalesce(reviewer_notes_input, '')),
      updated_at = now()
    where id = target_request_id;

    insert into public.creator_profiles (
      auth_user_id,
      handle,
      display_name,
      role_title,
      organization,
      bio,
      creator_type,
      verification_status,
      is_verified,
      can_publish,
      profile_setup_completed,
      avatar_url,
      topic_summary,
      website_url
    )
    values (
      request_row.invited_auth_user_id,
      request_row.requested_handle,
      request_row.display_name,
      request_row.role_title,
      request_row.organization,
      request_row.application_bio,
      case request_row.applicant_type
        when 'publisher' then 'other'
        when 'educator' then 'educator'
        when 'advisor' then 'advisor'
        when 'institution' then 'institution'
        when 'researcher' then 'researcher'
        else 'other'
      end,
      'approved',
      true,
      true,
      false,
      null,
      request_row.credential_summary,
      request_row.website_url
    )
    on conflict (handle) do update
    set
      auth_user_id = coalesce(excluded.auth_user_id, public.creator_profiles.auth_user_id),
      display_name = excluded.display_name,
      role_title = excluded.role_title,
      organization = excluded.organization,
      bio = excluded.bio,
      creator_type = excluded.creator_type,
      verification_status = excluded.verification_status,
      is_verified = excluded.is_verified,
      can_publish = excluded.can_publish,
      profile_setup_completed = excluded.profile_setup_completed,
      topic_summary = excluded.topic_summary,
      website_url = excluded.website_url,
      updated_at = now();
  elsif review_action = 'reject' then
    update public.creator_access_requests
    set
      status = 'rejected',
      reviewer_notes = trim(coalesce(reviewer_notes_input, '')),
      updated_at = now()
    where id = target_request_id;
  elsif review_action = 'in_review' then
    update public.creator_access_requests
    set
      status = 'in_review',
      reviewer_notes = trim(coalesce(reviewer_notes_input, '')),
      updated_at = now()
    where id = target_request_id;
  else
    raise exception 'Unsupported creator access review action: %', review_action;
  end if;
end;
$$;

-- ========================================
-- UPDATED_AT TRIGGERS
-- ========================================

drop trigger if exists trg_admin_users_updated_at on public.admin_users;
create trigger trg_admin_users_updated_at
before update on public.admin_users
for each row execute function public.set_updated_at();

drop trigger if exists trg_creator_profiles_updated_at on public.creator_profiles;
create trigger trg_creator_profiles_updated_at
before update on public.creator_profiles
for each row execute function public.set_updated_at();

drop trigger if exists trg_creator_verification_applications_updated_at on public.creator_verification_applications;
create trigger trg_creator_verification_applications_updated_at
before update on public.creator_verification_applications
for each row execute function public.set_updated_at();

drop trigger if exists trg_creator_access_requests_updated_at on public.creator_access_requests;
create trigger trg_creator_access_requests_updated_at
before update on public.creator_access_requests
for each row execute function public.set_updated_at();

drop trigger if exists trg_creator_posts_updated_at on public.creator_posts;
create trigger trg_creator_posts_updated_at
before update on public.creator_posts
for each row execute function public.set_updated_at();

drop trigger if exists trg_market_updates_updated_at on public.market_updates;
create trigger trg_market_updates_updated_at
before update on public.market_updates
for each row execute function public.set_updated_at();

drop trigger if exists trg_post_comments_updated_at on public.post_comments;
create trigger trg_post_comments_updated_at
before update on public.post_comments
for each row execute function public.set_updated_at();

drop trigger if exists trg_content_reports_updated_at on public.content_reports;
create trigger trg_content_reports_updated_at
before update on public.content_reports
for each row execute function public.set_updated_at();

drop trigger if exists trg_post_reactions_updated_at on public.post_reactions;
create trigger trg_post_reactions_updated_at
before update on public.post_reactions
for each row execute function public.set_updated_at();

drop trigger if exists trg_post_reposts_updated_at on public.post_reposts;
create trigger trg_post_reposts_updated_at
before update on public.post_reposts
for each row execute function public.set_updated_at();

-- ========================================
-- COMMENTS
-- ========================================

comment on table public.creator_profiles is 'Verified or pending Pathivon creators who may publish first-party voices content.';
comment on table public.admin_users is 'Administrative users permitted to review creator requests, posts, and reports.';
comment on table public.creator_access_requests is 'Application intake for non-student publishers, educators, and other external voices requesting Pathivon access.';
comment on table public.creator_verification_applications is 'Application workflow for users requesting verified creator status and publishing rights.';
comment on table public.creator_posts is 'First-party trusted-voices posts published by approved Pathivon creators.';
comment on table public.market_updates is 'Source-backed market or education-news items curated into the Pathivon news layer.';
comment on table public.user_creator_follows is 'User follows of verified creators for the trusted-voices feed.';
comment on table public.user_topic_follows is 'User follows of topics, majors, careers, industries, schools, and related content tags.';
comment on table public.post_comments is 'One-level comments on trusted-voice posts by authenticated students or creators.';
comment on table public.content_reports is 'User-submitted moderation reports on trusted-voice posts or comments.';
comment on table public.post_reactions is 'One reaction per authenticated user per trusted-voice post.';
comment on table public.post_reposts is 'One repost per authenticated user per trusted-voice post.';
