# ALTER — current delivery status (2026-12-06)

**Dedicated backend:** gyewvmhzcymoisaggqij, São Paulo, ACTIVE_HEALTHY. Four migrations applied (core, profile_media, sync_contacts, notifications_presence). 15/15 app tables RLS-enabled; private storage bucket alter-profile (JPEG <=1 MiB); anonymous contact, match, notifications and sync denied; authenticated direct private schema access and sync writes denied. Realtime publication includes public.alter_sync. CI runs 1–4, 6–7 confirmed success. Later commits pending validation. No other app changed or paid service authorized.

**Remaining release blockers:** GitHub Pages deployment not run (workflow opt-in); auth Site URL, redirect allowlist and custom SMTP must be configured in dashboard, then real account and recovery verified. LiveKit server token issuance, TURN, call consent/termination, and two-device validation absent; video remains disabled. No complete geographic catalog, proximity, localization, moderation admin/appeals, account deletion/export, final 3D/photo assets, full browser/accessibility/performance/security audits. Existing signed photo URLs expire within 90 seconds, not instantaneous revocation. Definer RPC advisor warnings require review; no-policy private RLS tables intentional. No claim that all 32 engines are finished.

## Historical milestones (superseded environment status)
# ALTER status — foundation + database contract

This is NOT a completed application. No backend project provisioned; migrations not applied to hosted Supabase. CI is pending. All claims below refer to committed code, not production verification.

| Engine | State | Evidence / gap |
|---|---|---|
| E01 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E02 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E03 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E04 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E05 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E06 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E07 | NOT_STARTED | Remaining requirements in master directive |
| E08 | BLOCKED | LiveKit/TURN configuration and real device validation required |
| E09 | NOT_STARTED | Remaining requirements in master directive |
| E10 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E11 | NOT_STARTED | Remaining requirements in master directive |
| E12 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E13 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E14 | NOT_STARTED | Remaining requirements in master directive |
| E15 | NOT_STARTED | Remaining requirements in master directive |
| E16 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E17 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E18 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E19 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E20 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E21 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E22 | NOT_STARTED | Remaining requirements in master directive |
| E23 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E24 | NOT_STARTED | Remaining requirements in master directive |
| E25 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E26 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E27 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E28 | NOT_STARTED | Remaining requirements in master directive |
| E29 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E30 | IN_PROGRESS | Initial code/contracts; incomplete, not hosted or fully tested |
| E31 | NOT_STARTED | Remaining requirements in master directive |
| E32 | NOT_STARTED | Remaining requirements in master directive |

P00–P26 and A01–A20: not verified; see master directive. SQL integration suite uses isolated PostgreSQL auth stubs, not a hosted Supabase or two actual devices. Global transaction lock is a scaling constraint. No geography, media uploads, localization catalogs, real RTC, websocket subscriptions, full moderation UI, contact requests, notification system, service worker, production audit, or physical-device verification yet. SVG mark is an approximation of approved chrome sculpture, not final photorealistic asset. No other apps touched.

## Media and preview milestone
Added LiveKit browser adapter (not wired to active calls; server token/termination absent), explicit local camera preflight, report UI, device-local sound preferences, basic focus trap and visual viewport keyboard handling. No real media connection tested. Added opt-in Pages workflow (not enabled or published). Remaining scope and acceptance gates unchanged. CI pending for this commit.

## Profile media milestone
E11/E20 initial JPEG compression, private storage policy, four revision-controlled photo slots, real upload/replace/remove and signed URLs added. SQL test covers read permissions, blocked viewer and reference-safe deletion using storage stubs. Requires actual hosted Storage validation. Existing signed URLs can remain valid up to 90 seconds after blocking; immediate revocation requires a stricter delivery architecture, a release blocker. No server-side byte inspection, crop UI, video uploads, orphan sweeper or physical-device tests yet. CI pending.

## Dedicated hosted project and contacts
ALTER project gyewvmhzcymoisaggqij ACTIVE_HEALTHY, core and profile_media applied, 11/11 private tables RLS enabled, private JPEG bucket verified, anonymous match denied. CI runs 1–4 succeeded. Added user-scoped Realtime invalidation, contact request/decision, privacy, archive, unread and previews. Realtime subscription delivery and full user journeys remain unverified. Auth URL/SMTP not configured through available integration. Advisors report intentional private no-policy tables and authenticated definer RPC warnings; review remains necessary. No other project modified.

## Notification and privacy milestone
Persisted private notification events for messages/requests/acceptance; notification UI, read state, real presence flag, list/unblock users. New isolated tests for request privacy, acceptance, archival, own-user sync RLS and block/unblock. No push notifications or complete preferences yet; no real device verification. Auth SMTP/redirect remains manual. CI pending.

## Experience and PWA milestone
Added match-reveal motion tied to actual session state (own photo and peer initial), first-gesture audio unlock correction, preference conflict refresh, generated public-asset-only offline service worker, update prompt deferred during active/queued sessions. No private API caching. Install and browser update behavior still needs device verification. Hosted migrations core, profile_media, sync_contacts, notifications_presence applied, 15/15 relevant tables RLS enabled, Realtime table in publication. CI 6 passed; subsequent runs pending.

## Reference-led visual correction
Rebuilt homepage, live hub, optical ring, brand assets, navigation, portrait discovery, conversation rows and profile layout. Preserved real backend handlers and current media blockers. No DB changes. CI and Pages verification pending; external browser could not reach site from inspection environment. SVG art is a vector approximation of chrome, not final 3D render.
