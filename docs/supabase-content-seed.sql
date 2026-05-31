-- Pathivon content bootstrap seed
-- Purpose:
-- 1) Populate a small initial set of trusted voices
-- 2) Populate a small initial set of market updates
-- 3) Verify Home and Explore are reading real Supabase content
--
-- Safe to rerun: uses fixed UUIDs and upserts/no-op tag inserts.
-- Run after: docs/supabase-content-schema.sql

begin;

-- ========================================
-- TRUSTED VOICES / CREATOR PROFILES
-- ========================================

insert into public.creator_profiles (
  id,
  handle,
  display_name,
  role_title,
  organization,
  bio,
  creator_type,
  verification_status,
  is_verified,
  can_publish,
  topic_summary,
  website_url
)
values
  (
    '30000000-0000-0000-0000-000000000001',
    'maya-chen',
    'Maya Chen',
    'Engineering pathways educator',
    'Pathivon Educator Network',
    'Translates technical-path decisions into clearer course, portfolio, and internship moves.',
    'educator',
    'approved',
    true,
    true,
    'engineering, technology, internships, secondary-path',
    'https://pathivon.app/voices/maya-chen'
  ),
  (
    '30000000-0000-0000-0000-000000000002',
    'jordan-brooks',
    'Jordan Brooks',
    'Career strategy educator',
    'Pathivon Educator Network',
    'Focuses on switching-friction, recruiting timing, and how students compare upside versus risk.',
    'educator',
    'approved',
    true,
    true,
    'business, job-market, switching, planning',
    'https://pathivon.app/voices/jordan-brooks'
  ),
  (
    '30000000-0000-0000-0000-000000000003',
    'lena-patel',
    'Lena Patel',
    'Health and graduate pathways advisor',
    'Pathivon Educator Network',
    'Covers graduate-school readiness, stackable credentials, and healthcare path planning.',
    'advisor',
    'approved',
    true,
    true,
    'healthcare, graduate-school, secondary-path, planning',
    'https://pathivon.app/voices/lena-patel'
  ),
  (
    '30000000-0000-0000-0000-000000000004',
    'carmen-ruiz',
    'Carmen Ruiz',
    'Mobility and outcomes advisor',
    'Pathivon Educator Network',
    'Writes about relocation, regional opportunity tradeoffs, and how students time transitions well.',
    'advisor',
    'approved',
    true,
    true,
    'location, planning, job-market, exploration',
    'https://pathivon.app/voices/carmen-ruiz'
  ),
  (
    '30000000-0000-0000-0000-000000000005',
    'pathivon-desk',
    'Pathivon Desk',
    'Editorial and outcomes brief',
    'Pathivon',
    'Curates short briefs that connect public-outcomes data, recruiting windows, and student decision context.',
    'pathivon_team',
    'approved',
    true,
    true,
    'job-market, planning, exploration, technology, business',
    'https://pathivon.app/desk'
  )
on conflict (id) do update
set
  handle = excluded.handle,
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

-- ========================================
-- TRUSTED VOICES / POSTS
-- ========================================

insert into public.creator_posts (
  id,
  creator_profile_id,
  post_type,
  publication_status,
  title,
  slug,
  excerpt,
  body,
  published_at
)
values
  (
    '31000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000002',
    'insight',
    'published',
    'Build a proof plan before you switch, not after',
    'build-a-proof-plan-before-you-switch-not-after',
    'Jordan Brooks breaks down how students can compare a current path against an alternate without overcommitting: validate prerequisite drag, protect one recruiting lane, and create one tangible proof point early.',
    'Jordan Brooks breaks down how students can compare a current path against an alternate without overcommitting: validate prerequisite drag, protect one recruiting lane, and create one tangible proof point early.',
    now() - interval '9 hours'
  ),
  (
    '31000000-0000-0000-0000-000000000002',
    '30000000-0000-0000-0000-000000000001',
    'insight',
    'published',
    'A second path only works when it actually changes your option set',
    'a-second-path-only-works-when-it-actually-changes-your-option-set',
    'Maya Chen outlines when a minor, certificate, or second major meaningfully changes outcomes versus when it only adds workload without adding leverage.',
    'Maya Chen outlines when a minor, certificate, or second major meaningfully changes outcomes versus when it only adds workload without adding leverage.',
    now() - interval '15 hours'
  ),
  (
    '31000000-0000-0000-0000-000000000003',
    '30000000-0000-0000-0000-000000000004',
    'insight',
    'published',
    'Use location as a filter, not a guess',
    'use-location-as-a-filter-not-a-guess',
    'Carmen Ruiz explains why students should separate home location, preferred location, and willingness to relocate before reading too much into opportunity headlines.',
    'Carmen Ruiz explains why students should separate home location, preferred location, and willingness to relocate before reading too much into opportunity headlines.',
    now() - interval '20 hours'
  ),
  (
    '31000000-0000-0000-0000-000000000004',
    '30000000-0000-0000-0000-000000000003',
    'insight',
    'published',
    'Graduate-school readiness is usually a sequencing problem',
    'graduate-school-readiness-is-usually-a-sequencing-problem',
    'Lena Patel maps out how students can use coursework, research, and smaller secondary credentials to create a more coherent graduate-school profile without losing momentum.',
    'Lena Patel maps out how students can use coursework, research, and smaller secondary credentials to create a more coherent graduate-school profile without losing momentum.',
    now() - interval '2 days'
  ),
  (
    '31000000-0000-0000-0000-000000000005',
    '30000000-0000-0000-0000-000000000005',
    'guide',
    'published',
    'Uncertainty is still useful signal when it narrows what you should test next',
    'uncertainty-is-still-useful-signal-when-it-narrows-what-you-should-test-next',
    'If you are undecided, the move is not to wait for certainty. It is to compare a small number of plausible paths, test one quickly, and remove weak options with evidence.',
    'If you are undecided, the move is not to wait for certainty. It is to compare a small number of plausible paths, test one quickly, and remove weak options with evidence.',
    now() - interval '3 days'
  ),
  (
    '31000000-0000-0000-0000-000000000006',
    '30000000-0000-0000-0000-000000000005',
    'guide',
    'published',
    'Cost pressure changes which academic experiments are worth taking',
    'cost-pressure-changes-which-academic-experiments-are-worth-taking',
    'Students trying to reduce debt benefit more from controlled experiments, stackable progress, and lower-friction comparisons than from sweeping direction changes without a timing plan.',
    'Students trying to reduce debt benefit more from controlled experiments, stackable progress, and lower-friction comparisons than from sweeping direction changes without a timing plan.',
    now() - interval '4 days'
  ),
  (
    '31000000-0000-0000-0000-000000000007',
    '30000000-0000-0000-0000-000000000005',
    'guide',
    'published',
    'Internship timing matters more when your path is still moving',
    'internship-timing-matters-more-when-your-path-is-still-moving',
    'If you are comparing multiple routes, protect the recruiting cycle by making one path legible to employers now, even if the broader long-term direction is still evolving.',
    'If you are comparing multiple routes, protect the recruiting cycle by making one path legible to employers now, even if the broader long-term direction is still evolving.',
    now() - interval '5 days'
  )
on conflict (id) do update
set
  creator_profile_id = excluded.creator_profile_id,
  post_type = excluded.post_type,
  publication_status = excluded.publication_status,
  title = excluded.title,
  slug = excluded.slug,
  excerpt = excluded.excerpt,
  body = excluded.body,
  published_at = excluded.published_at,
  updated_at = now();

insert into public.creator_post_tags (creator_post_id, tag_type, tag_value)
values
  ('31000000-0000-0000-0000-000000000001', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000001', 'topic', 'switching'),
  ('31000000-0000-0000-0000-000000000001', 'topic', 'job-market'),
  ('31000000-0000-0000-0000-000000000002', 'topic', 'secondary-path'),
  ('31000000-0000-0000-0000-000000000002', 'topic', 'engineering'),
  ('31000000-0000-0000-0000-000000000002', 'topic', 'business'),
  ('31000000-0000-0000-0000-000000000002', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000003', 'topic', 'location'),
  ('31000000-0000-0000-0000-000000000003', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000003', 'topic', 'exploration'),
  ('31000000-0000-0000-0000-000000000004', 'topic', 'graduate-school'),
  ('31000000-0000-0000-0000-000000000004', 'topic', 'healthcare'),
  ('31000000-0000-0000-0000-000000000004', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000004', 'topic', 'secondary-path'),
  ('31000000-0000-0000-0000-000000000005', 'topic', 'exploration'),
  ('31000000-0000-0000-0000-000000000005', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000006', 'topic', 'cost'),
  ('31000000-0000-0000-0000-000000000006', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000006', 'topic', 'time-to-degree'),
  ('31000000-0000-0000-0000-000000000007', 'topic', 'internships'),
  ('31000000-0000-0000-0000-000000000007', 'topic', 'planning'),
  ('31000000-0000-0000-0000-000000000007', 'topic', 'job-market'),
  ('31000000-0000-0000-0000-000000000007', 'topic', 'exploration')
on conflict (creator_post_id, tag_type, tag_value) do nothing;

-- ========================================
-- SOURCE-BACKED MARKET / NEWS ITEMS
-- ========================================

insert into public.market_updates (
  id,
  update_type,
  ingestion_source,
  source_name,
  source_url,
  title,
  summary,
  pathivon_takeaway,
  published_at,
  is_featured,
  is_active
)
values
  (
    '32000000-0000-0000-0000-000000000001',
    'market_update',
    'manual',
    'Pathivon Signals',
    'https://pathivon.app/signals/data-heavy-roles-proof-of-work',
    'Data-heavy roles are rewarding proof-of-work earlier in the recruiting cycle',
    'Students leaning toward analytics, information systems, or product-adjacent paths are seeing stronger traction when they can show one applied project before internship recruiting peaks.',
    'Students leaning toward analytics, information systems, or product-adjacent paths are seeing stronger traction when they can show one applied project before internship recruiting peaks.',
    now() - interval '1 day',
    true,
    true
  ),
  (
    '32000000-0000-0000-0000-000000000002',
    'market_update',
    'manual',
    'Pathivon Signals',
    'https://pathivon.app/signals/engineering-projects-screening',
    'Employers are still using technical projects as a screen for engineering-adjacent applicants',
    'For students comparing engineering, computer science, or technical secondary paths, one visible project still matters more than adding another vague bullet to a resume.',
    'For students comparing engineering, computer science, or technical secondary paths, one visible project still matters more than adding another vague bullet to a resume.',
    now() - interval '2 days',
    true,
    true
  ),
  (
    '32000000-0000-0000-0000-000000000003',
    'market_update',
    'manual',
    'Pathivon Signals',
    'https://pathivon.app/signals/healthcare-secondary-credentials',
    'Healthcare employers keep favoring students who can pair a major with a narrower credential',
    'Students in health-adjacent programs are seeing better signal when their path includes a clear secondary credential, certification, or specialized track instead of a generic broad plan.',
    'Students in health-adjacent programs are seeing better signal when their path includes a clear secondary credential, certification, or specialized track instead of a generic broad plan.',
    now() - interval '3 days',
    true,
    true
  ),
  (
    '32000000-0000-0000-0000-000000000004',
    'market_update',
    'manual',
    'Pathivon Signals',
    'https://pathivon.app/signals/graduate-path-story',
    'Graduate applications are getting easier to differentiate when students can tell a coherent path story',
    'Students planning for graduate or professional school are standing out when their coursework, projects, and secondary paths all point toward one clear narrative rather than scattered ambition.',
    'Students planning for graduate or professional school are standing out when their coursework, projects, and secondary paths all point toward one clear narrative rather than scattered ambition.',
    now() - interval '4 days',
    false,
    true
  ),
  (
    '32000000-0000-0000-0000-000000000005',
    'market_update',
    'manual',
    'Pathivon Signals',
    'https://pathivon.app/signals/time-to-degree-controlled-switches',
    'Time-to-degree pressure is making controlled switches more valuable than broad resets',
    'When students switch, the strongest moves usually preserve momentum: one prerequisite term, one proof asset, and one recruiting lane that still stays open.',
    'When students switch, the strongest moves usually preserve momentum: one prerequisite term, one proof asset, and one recruiting lane that still stays open.',
    now() - interval '18 hours',
    true,
    true
  )
on conflict (id) do update
set
  update_type = excluded.update_type,
  ingestion_source = excluded.ingestion_source,
  source_name = excluded.source_name,
  source_url = excluded.source_url,
  title = excluded.title,
  summary = excluded.summary,
  pathivon_takeaway = excluded.pathivon_takeaway,
  published_at = excluded.published_at,
  is_featured = excluded.is_featured,
  is_active = excluded.is_active,
  updated_at = now();

insert into public.market_update_tags (market_update_id, tag_type, tag_value)
values
  ('32000000-0000-0000-0000-000000000001', 'topic', 'job-market'),
  ('32000000-0000-0000-0000-000000000001', 'topic', 'internships'),
  ('32000000-0000-0000-0000-000000000001', 'topic', 'technology'),
  ('32000000-0000-0000-0000-000000000001', 'topic', 'business'),
  ('32000000-0000-0000-0000-000000000002', 'topic', 'engineering'),
  ('32000000-0000-0000-0000-000000000002', 'topic', 'technology'),
  ('32000000-0000-0000-0000-000000000002', 'topic', 'internships'),
  ('32000000-0000-0000-0000-000000000002', 'topic', 'job-market'),
  ('32000000-0000-0000-0000-000000000003', 'topic', 'healthcare'),
  ('32000000-0000-0000-0000-000000000003', 'topic', 'secondary-path'),
  ('32000000-0000-0000-0000-000000000003', 'topic', 'job-market'),
  ('32000000-0000-0000-0000-000000000003', 'topic', 'planning'),
  ('32000000-0000-0000-0000-000000000004', 'topic', 'graduate-school'),
  ('32000000-0000-0000-0000-000000000004', 'topic', 'planning'),
  ('32000000-0000-0000-0000-000000000004', 'topic', 'exploration'),
  ('32000000-0000-0000-0000-000000000005', 'topic', 'planning'),
  ('32000000-0000-0000-0000-000000000005', 'topic', 'switching'),
  ('32000000-0000-0000-0000-000000000005', 'topic', 'time-to-degree'),
  ('32000000-0000-0000-0000-000000000005', 'topic', 'job-market')
on conflict (market_update_id, tag_type, tag_value) do nothing;

commit;
