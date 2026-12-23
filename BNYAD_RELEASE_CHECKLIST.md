# BNYAD scanner and interface release gates

This is a verification handoff. Production, billing and submission remain on hold pending separate approval. There is no new store version assigned by this verification.

## Evidence before staging

- [x] Check scanner contracts from the 1.0.8 and 1.0.9 clients (recognition v2), the 1.0.10 source (visual review) and the next client (opt-in portions) with one and two images using an injected offline provider.
- [x] Check manual recovery after simulated HTTP 503, explicit confirmation, one save and defensive handling of unavailable or ambiguous nutrition.
- [x] Replay the previous biryani response and check Sorani fallback and catalog totals. No measured weight exists. Avoid claims about portion accuracy or benefits of two views.
- [x] Check all primary tabs, sign-in and onboarding at 320 × 640, 844 × 390 and 1024 × 1366 in English, Arabic and Sorani. Preserve the existing device families.
- [x] Run Flutter analysis, widget tests, visual comparisons and backend tests. Verify fixture tests are isolated from production.

## Backend first, after deployment approval

1. Record the serving Vercel deployment ID and known-good application version. Confirm rollback access, backups and existing production variables. Inspect settings without exporting their secret values.
2. Verify production catalog revision, active food IDs and reference nutrition against the reviewed local snapshot. The local catalog does not establish the contents of the live database. Review catalog differences separately. Never replace IDs, reset tables or import a seed as part of this deployment.
3. Check authenticated access, adult profile, current sharing consent, Premium, quotas, concurrency, cost controls, request limits and production-only configuration. Keep all preview, mock, local transport and evaluation flags off. Check that the consent notice and actual image handling agree.
4. Stage the verified backend commit without switching public traffic. Run read-only health, catalog and version checks. Use isolated fixtures for provider and save tests. No new Gemini traffic, purchases or production test writes without separate authorization.
5. Promote the backend only after compatibility and rollback gates pass. Observe old-client errors, scan saves, quota rejections, 503 rates and latency. Restore the previous deployment if critical failures appear before mobile rollout. If new clients have shipped, roll back only to a version that accepts their request format or roll forward with a compatible fix.

## Mobile release, after separate approval

1. Confirm the highest uploaded versions in both consoles and allocate fresh numbers. Existing 1.0.10 (26) is the source baseline. Use existing bundle identifiers, signing assets, production endpoints and approved store configuration. Exclude dev targets, fixtures, fallback keys and service secrets.
2. Build signed Android and iOS packages. Verify permissions, profile and entitlements including camera, photos, notifications, HealthKit and Health Connect. Inspect the final packages and run startup checks on clean installs and upgrades.
3. Test the exact distributed packages internally first. On authorized test accounts, check login and OTP, session restart, retained history, favorites, settings, real steps and unchanged calorie allowance, push in the background, store pricing and sandbox restoration. Check camera, photo picker, manual barcode entry, ingredient changes and one confirmed log. Avoid real purchases. A live scan requires new authorization.
4. Recheck with VoiceOver and TalkBack, larger text, dark and light, and both RTL languages. Review scanner uncertainty and error copy with a fluent Sorani reader. Record device, OS, version and result.
5. Only after approval for public distribution, submit Android then iOS to the existing listings, use staged or phased release where available, record review status independently, monitor crash-free sessions, authentication, purchase and scan errors, and pause expansion on regression. Never claim publication based on processing or review alone.
