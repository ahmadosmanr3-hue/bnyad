# BNYAD AI scanner recognition fix report

25 December 2026. Branch `codex/bnyad-food-system-phase-2` in both repositories.

**Status: code complete and tested offline. Real recognition is not yet proven.** No Gemini request was made during this work, and no burger has ever been tested against live Gemini. Nothing was deployed or submitted to a store.

## Root cause

### The burger shown as "Rice and grilled chicken"

Simulated data was used. The screen came from the test-only **BNYAD Dev** build left on the iPhone after the 22 December camera check. That build never sends photos to Gemini. It returned the same scripted plate for every scan: 450 g rice plus 150 g chicken, 832.5 kcal. This was not a wrong reading of the burger; no reading took place. The public BNYAD app is separate.

The label was small and the scripted title looked like a real answer, so the result was easy to mistake for a real one.

### Weaknesses found in the real scanner

- The generic cheeseburger in the catalog was never offered to Gemini as a possible match.
- Six offered foods, including chicken tenders entries, do not exist in the live catalog, so they could never receive nutrition values.
- The instructions did not separate naming the food from matching it to the catalog.
- A burger with fries and a drink could not be represented.

### The Samsung "unavailable" and "too many requests" messages

These were real failures, not simulated ones. The likely sequence is that the first request failed, that attempt still counted toward the short-term limit, and an immediate retry was then refused. **The cause of the first failure is not confirmed.**

## What changed

| Area | Change |
|---|---|
| Simulated answers | Refused by default for every AI feature, and always refused in release builds. Only the demo, preview and local-backend entry points and tests opt in. |
| Test label | A red banner says the result is a scripted example, not a reading of the photo. Automatic scripted food titles start with `[TEST]`. |
| Recognition | Gemini is told to name what is visible first, compare look-alikes, then match the catalog. It must not rename a food to the nearest entry or assume the type of meat. |
| Catalog matching | More burgers, fried chicken, pizza, wraps and regional dishes are offered, and only foods the server can price. Search accepts burger, pizza, fries, nugget and falafel names in English, Arabic and Sorani. |
| Meals | A dish can be logged beside sides and drinks. The app and server both reject a dish counted together with its own ingredients. |
| Failed scans | The photo is kept, nothing is logged, and retry waits one minute. An unreadable result has its own message. |
| Home page | One greeting, calories remaining, matching shortcut cards, clearer meal rows and larger water buttons, in light, dark and right-to-left layouts. |

### How a real scan works

Photo and optional side photo, size reduction, sign-in, Premium, consent and limit checks on the server, Gemini, validation, nutrition calculated from the catalog (never by Gemini), review by the user, confirmation, then a save that rechecks the totals and ignores duplicates. Estimates show a range.

## Results by food

All results below use **scripted answers**. They test matching, totals, editing and saving, not whether Gemini recognises a photo. The native runs used one licensed dolma photo for every food, so the photo and food do not match there. A set of ten photos with known identities was not used.

| Food | Automated tests | iPhone simulator and Android emulator | Live Gemini in this work |
|---|---|---|---|
| Cheeseburger | Pass | Pass, two photos | Not tested |
| Plain burger | Pass: correct name, no calories | Not run | Not tested |
| Burger, fries and cola | Pass | Pass | Not tested |
| Rice with chicken (mixed plate) | Pass | Pass | Not tested |
| Kurdish biryani | Pass | Pass | Not tested |
| Dolma | Pass | Pass, two photos | Not tested |
| Shawarma | Pass | Pass, two photos | Not tested |
| Pizza | Pass | Pass | Not tested |
| Chicken fingers | Pass | Pass, two photos | Not tested |
| Fried chicken | Pass | Pass | Not tested |

## Checks

| Check | Result |
|---|---|
| Flutter analysis | No issues |
| Flutter tests | 558 passed |
| Backend type check | Clean |
| Backend tests | 269 passed |
| Local PostgreSQL integration, mock AI only | Passed, including burger with sides and overlap refusal |
| iPhone 17 simulator, iOS 27.0 | Walkthrough, scanner and camera suites passed |
| Android Pixel 8 emulator, API 36 | Walkthrough and scanner passed. Camera suite: scan, editing and photo review passed; camera and keyboard passed on a separate rerun after camera permission was granted |
| Physical iPhone and Samsung | Not tested |

The first Android camera and keyboard runs failed because the system permission dialog covered the app on a fresh install. That was a test setup issue; the app code was not changed for it.

## Screenshots

All show fictional accounts and scripted results.

![iPhone home](docs/scanner-recognition-fix/ios-home.png)
![iPhone scanner](docs/scanner-recognition-fix/ios-scan.png)
![Android home](docs/scanner-recognition-fix/android-home.png)
![Android scanner](docs/scanner-recognition-fix/android-scan.png)

## Limitations

- A plain burger without cheese gets its correct name but no automatic calories, because the catalog has no verified generic entry. The user can choose a food. No values were invented.
- Users with halal, allergy, dislike, pregnancy or non-omnivore settings do not receive automatic whole-dish estimates. This is an existing safety rule and was not changed.
- The live catalog has 942 foods and the repository has 960. The missing 18 were not imported.
- Portion weights from photos remain estimates.

## Release readiness

**Not ready for the stores yet.** In order:

1. Approve a small live Gemini test with known food photos, burger first.
2. Approve the backend deployment. It must go before the app: the current server would refuse to save a dish with sides.
3. Test a real scan on the iPhone and the Samsung.
4. Approve the store release with a new build number.

## Commits

- Backend: `04b0152bc0813bef513ed2344609ea50a141106f`
- Mobile: `e158bff56e0ebb5d4ee54373d992d489386c54bc` (this report is in the commit after it)

## Source files changed

Backend (`vercel-api`):
- `app/api/ai/generate/route.ts`
- `lib/ai/contract.ts`
- `lib/ai/portion-preview.ts`
- `lib/ai/visual-food.ts`
- `lib/scan-review.ts`
- `scripts/local-scan-review-integration.ts`
- `tests/scan-foods.test.ts`

Mobile:
- `integration_test/app_walkthrough_test.dart`
- `integration_test/scanner_result_native_test.dart`
- `integration_test/visual_review_native_test.dart`
- `lib/l10n/scan_result_strings.dart`
- `lib/main_demo.dart`
- `lib/main_iphone_preview.dart`
- `lib/main_local_backend.dart`
- `lib/models/scan_meal_draft.dart`
- `lib/screens/dashboard_screen.dart`
- `lib/screens/scan_result_editor.dart`
- `lib/screens/scanner_screen.dart`
- `lib/services/ai_service.dart`
- `lib/services/api_service.dart`
- `lib/utils/ai_strings.dart`
- `test/ai_integration_test.dart`
- `test/demo_mode_test.dart`
- `test/native_iphone_preview_test.dart`
- `test/scan_foods_test.dart`
- `test/scanner_retry_test.dart`
