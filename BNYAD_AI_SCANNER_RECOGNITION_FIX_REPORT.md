# BNYAD AI scanner recognition fix report

25 December 2026. Branch `codex/bnyad-food-system-phase-2` in both repositories.

**Status: code complete. All thirteen approved real Gemini scans are used: twelve gave an answer and one got a Google error.** Eleven named the main food correctly. Shawarma was named only "Meat Wrap". The backend was deployed on 25 December 2026 with the owner's approval and rolled back five minutes later, after a scan failed in the published app. The previous version failed too: the AI provider refused the request with a billing error, so the outage does not depend on the update. The update has been live again since 31 December 2026, with the owner's approval. No app was submitted to a store.

## Tester feedback update, 31 December 2026 (evening)

Testers reported wrong Kurdish foods, skipped foods, high calories and a crowded result screen.

- **Server:** Kurdish dishes and rice colours are recognized more specifically, forgotten foods are added, correctly named foods get calories, and a family tray starts from one serving. Live since 31 December 2026, 21:06 UTC, with the owner's approval.
- **App, version 1.0.12 (28), submission status in `release-notes/1.0.12.md`:** the result screen now shows the name, one calorie number, the amount with plus and minus, "How much did you eat?" (½, ¾, 1×, 2×), a short food list and one save button. Explanations moved under "Details". The separate checkbox is gone: pressing "Confirm and Log" is the confirmation. Rice, stew and meat on one table can be counted together. It needs the server update above, which accepts those combinations.
- **Real Gemini results, 24 photos with a free test key:** red rice went from "Kurdish Biryani", 630 kcal, to Red Rice, 315 kcal. A cookie went from no calories to 148 kcal. Ten weighed plates went from 57% to 79% of their true calories on average in the new app, and 66% in the published app. Kurdish photos have no known true weight, so their calories cannot be scored.
- **Model:** two larger Gemini models were tried on nine photos. One answered none within 60 seconds, the other took about 33 seconds per answer. The current model takes about 4 seconds and stays.
- **Tests:** scripted answers only, separate from the results above: 305 server tests and 576 app tests passed.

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

## Live Gemini results, stage 1

These are real `gemini-3.5-flash-lite` answers from the new backend code on a local test server, using a fictional account. Each photo was scanned once, with no retries.

| Photo | Real answer | Estimate | Verdict |
|---|---|---|---|
| Cheeseburger | Cheeseburger, with bun, cheese, onion and lettuce | 220 g (180 to 260), 667 kcal | Correct. Missed the cucumber; called the cheese cheddar without proof |
| Plain burger | Burger, with bun and lettuce | None | Correct. No guessed meat or calories; cheeseburger offered only as uncertain |
| Burger, fries and cola can | Cheeseburger 260 g and fries 150 g | 1,256 kcal | Food correct. **Missed the cola can** |
| Rice, chicken and peas | Chicken thigh 120 g, rice 150 g, peas 120 g | 472 kcal, **wrong** | Names correct, but the peas used the **green beans** entry (31 instead of 81 kcal per 100 g), so the total was about 60 kcal too low. "Grilled" was assumed |

- None of the burgers was read as rice and chicken.
- Portion accuracy is unknown because the food was not weighed.
- Some Sorani wording was wrong: the peas title used the word for chickpeas, and fries were called roasted.
- Cost was $0.019 for 8 requests.
- An earlier version of this report marked the peas as correct. That was a mistake.
- The local test catalog has all 960 foods; production has 942.
- Four clear photos do not establish general accuracy.

Photos from Wikimedia Commons: ['Gourmet cheeseburger', Bradleys Original Tea Hut 2](https://commons.wikimedia.org/wiki/File:%27Gourmet_cheeseburger%27_-_Bradleys_Original_Tea_Hut_at_High_Beach,_Essex,_England_2.jpg) (CC BY-SA 4.0), [Grilld hamburger gn](https://commons.wikimedia.org/wiki/File:Grilld_hamburger_gn.jpg) (CC BY-SA 4.0), [Burger Chips and a Coke](https://commons.wikimedia.org/wiki/File:Burger_Chips_and_a_Coke.jpg) (CC0), [Israeli Home Cooking Plate with Chicken Rice and Peas, Liat Portal](https://commons.wikimedia.org/wiki/File:Liat_Portal_for_Foodie_Disorder_-_Israeli_Home_Cooking_Plate_with_Chicken_Rice_and_Peas.jpg) (CC BY-SA 4.0). They were resized and are not stored in either repository.

## Fixes made after stage 1

- The food name Gemini gives must now describe the catalog entry it picks. Otherwise the entry with exactly that name is used, or no nutrition is shown.
- Gemini is told to look for drinks around the plate and to name a cooking method or cheese type only when it is visible.
- Matching foods use the catalog's own Arabic and Sorani names, and common Sorani food words are fixed.

## Live Gemini results, stage 2

These five scans ran on backend commit `46d1478`, once each.

| Photo | Real answer | Estimate | Verdict |
|---|---|---|---|
| Same cheeseburger with a side photo | Cheeseburger | 260 g (200 to 320), 788 kcal | Correct. The first scan, with one photo and the earlier instructions, gave 220 g |
| Chicken biryani | Kurdish Biryani with Chicken | 450 g, 891 kcal | Correct dish. The photo is an Indian biryani; "Kurdish" is the catalog name |
| Iraqi dolma | Dolma with vine leaves, stuffed onions and peppers | 550 g, 825 kcal | Correct. Wrongly marked as a partial estimate |
| Shawarma wrap | "Meat Wrap", priced as lamb wrap | 280 g, 843 kcal | **Partly wrong.** Not called shawarma, and lamb was a guess |
| Pepperoni pizza slice | Pepperoni pizza, one slice | 113 g, 298 kcal | Correct |

**No answer:** chicken fingers. The app's own limit of 9 AI scans per user per day first refused this scan before anything reached Google. The owner approved a restart, that window closed unused at 04:03 UTC on 25 December 2026, and the owner then approved a new four-hour window. At 06:43 UTC the scan was sent once: Google accepted the token count but the image analysis request failed. The app returned a clear "temporarily unavailable" error (503) and no food, which is the intended behaviour. The exact Google status code was not kept, so the cause is not confirmed. There was no retry.

The owner then approved the last two foods only. These ran once each on backend commit `178ce69`, which includes all the fixes in this report and now records Google's status code.

| Photo | Real answer | Estimate | Verdict |
|---|---|---|---|
| Plate of fried chicken drumsticks | Fried Chicken | 550 g (400 to 700), 1,430 kcal | Correct. The two dips were not listed |
| Doner with chicken, rice, fries, salad, a glass of cola and a cola can | Doner Kebab Plate with Cola | Doner 550 g, 1,265 kcal; cola 500 ml, 218 kcal | **Partly wrong.** Dish and drink named correctly, amounts doubtful |

The missed-drink fix worked on this photo: the cola was listed on its own and the can was read. Four problems were found:

- The can and the glass were added together as 500 ml. They are probably the same 330 ml can, so the drink is about 75 kcal too high.
- The whole platter was priced with the catalog's doner kebab values. Rice, fries and salad were mentioned but not measured separately, so the 1,265 kcal is a rough guess, and it was not marked partial.
- The piece of chicken was not mentioned.
- The short Arabic portion note contained a Kurdish word.

All four were then fixed in backend commit `40b6535`, with a matching rule in the app:

- Gemini is told to list each meat, the rice, the fries, the salad and each drink on its own, and to measure the meat alone.
- If an answer still puts the whole platter in one row, that amount is dropped. The missing sides are listed without calories and the estimate is marked partial, so the user adds the amounts.
- One can and one glass of the same drink count as one 330 ml can. Two cans, bottles and named sizes keep their own amount.
- Doner can now be saved beside rice, as kebab already could.
- Arabic text that contains Sorani letters is replaced with correct Arabic.

The owner then approved one more real scan of the same photo. It ran once, on backend commit `c793ab2`:

| Food | Before | After |
|---|---|---|
| Doner | 550 g, 1,265 kcal, whole platter | 280 g, 644 kcal, meat only |
| Rice | Not measured | 130 g, 169 kcal |
| Fries | Not measured | 90 g, 281 kcal |
| Tomato, cucumber, lettuce | Not measured | 160 g, 26 kcal |
| Cola | 500 ml, 218 kcal | 330 ml, 144 kcal |
| Total | 1,483 kcal | 1,264 kcal |

**Confirmed on this photo:** foods are measured separately, the can is counted once, and the Arabic text has no Sorani words. **Still wrong:** the piece of chicken was not named, the sauces and onion were not counted, and the result was not marked partial. The platter was not weighed, so the amounts are estimates that could not be checked. The fallback for a lumped platter was not needed, so it is only tested offline.

After the first five stage 2 scans, a dish is no longer priced as a specific meat unless the title or description names that meat, and yaprax on a dolma plate no longer marks it partial. **These two fixes have only been tested offline.** The drink fix was confirmed on one real photo, above.

The twelve answered scans cost $0.057 for 24 requests. The failed scan used 2 more; its $0.014 is a worst-case reservation, not a known charge. The cumulative count is 51, the approved ceiling, and live access is closed.

Stage 2 photos from Wikimedia Commons, resized and not stored in either repository: [Dum Biryani Plate](https://commons.wikimedia.org/wiki/File:Dum_Biryani_Plate.jpg) (CC BY-SA 3.0), [Iraqi Dolma-Mosul 04](https://commons.wikimedia.org/wiki/File:Iraqi_Dolma-Mosul_04.jpg) (CC BY-SA 4.0), [Shawarma at Restaurante Síria, São Paulo, Brazil](https://commons.wikimedia.org/wiki/File:Shawarma_at_Restaurante_S%C3%ADria,_S%C3%A3o_Paulo,_Brazil.jpg) (CC0), [Pepperoni pizza slice on a red plate](https://commons.wikimedia.org/wiki/File:Pepperoni_pizza_slice_on_a_red_plate.jpg) (CC BY 3.0). The sources also include Korean fried chicken 7 dari (CC BY 2.0 kr) and Eerikin Special at Myyrmanni in December 2025 (CC BY-SA 4.0).

## Offline results by food

All results in this section use **scripted answers**. They test matching, totals, editing and saving, not whether Gemini recognises a photo. The native runs used one licensed dolma photo for every food, so the photo and food do not match there. A set of ten photos with known identities was not used.

| Food | Automated tests | iPhone simulator and Android emulator | Live Gemini |
|---|---|---|---|
| Cheeseburger | Pass | Pass, two photos | See stage 1 |
| Plain burger | Pass: correct name, no calories | Not run | See stage 1 |
| Burger, fries and cola | Pass | Pass | See stage 1 |
| Rice with chicken (mixed plate) | Pass | Pass | See stage 1 |
| Kurdish biryani | Pass | Pass | See stage 2 |
| Dolma | Pass | Pass, two photos | See stage 2 |
| Shawarma | Pass | Pass, two photos | See stage 2 |
| Pizza | Pass | Pass | See stage 2 |
| Chicken fingers | Pass | Pass, two photos | Google error, no answer |
| Fried chicken | Pass | Pass | See stage 2 |

## Checks

| Check | Result |
|---|---|
| Flutter analysis | No issues |
| Flutter tests | 558 passed |
| Backend type check | Clean |
| Backend tests | 294 passed, also on a clean copy of the release |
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

1. Done: the provider credit is restored and the backend update is live again. A signed-in scan has not been confirmed yet.
2. Test a real scan on the iPhone and the Samsung.
3. Approve the store release with a new build number.

## Commits

- Backend: `04b0152bc0813bef513ed2344609ea50a141106f`, then `46d1478` and `4dae44d` for the fixes above, and `d685aba`, `c5ad4f1` and `178ce69` for the one-time test restarts and status recording, then `40b6535` for the mixed-plate fixes and `c793ab2` for the last approved scan
- Mobile: `e158bff56e0ebb5d4ee54373d992d489386c54bc` (this report is in the commit after it)

## Source files changed

Backend (`vercel-api`):
- `app/api/ai/generate/route.ts`
- `lib/ai/contract.ts`
- `lib/ai/food-match.ts`
- `lib/ai/portion-preview.ts`
- `lib/ai/visual-food.ts`
- `lib/scan-review.ts`
- `scripts/local-scan-review-integration.ts`
- `tests/food-match.test.ts`
- `tests/portion-preview.test.ts`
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
