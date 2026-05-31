-- Pathivon non-student access review workflow
-- Use these queries in Supabase SQL Editor to operate the publisher / educator queue.

-- =========================================================
-- 1. View the queue
-- =========================================================

select
  id,
  contact_email,
  requested_handle,
  display_name,
  applicant_type,
  organization,
  status,
  created_at
from public.creator_access_requests
order by created_at desc;

-- Only open requests
select
  id,
  contact_email,
  requested_handle,
  display_name,
  applicant_type,
  organization,
  status,
  created_at
from public.creator_access_requests
where status in ('submitted', 'in_review')
order by created_at desc;

-- =========================================================
-- 2. Move a request into review
-- Replace REQUEST_ID with the request UUID.
-- =========================================================

update public.creator_access_requests
set
  status = 'in_review',
  reviewer_notes = ''
where id = 'REQUEST_ID';

-- =========================================================
-- 3. Reject a request
-- Replace REQUEST_ID and rejection note.
-- =========================================================

update public.creator_access_requests
set
  status = 'rejected',
  reviewer_notes = 'Rejected: add a clear publication site and stronger credential evidence before reapplying.'
where id = 'REQUEST_ID';

-- =========================================================
-- 4. Approve a request and create a creator profile stub
-- Replace REQUEST_ID.
--
-- This does three things:
-- 1) marks the request approved
-- 2) creates or updates a creator profile
-- 3) leaves auth_user_id null until the non-student account is created and linked
-- =========================================================

with approved_request as (
  update public.creator_access_requests
  set
    status = 'approved',
    reviewer_notes = 'Approved for non-student Pathivon access.'
  where id = 'REQUEST_ID'
  returning *
)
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
select
  null,
  requested_handle,
  display_name,
  role_title,
  organization,
  application_bio,
  case applicant_type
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
  credential_summary,
  website_url
from approved_request
on conflict (handle) do update
set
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

-- =========================================================
-- 5. Link the approved request and creator profile to an auth account later
--
-- Replace:
-- AUTH_USER_ID with the auth.users UUID
-- CONTACT_EMAIL with the approved applicant email
-- =========================================================

with approved_request as (
  select id, requested_handle
  from public.creator_access_requests
  where contact_email = 'CONTACT_EMAIL'
    and status = 'approved'
  order by created_at desc
  limit 1
)
update public.creator_profiles
set auth_user_id = 'AUTH_USER_ID'
where handle = (select requested_handle from approved_request);

with approved_request as (
  select id
  from public.creator_access_requests
  where contact_email = 'CONTACT_EMAIL'
    and status = 'approved'
  order by created_at desc
  limit 1
)
update public.creator_access_requests
set invited_auth_user_id = 'AUTH_USER_ID'
where id = (select id from approved_request);

-- =========================================================
-- 6. Audit approved creators with no linked auth account
-- =========================================================

select
  car.id as request_id,
  car.contact_email,
  car.requested_handle,
  cp.id as creator_profile_id,
  cp.auth_user_id,
  cp.display_name,
  cp.can_publish,
  car.created_at
from public.creator_access_requests car
left join public.creator_profiles cp
  on cp.handle = car.requested_handle
where car.status = 'approved'
  and cp.auth_user_id is null
order by car.created_at desc;
