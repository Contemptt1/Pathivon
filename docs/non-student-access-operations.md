# Non-Student Access Operations

This is the current operating workflow for publishers, educators, advisors, institutions, and other non-student voices who apply from the non-student auth page.

## What exists now

Application intake:
- [LoginView.swift](/Users/lukelemay/Documents/ProjectGrad/main/ios/Features/Authentication/LoginView.swift)
- stored in `public.creator_access_requests`

Creator publishing identity:
- [supabase-content-schema.sql](/Users/lukelemay/Documents/ProjectGrad/docs/supabase-content-schema.sql)
- stored in `public.creator_profiles`

Student-to-trusted-voice upgrade flow:
- still separate
- stored in `public.creator_verification_applications`

## Current review states

`creator_access_requests.status` supports:
- `submitted`
- `in_review`
- `approved`
- `rejected`
- `withdrawn`

## Recommended current operator workflow

1. Review queue entries in `creator_access_requests`
2. Move strong candidates to `in_review`
3. Reject weak or incomplete applications with explicit reviewer notes
4. Approve strong applications and create a `creator_profiles` row
5. Later, when the external voice is actually given an auth account, link that auth user to the creator profile

## Important boundary

Approval does **not** automatically create an auth account today.

That is intentional. Right now the system separates:
- access request intake
- creator profile approval
- auth account creation / linking

This is the correct interim design because we do not yet have a dedicated non-student account provisioning flow.

## SQL operator file

Use:
- [supabase-creator-access-review.sql](/Users/lukelemay/Documents/ProjectGrad/docs/supabase-creator-access-review.sql)

That file includes:
- queue inspection
- mark `in_review`
- reject with notes
- approve and create/update a creator profile stub
- link the approved request to an auth user later
- audit approved requests that still have no linked auth account

## Current limitation

An approved non-student applicant still cannot independently finish account creation in the app.

Right now, approved non-student access is operational only if you also create or invite an auth account manually and then link that auth user UUID back into:
- `creator_profiles.auth_user_id`
- `creator_access_requests.invited_auth_user_id`

## Best next product step

Build the non-student provisioning step after approval:

1. applicant is approved
2. Pathivon sends or enables a creator account claim flow
3. applicant creates password / claims account
4. auth user is linked automatically to `creator_profiles`

Until that exists, the SQL workflow is enough to operate the queue, but it is still partially manual.
