# Pathivon Moderation and Enforcement Policy

## Purpose

This document defines how Pathivon should handle content and account enforcement across students, creators, and admins.

It is an operational draft for product and moderation design, not final legal language.

## Moderation Inputs

Pathivon may moderate content through a mixed system of:

- user reports
- automated detection
- human review
- proactive trust and safety review

## Content and Account Types Covered

This policy applies to:

- creator posts
- comments
- reposts
- profile content
- creator applications
- follow and interaction abuse where relevant

## Review Priorities

Higher-priority review should apply to:

- threats or violence
- self-harm content
- child safety issues
- impersonation
- creator misinformation with real student harm potential
- privacy violations
- repeated harassment

## Suggested Enforcement Levels

### Level 0: No Action

Use when:

- the report is unsupported
- the content does not violate policy
- the context materially changes the interpretation

Actions:

- dismiss report
- log outcome

### Level 1: Educational Warning

Use when:

- the issue is minor
- there is low user harm
- the behavior appears careless rather than malicious

Actions:

- warning
- guidance to edit or avoid repeat conduct

### Level 2: Content Restriction

Use when:

- the specific content violates guidelines
- removal of the content is enough to address the issue

Actions:

- remove or hide post/comment
- prevent reposting or amplification
- note policy reason

### Level 3: Temporary Feature Restriction

Use when:

- the user repeats violations
- the content pattern is risky
- behavior suggests spam, manipulation, or repeated low-quality abuse

Actions:

- temporary commenting restriction
- temporary posting restriction
- temporary creator publishing lock

### Level 4: Suspension

Use when:

- there is severe misconduct
- repeated violations continue after prior action
- there is significant platform or user harm

Actions:

- temporary full-account suspension
- creator verification suspension

### Level 5: Permanent Removal

Use when:

- the conduct is egregious
- the user is clearly unfit for the platform
- fraud, abuse, exploitation, or repeated severe misconduct is established

Actions:

- permanent account ban
- permanent creator access removal

## Creator-Specific Enforcement

Creators should face stricter enforcement where trust is central. These issues should be treated seriously:

- fabricated credentials
- undisclosed conflicts of interest
- repeated false factual claims
- exploitative student targeting
- source manipulation

Creator-specific penalties may include:

- verification removal
- publishing rights removal
- content pre-review requirement

## Automated Detection Guidance

Automated systems should be used for:

- spam detection
- duplicate content
- high-risk keywords
- link abuse
- impersonation signals
- repeated report clustering

Automated systems should not be the final basis for severe account action without human review, except in narrow emergency cases.

## Human Review Guidance

Human moderators should review:

- escalated reports
- creator content
- disputed misinformation cases
- harassment context
- appeal decisions
- severe enforcement actions

## Appeals

Appeals should be available for at least:

- content removals
- creator rejections
- creator publishing restrictions
- suspensions
- bans

Suggested appeal rules:

- user must identify the specific decision
- appeal must be submitted within a defined window
- repeated duplicate appeals may be closed
- severe safety-related actions may remain final

## Suggested Operational Statuses

### Reports

- `submitted`
- `in_review`
- `resolved`
- `dismissed`

### Creator Posts

- `draft`
- `pending_review`
- `published`
- `rejected`
- `archived`

### Creator Access Requests

- `submitted`
- `in_review`
- `approved`
- `rejected`
- `withdrawn`

## Logging and Audit

Moderation actions should record:

- target content or account
- action type
- moderator identity or admin role
- timestamp
- reason
- optional reviewer notes

## Implementation Guidance

The app should eventually support:

- report intake
- admin queue views
- moderation notes
- appeal intake
- action history
- policy-linked reason codes

Reason codes should map cleanly to the Community Guidelines and Creator Standards docs so moderation decisions remain consistent.
