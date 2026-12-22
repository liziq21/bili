## #1196 done (2026-12-20, PR #1210, merge `0aca932`) — routing deep-link fault tolerance

- `onException` replaced by `errorBuilder` (go_router asserts only one of onException/errorBuilder/errorPageBuilder): renders the project 404 in place (no second navigation → no redirect loop) and hides the default `SelectableText(error.toString())` screen that printed whole locations including query values. Logs once from `RouteErrorScreen.initState` via `sanitizedRoutingPath`.
- Top-level `redirect` (`deepLinkFallbackLocation`, pure) runs before matching/`fromState`, the only place that can intercept a missing required param before the generated `queryParameters['x']!`: feed entry → `/feed`, search without keyword → `/search_entry`, blank/whitespace `source` dropped (falls back to persisted source). Fallback targets must pass through unchanged — that invariant is a test.
- `normalizeUri` strips trailing slashes before matching, so redirect targets keep working; `Uri.queryParameters` is last-wins for repeated keys.
- `NotFoundScreen.sanitizeUriString` now also drops user-info + fragment (OAuth `#access_token`); pass `null` (not `''`) for empty scheme/host or a bare location renders as `///path`.
- Search results at stack bottom: `canPop() ? pop() : go(Routes.searchEntry)`. Same defect remains in video/live/space/playlist/settings → follow-up #1211 (fallback target is a product call).
- Env: app suite 2053 tests, tool 366, analyze/format clean, goldens unchanged.

# bili project memory

## Testing

- `app/test/golden/hardcoded_copy_test.dart` rejects non-ASCII string literals in `app/lib` (comments are fine).
- `app/test/golden/golden_font_contract_test.dart` scans string literals in `app/test` too and requires every non-ASCII char to have a glyph in `app/test/fonts/NotoSansSC-golden-subset.otf`. New tests with Chinese text can fail the font contract; use ASCII strings or build non-ASCII via `String.fromCharCode`.
- Run `flutter test` from `app/`, not the workspace root: from the root it fails with `Unable to load asset: "packages/material_ui/shaders/ink_sparkle.frag"`.
- Local Drift/DB tests need `LD_LIBRARY_PATH` pointing at a directory containing `libsqlite3.so`; create it with `ln -s /usr/lib/x86_64-linux-gnu/libsqlite3.so.0 /tmp/sqlite-lib/libsqlite3.so`. Without it, `sqlite3_temp_directory` resolution fails and unrelated DB tests look broken.
- Adding or moving a test file requires adding it to the `TEST_MATRIX` dict in `tool/test_matrix.py`, then running `python3 tool/test_matrix.py --report` and committing `app/test/TEST_MATRIX.md`; `--check` alone does not satisfy CI's `git diff --exit-code` step.
- `python3 tool/generate_subset_characters.py --check` scans only `app/lib` and `app/test`, not `packages/`. New CJK in packages does not need a font re-subset; new CJK in app tests does. If the missing chars are only from a test finder, avoid adding them by finding a widget type (e.g. `DropdownButton<SortOption>`) instead of a Chinese label.
- `Page` collides between `package:data/data.dart` and `material_ui`; widget tests that need data's `Page` import `package:material_ui/material_ui.dart' hide Page;`.
- `PagedSliverGrid` auto-fetches the next page when the last item is visible, so tests should assert requested page numbers rather than "next page not loaded" before a manual fetch.
- `.fvmrc` pins Flutter 3.50.2 (Dart 3.14.2) as of 2026-12-07; the pubspec lower bound is `>=3.50.2`, so the CI matrix is a single version. The golden baseline (recorded under 3.50.0) still passes under 3.50.2.
- `navigateToVideo` / `navigateToSpace` read `MediaSourceCatalog` from provider. Widget tests that exercise link navigation must provide both `MediaSource` and `MediaSourceCatalog`.
- The Bilibili source id is not exported as a shared constant; app-layer link handling compares `MediaSource.id == 'bilibili'`.
- `check_symbol_map.py` hardcodes `/workspace/bili` as the repo path, but this container checks the repo out at `/workspace/project/bili`. It therefore prints `Error getting changed files` and exits 0, so a stale `symbol_index.json` (some files such as `app/lib/feature/live/live_danmaku_overlay.dart` are absent) will not be caught locally. Do not regenerate the whole index just to satisfy it unless CI actually maps that path.
- The Android CI build can fail with `JetifyTransform ... Java heap space` on a cold runner, or with `Could not GET ... Received status code 403` from Maven Central while resolving the Kotlin Gradle plugin. Both are environmental; rerun the failed jobs and they pass. Without authenticated `gh`, use the API with `GITHUB_PERSONAL_ACCESS_TOKEN`: `POST /repos/{owner}/{repo}/actions/runs/{id}/rerun-failed-jobs` (also reruns cancelled matrix siblings).
- Plain `git push -u origin HEAD` works (credential helper); do not hand-build `https://x-access-token:${GITHUB_PERSONAL_ACCESS_TOKEN}@...` URLs — that now fails with "Invalid username or token". `GITHUB_TOKEN` is rejected by `git push`. The repo auto-deletes head branches on merge, so a manual ref delete returns 404/422 afterward.
- cubic auto-approval stays blocked while any review thread is unresolved; replying is not enough. Fix, reply, then resolve via GraphQL `resolveReviewThread` (or the review tool's `resolve_thread`). The `dart analyze` check is a Code Scanning SARIF upload and reports `neutral`, not a failure.
- Channel playlists tab (as of #589, merge `0fda269`, closes #435 / LIZ-104): `NetworkUserPlaylistDataSource.getUserPlaylists` is a separate optional interface (not added to `NetworkUserDataSource`); the list endpoint returns `NetworkBiliPlaylistListData` (`items_lists.seasons_list`/`series_list`). The app lists only seasons (series detail uses another endpoint), and `ChannelPlaylistsCubit` skips series-only pages while keeping `_nextPage`. Channel tab `BlocProvider`s are keyed by `mid`. `ChannelSettingsScreen` rolls back the switch and shows `settingsSaveFailed` on save error. Tests: app 800, bpi 170, bilibili 125, tool 97.
- Testing a preferences save failure: subclass `PreferencesDataSource` with `({super.sharedPreferences})` and override `set` to return `Result.error(...)`; the widget test taps the switch, pumps 300ms, and asserts rollback + SnackBar.

## Workflow

- AI work items: post `[AI CLAIM]`, open a Draft PR titled `type(area): summary (Issue #n)`, mark Ready + `[AI READY]` after CI, then `[AI HANDOFF]` and close the mirror issue.
- `CHANGELOG.md` is generated; do not hand-edit.
- Golden baselines are only recorded by `rerecord-goldens.yml`; never hand-edit or commit local PNGs.
- Required PR checks are `format / Check Formatting`, `test / Run Flutter Test (3.50.2, 3.14.2)`, and `build / Build Flutter App (android) (3.50.2, 3.14.2)` (single-entry matrix since the lower bound is 3.50.2); `sinatra / review` is not required and commonly fails with an external "insufficient credit" message (`mergeStateStatus: UNSTABLE`) without blocking merge. Agent PRs squash-merge as `PR title (#N)`.
- YouTube source capabilities as of 2026-11-21: detail, top-level comments, adaptive DASH/HLS playback, channel videos, remote playlists, search. Still null: comment replies, live rooms, danmaku, aggregate search, anonymous-gated home feed.
- Search result screen (as of #574): tabs are built from whichever `SearchResultBloc<T>` providers exist (`VideoModel`, `CreatorProfile`, `LiveRoomModel`). There is no playlist or cross-type aggregate search endpoint/model, so `SearchResultType.playlist` and `.all` are enum/l10n only. Filter memory lives in `app/lib/feature/search/search_filter_preferences.dart`, keyed by `MediaSource.id` under `PreferencesKey.searchFilters`.
- Live danmaku (as of #575): `LiveDanmakuOverlay` subscribes in `initState` and resubscribes in `didUpdateWidget` when `roomId` changes, clearing the old room's comments and ticker. Tests: `app/test/feature/live/live_danmaku_overlay_test.dart` (fakes `DanmakuRepository`, uses `InMemorySharedPreferencesAsync`).
- Sleep timer defaults (as of #576): `PreferencesKey.sleepTimerDefaultMinutes` (0 = off) and `PreferencesKey.sleepTimerDefaultAfterCurrent` (false = pause now). `PlayerSettings` persists both; `SleepTimerChip._restoreDefaultTimer` reads both on player entry and starts the countdown with `SleepTimerAction.afterCurrent` when set. Runtime picker choices do not overwrite the default.
- Font subset gotcha: `tool/generate_subset_characters.py --check` only validates `app/test/fonts/subset-characters.txt` against source; it does not prove the committed OTF has those glyphs. `golden_font_contract_test.dart` is the real gate. When a new Chinese string adds a glyph the OTF lacks (e.g. `零`), prefer rewording to characters already in the subset over re-subsetting; `bin/bili-fonts` referenced by AGENTS.md does not exist in this checkout, and re-subsetting needs `fonttools` plus a Noto CJK source file.
- Bookmarks (as of #579, merge `bffd222`, closes #428 / LIZ-98): the bookmarks tab in `app/lib/feature/media_library/local_library_screen.dart` now has title/creator search, an edit mode with select-all and batch delete, and clipboard export. Batch delete goes through `LocalLibraryDao.deleteBookmarks(internalIds:)` (one Drift batch) and `LocalLibraryRepository.deleteBookmarks`. Tests: `local_library_dao_test.dart` (batch delete) and `local_library_screen_test.dart` (search, select-all delete, clipboard export with a mocked `SystemChannels.platform`).
- Issue #428's description was stale: the `local_bookmark` table, DAO/repository, bookmarks tab, and video-detail local favorite toggle had already landed before #579. Check the actual source before treating an issue's "范围" as missing work.
- `rerecord-goldens.yml` re-records **all** goldens. Unrelated PNGs can drift by <0.15% (runner antialiasing noise) even when untouched. Keep the feature PR scoped: take only the golden the change actually affects from the generated PR, close that PR with a rationale, and leave the rest (they still pass within `diffThreshold 0.01`). Verify with `git checkout <golden-pr> -- <png>` then run the golden locally.
- CodeRabbit: `.coderabbit.yaml` has `auto_review.drafts: false`, so it reviews only after `gh pr ready`; its commit status is not required. Ruleset `test` has `required_approving_review_count: 0`.
- `gh pr merge --squash --delete-branch` may print nothing even on success; confirm with `gh pr view <n> --json state,mergedAt,mergeCommit`. `mergeStateStatus` may read `UNSTABLE` because `sinatra / review` / CodeRabbit are pending; that does not block merge.
- Issue #442 / LIZ-111 history: chapters (`_ChaptersSection`, `_ChapterItem`, `video_info_view_chapters_test.dart`) landed in PR #316. The 2026-11-11 triage left only: duplicate `_UpInfoSection` below chapters, `_CreatorProfileSection` navigation, and a missing UP-block navigation test. PR #577 (merge `f0efe84`) removed the duplicate and added the test. `l10n.followersCount` is now unused in source (only ARB + generated files).
- Settings tiles (as of #603, merge `3eafacc`): `app/lib/feature/setting/common_widgets/setting_tiles.dart` owns `SettingSectionHeader`, `SettingSwitchTile` (optional subtitle/tooltip and the selection haptic), `SettingValueTile`, `SettingPickerTitle`, `SettingPickerOption`, `SettingActionTile`; all seven setting subpages use them. `SettingSwitchTile`'s haptic preserves what the page handlers already fired.
- Settings skeleton complete (#604, merge `cab8c567`, closes #434 / LIZ-103, 2026-11-24): `setting_screen.dart` now renders 4 collapsible `ExpansionTile` groups (Playback & appearance / Library & notifications / Discovery & channel / More). Each group needs a stable `PageStorageKey<SettingsSection>(entries.first.$1)` — without it the lazy `ListView` disposes off-screen groups and they reopen with `initiallyExpanded: true` after scroll (regression test in `setting_screen_test.dart` uses a short 400×200 viewport + drag). Added `SettingTextTile` (dialog owns its controller; keyboard Done via `onSubmitted`; trims) and `SettingMultiSelectTile<T>`/`SettingMultiSelectOption<T>` (checkbox bottom sheet seeded from `selected ∩ optionValues`, so values absent from options are dropped). Tests: `setting_tiles_test.dart`.
- Font-subset gate: adding a Chinese ARB value whose chars are missing from the OTF fails `golden_font_contract_test.dart`. `他` (in "其他") is NOT in the subset; use "更多"/"More" for an "Other" group. Re-cutting the OTF is heavy (no `bin/bili-fonts`, needs Noto CJK source), so prefer wording with existing glyphs.
- CI facts: ruleset `test` required checks are only `format / Check Formatting`, `test / Run Flutter Test (3.50.4, 3.14.4)`, `build / Build Flutter App (android) (3.50.4, 3.14.4)` (as of 2026-12-22, still naming 3.50.2 until the ruleset is updated — see below); `required_approving_review_count` is 0. `sinatra / review` is not required and can fail with an AI-review billing/credential limit ("model credential has insufficient credit or has reached its usage limit") — that is infra, not code, and does not block merge. `mergeStateStatus` then reads `UNSTABLE` while `mergeable` is `MERGEABLE`. Full app suite (2026-12-20) = 2053 tests, ~4m20s.
- LIZ-34 / #187 (L1 search completion) was already done by PR #574 (result-type tabs, filters/sort, per-source memory) and PR #538 / LIZ-107 (history); verified and closed 2026-11-24.

## Palette read-only sweeps (2026-11-26)

- Files may hold `excludeSemantics: true` **in comments** (documenting the fix) — a naive grep/scan counts them. `video_card.dart:140`, `video_info_view.dart:985` are comments, not code.
- Bug shape: `Semantics(button: true, excludeSemantics: true)` with no `onTap` of its own while the child (`InkWell`/`ListTile`) owns the handler → node announces "button" but `hasAction(SemanticsAction.tap)` is false. Must check the Semantics' **own named args before its top-level `child:`**; scanning to the matching `)` picks up the child's `onTap` and produces false "fixed" verdicts.
- 2026-11-26 state: 11 residual sites → LIZ-190 (search creator/live cards, media-library item, playlist picker, live/quality/speed/sleep chips, comment like, chapter item, detail action bar). Already correct: creator_subscribe_button, video_info_view follow button (537) + playlist section (1005), home_config_editor `_semanticIconButton`, video_card.
- `.jules/palette.md` 2026-10-18 advice (`Semantics(button: true, label: ..., excludeSemantics: true)` on chips) was superseded by the 2026-11-21 entry; the three player chips were written to that now-wrong pattern.
- `tool/check_unused_arb_keys.py` exists with `--check` but no workflow calls it and `tool/unused_arb_keys_allowlist.txt` does not exist → LIZ-191. Current dead keys: `loadFailedRetry`, `localLibrary` (376 keys; ARB parity and `@meta` coverage are otherwise clean).
- This container has no Flutter SDK (`flutter --version` fails), so sweep evidence is static + in-repo tests only; no golden/test runs.

## Palette read-only sweep (2026-11-27, `origin/main` = `e707027`)

- Everything from the 11-26 sweep is fixed: LIZ-190 (semantics onTap), LIZ-191 (unused-ARB checker is now in `ci-tools.yml`), LIZ-139/159/156/158 (ARB cleanup). Current ARB state: 375 keys, en/zh key sets identical, 0 unused, 0 duplicate, every key has `@meta` with a real `description`, every placeholder has `example` + `description`.
- Re-verified and clean this run: 18 `Semantics(excludeSemantics: true)` sites (only 2 lack their own `onTap` — both are label-only wrappers over static text: `search_result.dart:171`, `space_screen.dart:727`); 33 `IconButton`s all carry `tooltip`/`semanticLabel`; all 3 `Slider`s set `semanticFormatterCallback`; 2 `GestureDetector`s are player-surface toggles; reduced motion flows through `MediaQuery.disableAnimationsOf` → `$styles.times`; text scaling is handled via `MediaQuery.textScalerOf` in the sizing paths; 0 non-ASCII string literals in `app/lib`.
- Scanner gotchas that produce false positives: (a) an ARB value check for CJK must exclude `@meta`; (b) an `IconButton` arg list whose first argument is a `//` comment makes `re.match(r'tooltip:')` on the arg fail; (c) `excludeSemantics` greps hit comments — parse the call and its **top-level** args instead.
- Filed LIZ-200 (P3, Bug): English locale renders Chinese magnitude units because `countCompactWan`/`countCompactYi` are `{p1}万`/`{p1}亿` in `app_.arb` and the divisor is chosen in Dart (`video_card.dart:44-53`), so `15.5万 views` / `2097.2万 followers`. The `@meta` already says "tracked separately" but no ticket existed. Fixing it must also touch `app/test/l10n/localization_contract_test.dart` `localeNeutralKeys` (its "no stale entries" test fails once en≠zh) and the direct `countCompactWan` assertions in `video_card_test.dart:578/634`, `space_screen_test.dart:181/190`.

## Research & exploratory branches

- `docs/research/` is the research record home (created 2026-11-23): every project research must be filed as `YYYY-MM-DD-slug.md` with the research date and references; root `AGENTS.md` and `CONTRIBUTING.md` link to it.
- Source-extensibility research + declarative feed PoC live on the long-lived branch `explore/source-extensibility` (2026-11-23). Final head `e4c192b`; earlier commits: `f301db9` (research + engine + popular/ranking), `36cb239` (fixture→golden conformance CLI), `a42928b` (`schemaVersion`), `07b5e13` (user-uploads descriptor + total-count pagination), `0bdcdbb` (descriptor validator + build-time LLM prompt), `e4c192b` (2026-11 latest-evidence review). `packages/data/lib/src/mapping/` has a minimal JSON path/descriptor/transform engine; `packages/bilibili/lib/src/data/source/declarative/` maps popular/ranking/user-uploads fixtures to `VideoModel` and matches the legacy adapters. It is not wired into `Bili.videoFeedDataSources`. `packages/bilibili/tool/mapping_conformance.dart --feed <popular|ranking>` checks committed goldens; `--update` regenerates them from the legacy adapter. `tool/mapping_scaffold_prompt.md` is the build-time LLM prompt; runtime makes zero model calls. Tests: data 23, bilibili 136, app 800, tool 109, matrix 178/178.
- Follow-up review `docs/research/2026-11-23-llm-mapping-latest-evidence.md` strengthens the conclusion: runtime generative AI for arbitrary feed mapping is still not recommended; build-time AI + deterministic descriptors/programs is the convergent pattern. Key evidence: Constraint Tax (schema validity up, semantic accuracy down), Schema-Validated LLM Workflows (validity ≠ quality), LLMStructBench (prompting > model size), When Do LLMs Actually Help (rules ≈ LLM on Abt-Buy), Agentic Data Cleaning (profiling baseline beats best LLM), Decision Models (cheap calibrated matching/cascades), DADL/TabClean/SCRIBES/DataFlow (declarative/compile-to-program). Next steps: provenance, task-level correctness, fixture/schema drift, `SourceDescriptor` boundary, credential isolation, quarterly model eval.

## Flutter SDK in this container (2026-11-30)

- This Linux container ships **no** Flutter/Dart. Install Flutter 3.50.0 (matches `.fvmrc`; archive `flutter_linux_3.50.0-stable.tar.xz` from `storage.googleapis.com/flutter_infra_release/releases/releases_linux.json`). `/opt` is **not** writable — extract to `$HOME` (e.g. `/home/openhands/sdk/flutter`). Then `export PATH="/home/openhands/sdk/flutter/bin:$PATH" PUB_CACHE="/home/openhands/.pub-cache"`, `flutter pub get` at repo root, `flutter analyze --fatal-infos --fatal-warnings`, and `(cd app && flutter test <path>)` all work (flutter_tester runs, no swiftshader fix needed here).
- `flutter gen-l10n` is run from `app/` (uses `app/l10n.yaml`); the generated `app/lib/l10n/localization_file/*` are committed — regenerate, don't hand-edit.
- `dart format --output=none --set-exit-if-changed` does NOT write (reports only); use `dart format <file>` to actually format. The 3.14 formatter collapses short primary-constructor param lists onto one line.
- `tool/generate_subset_characters.py --check` is **pre-existing STALE on main** (14 extra chars) and is NOT a CI gate; the real gate is `app/test/golden/golden_font_contract_test.dart`. Don't "fix" the subset drift in unrelated PRs.

## 2026-12-02 fixes (see `2026-12-02.md`)

- Merged #863 (PR #871, `de96e30`): related-card subtitle `maxLines:1`/ellipsis. Merged #865 (PR #872, `0518a4b`): comment time uses `VideoCard.formatRelativeDate`.
- **Golden font contract gotcha**: `app/test/golden/golden_font_contract_test.dart` scans non-ASCII string literals in `app/lib` **and `app/test`**; any uncovered code point fails CI (`Expected: empty / Actual: Set:[<cp>]`). Build new Chinese test fixtures from characters already in the tree (e.g. `关联测试`), never regenerate the font for a test. Doc comments are ignored.
- `gh` needs `GH_TOKEN="$GITHUB_TOKEN"`; push needs remote `https://x-access-token:${GITHUB_TOKEN}@github.com/liziq21/bili.git`. Merge: `gh pr ready` then `gh pr merge --squash --delete-branch`.

## LIZ-286 done (2026-12-03, PR #885, merge `a8c67ce`)

- Live room detail polling now follows page visibility: `SetLiveVisibility(bool)` event; `LiveBloc` keeps `_visible` + last loaded `_roomId`, cancels `_roomDetailRefreshTimer` when hidden and restarts at the same interval when visible; a load that finishes while hidden does not start a timer. `LiveScreen` wraps its body in `_LiveVisibilityReporter` (StatefulWidget + `WidgetsBindingObserver`) that ANDs `TickerMode.valuesOf(context).enabled` with app lifecycle (`resumed`/`inactive` = foreground).
- Widget test must push an **opaque route** over the live route (Overlay sets `tickerEnabled:false` for covered entries) and assert `getLiveRoomDetail` call count stops growing. Wrapping the app in an outer `TickerMode` does **not** work: the Overlay re-enables tickers for the current route.
- `git push --force-with-lease` fails with `stale info` in this shallow clone because `remote.origin.fetch` only maps `refs/heads/main`; use `git push --force-with-lease=<branch>:<old_sha>`.
- Closing the mirror issue via `Closes #884` auto-moved Linear LIZ-286 to **Done** (the sync handles status).

## Sentinel read-only sweep (2026-12-02, base `de96e30`) → LIZ-285

- Check-only run (no code changes). Everything already hardened is still intact: release gate in `main.dart`, URL normalization in both API packages, control-char stripping in all remote data sources, search-history clamp, fixture `_sensitiveKeys` guard, playback URL redaction, generic error copy in player/detail/comment views, no URL launcher/WebView/raw SQL/filesystem writes in `app/lib`.
- Only remaining raw-exception-in-UI site: `app/lib/feature/media_library/playlist_picker.dart:189,223` (`error.toString()` → `l10n.addFailed`/`createOrAddFailed`, rendered at :92). Filed LIZ-285 (Low). Fixing it makes both ARB keys unused → must delete them from both ARBs + `flutter gen-l10n`, or `check_unused_arb_keys.py` fails in Tool Tests.
- `app.dart` `AppFailureView` also shows raw startup error in release but is deliberate per LIZ-50; left as product decision.

## LIZ-277 done (2026-12-02, PR #883, merge `521c7ed`)

- Bilibili comment emotes render inline: `VideoCommentEmote{token,url}` + `VideoComment.emotes`; `_mapEmotes` keeps only `hdslb.com`/`bilibili.com` URLs; `_CommentContent` compiles `_EmoteMatcher` once per comment, scales with `MediaQuery.textScalerOf`, and falls back to the readable name on image error. Unmapped `[token]` stays text (deliberate: only the platform map identifies an emote). See `2026-12-02.md`.
- **GitHub Actions outage 2026-12-02 ~16:43–19:20 UTC**: PRs got no workflow runs and `gh pr checks` said "no checks reported". Check `https://www.githubstatus.com/api/v2/components.json` (`Actions`) before touching workflows; queued `pull_request` events were replayed 8–20 min after recovery. A draft PR opened during the outage had no `opened` run; pushing a commit (`synchronize`) triggered it.
- CodeQL `dart analyze` / `skills_lint` (`github-advanced-security`) can stay `queued` during degradation and are **not** required. Ruleset `23869296` requires only `format / Check Formatting`, `test / Run Flutter Test (3.50.2, 3.14.2)`, `build / Build Flutter App (android) (3.50.2, 3.14.2)`; `mergeStateStatus: UNSTABLE` with those green is mergeable (0 approvals required).
- `sudo apt-get install -y libsqlite3-dev` gives Drift tests the `libsqlite3.so` symlink; no `LD_LIBRARY_PATH` needed in this container.

## Sentinel check-only sweep (2026-12-03, base `bd05bfe`) — no ticket

- See `2026-12-03.md`. Reviewed everything changed since `de96e30`: new `BiliRiskControlInterceptor` (#854), comment emote allowlist, fixture capture path, release debug-overlay gate. No confirmed vulnerability, so no Linear issue filed (a no-change report is the intended outcome).
- Reusable non-findings: `normalizeBiliUrl` keeps userinfo but the emote allowlist checks `Uri.host`, so `hdslb.com@evil.com` is rejected; `saveResponse` writes only `bodyBytes`, so request/response headers (including the new `cookie`) never reach a committed fixture.

## LIZ-260 done (2026-11-30, PR #825, merge `1fffa46`)

- `NoMediaSourceScreen.message` made nullable `String?`; body falls back to new ARB key `sourceUnavailableBody` (en `No media source available` / zh `没有可用的数据源`). The 2 call sites that omit `message` (`router.dart` `_ScopedSourceBuilder`, `search_result_route_data.dart`) now localize. Route-branch widget test in `router_test.dart` (`_RouterTestWrapper` got a `locale` param).

## LIZ-315 done (2026-12-05, PR #934, merge `6b0e35f`)

- Creator-page video cards did nothing because `SpaceRouteData.build` captured `context.defaultNavigateToVideo` from the **route-level** context, which sits above `ServiceSourceProviders`. Invoking it ran `read<MediaSource>()` outside the provider scope → `ProviderNotFoundException` swallowed by the gesture layer. Fix: wrap `SpaceScreen` in a `Builder` inside `ServiceSourceProviders` (same pattern as `video_route_data.dart` and `search_result_route_data.dart`). `live`/`playlist` route data only pass `onBackClick`, so they were fine; `space` was the only offender.
- Route-level regression test pattern in `app/test/routing/router_test.dart`: real `GoRouter` with `/space/:mid` builder calling `SpaceRouteData(mid:..., source:'source_a').build(context, state)` + `/video/:id` placeholder; provide `CreatorProfileRepository`/`ChannelVideosRepository` from **outside** `_RouterTestWrapper` (ServiceSourceProviders only injects them when the source advertises the capability, so outer fakes are visible); tap `VideoCard`, assert `video v1`.
- 2026-12-05 environment: Flutter 3.50.0 (Dart 3.14.0) at `/home/openhands/sdk/flutter`; `flutter pub get` at root; full `(cd app && flutter test)` = **1334 tests** (~3m18s, run in background); `flutter analyze --fatal-infos --fatal-warnings` clean in ~20s. CI matrix now runs 3.50.0 / 3.50.1 / 3.50.2.
- `gh pr merge --squash --delete-branch` also fast-forwarded local `main`; `mergeStateStatus: UNSTABLE` with only Sourcery `pending` did not block. `Closes #931` auto-closed the mirror issue and moved LIZ-315 to Done.

## #920 done (2026-12-06, PR #937, merge `606caf6`)

- Bilibili reply code `12061` = UP owner closed comments (permanent, not rate limit). Added neutral `CommentsClosedFailure` in `packages/data`, mapped in `neutralizeBiliFailure`, and rendered a scrollable `_CommentEmptyState` (no retry) in `video_comments_view.dart`. See `2026-12-06.md`.
- Review follow-ups now fixed: a later page returning 12061 stops pagination (`hasMore:false`); `VideoCommentReplyState` carries typed `failure` + `isTerminal` so a closed reply thread cannot re-request on scroll/re-expand.
- Sourcery auto re-reviews the first 5 pushes (`Sourcery review` check); cubic-dev-ai also reviews and can add P2 follow-ups after each push. Reply with the fixing commit SHA then resolve via GraphQL.
- Fixture-body test pattern without a negative fixture file (README forbids failure fixtures in `bpi/testing`): `BiliNetworkSearch(client: MockClient(...))` + `BiliVideoCommentRemoteDataSource(network: ...)` feeds a real `{"code":12061,...}` body through the real converter.
- 2026-12-06 env: Flutter 3.50.0 / Dart 3.14.0; app suite **1339 tests** (~3m21s); bilibili **180**; analyze clean.

## #1192 done (2026-12-20, PR #1209, merge `6d1a7b6`) — read-only boundary, no remote writes

- Detail stack is read-only: `toggleLike`/`toggleFavorite`/`toggleSubscribe` gone from `VideoDetailRemoteDataSource` / `VideoDetailRepository` / `AppVideoDetailRepository`; `ToggleVideoLike` event gone. Favorite/follow write `LocalLibraryRepository` only; missing library → `VideoActionFailure.localLibraryUnavailable` (`本地数据不可用，操作未保存`). Like button copies the link (`likeReadOnly`).
- **`VideoState` is Equatable → identical consecutive `actionFailure` emits collapse**, so a repeated rejected write prompted only once. Handlers now call `_clearActionFailure(emit)` first (skipped when already null). Two reviewers (Codacy, Kilo) flagged it; the fix is 4 lines — don't dismiss a dedupe finding as "unreachable in production", the same channel swallows repeated real DAO write failures.
- CI flake to recognise: android build failing with `:url_launcher_android:compileDebugKotlin` + "Gradle threw an error while downloading artifacts from the network" is infra, not code — `gh run rerun <run> --job <job>` after it completes (a job still in progress cannot be rerun). See `2026-12-20.md`.

## #1188 done (2026-12-20, PR #1212, merge `bb9fbb3`) — Material 3 widgets

- 4 of 5 layouts migrated (`FilterChip`, `SimpleDialog`, `Badge.count`, `Card.filled`+`ListTile`); `HistoryRow` stays custom because `ListTile` caps `leading`/`trailing` height at 56dp (48 dense) and the thumbnail is 200×112.5. See `2026-12-20.md`.
- **A PR based on a feature branch cannot merge** ("base branch policy prohibits the merge" — required checks are main-only). Commit the CI-recorded golden blob directly instead; `Check Golden Provenance` still passes when the rerecord run's head is an ancestor of the PR head.
- `MediaQuery` inside `MaterialApp.home` does not reach `showDialog` routes; use `tester.platformDispatcher.textScaleFactorTestValue` for dialog text-scale tests and assert via `MediaQuery.textScalerOf(el).scale(100)` (`SystemTextScaler`, not `TextScaler.linear`). `find.text` matches off-viewport `SimpleDialogOption`s — prove scrolling with `.hitTestable()`.
- App suite is now **2069 tests**; CI matrix also runs **3.50.3 / 3.14.3** while required checks stay the 3.50.2 pair.
- **`packages/*` tests never run on PRs**: `test_matrix_report` in `.github/workflows/ci-test.yml` is gated on `push` to `main`; PR CI only runs app tests + format/analyze. Run the package suite locally and say so in the PR body.
- Unhandled `Completer.completeError` is reproducible in `package:test` without zone hooks: an un-listened error fails the test with `Bad state: …`. `future.ignore()` suppresses only that report and keeps `await future` throwing.
- **`diffThreshold: 0.01` hides small UI changes** (a 14dp icon ≈ 0.02% of a tall golden), so goldens can compare green while the baseline still shows the old UI. Re-record via `rerecord-goldens.yml` anyway (it needs **both** `reason` and `target_ref`, else 422) and commit the artifact blob directly.

## SDK bump to Flutter 3.50.2 / Dart 3.14.2 done (2026-12-07, PR #948, merge `4c9a430`)

- Changed: `.fvmrc` → 3.50.2; root/app/all package `environment` → `sdk ^3.14.2`, `flutter >=3.50.2`.
- **Flutter 3.50.2 `gen_l10n` now emits `package:material_ui/material_ui.dart` + `GlobalMaterialLocalizations.delegates`** when the package depends on `material_ui` (`gen_l10n.dart` `_kMaterialUiPackage`), replacing the old `flutter_localizations` triple-delegate import. `flutter pub get` runs gen-l10n (because `generate: true`), so the three tracked `*/lib/l10n/localization_file/*_localizations.dart` files change on any SDK bump and must be committed.
- `pubspec-matrix-action` (channel `any`) only includes stable releases: semver excludes prereleases for a `>=X` range, so the matrix with `>=3.50.2` is a single entry `3.50.2`. Version-suffixed required checks become `test / Run Flutter Test (3.50.2, 3.14.2)` and `build / Build Flutter App (android) (3.50.2, 3.14.2)`.
- Ruleset `23869296` required checks updated via API. **Neither token can write the ruleset as of 2026-12-22: `GITHUB_TOKEN` is a GitHub App installation token (PUT → 403 "Resource not accessible by integration"), `GITHUB_PERSONAL_ACCESS_TOKEN` and both `OH_GIT_CREDENTIAL_ACCESS_TOKEN_GITHUB*` return 401 (expired/scope-limited).** Only a maintainer with admin (bypass actor RepositoryRole 5) can update it, so an SDK bump PR stays `mergeStateStatus: BLOCKED` with every real check green until they do. The repo ruleset update is not part of the PR diff — do it alongside the PR or the PR blocks on the old, no-longer-emitted check name.
- Dart 3.14.2 formatter produced **0 changes across 657 files** (`dart format --output=none --set-exit-if-changed .`), so no repo-wide reformat was needed for this bump.
- Verified locally with fresh Flutter 3.50.2 (`/home/openhands/sdk/flutter`): analyze clean; app suite **1346 tests** passed; bilibili/youtube/data/bpi/ypi passed (`packages/model` has no tests, so `dart test` errors there — not a regression). CI required checks all green; merged `--squash --delete-branch`, `mergeStateStatus: CLEAN`.

## #1214 done (2026-12-20, PR #1228, merge `a9de4a3`)

- Dart: cancelling a subscription whose `async*` generator is suspended in `await for` does **not** cancel the inner stream, run `finally`, or complete `cancel()`; `yield*` does all three. Live danmaku data source switched to `yield*` so leaving a live room closes the socket. Details in `2026-12-20.md`.
- Test seams for WS code: `channelFactory` on the client, `wsClientFactory` on the data source; hand-written fake channel + `fake_async` (now a `bpi` dev_dependency).
- New test files must be added to `tool/test_matrix.py` `TEST_MATRIX`; `--report` regenerates the doc but `--check` fails until the mapping has the entry.
- GraphQL thread replies need `$t:ID!` (`String!` → type mismatch); resolve-thread still succeeds, so check each mutation's own response.
- kilo-code-bot false-positives on `new()` constructors (Dart 3.13 concise syntax); reverting to the class name trips `unnecessary_type_name_in_constructor` under `--fatal-infos`.

## #1220 done (2026-12-21, PR #1242, merge `b00c018`)

- Danmaku settings moved from `/settings/danmaku` into a `showModalBottomSheet` panel opened from the embedded row, the fullscreen bar and the live bar; `DanmakuDensity` (sparse/standard/dense) scales lane cap + same-lane gap and persists as a stable string. See `2026-12-21.md`.
- **Danmaku speed is `(screenWidth + textWidth)/duration`**, so longer comments are faster: releasing a lane on "previous tail entered the screen" alone lets a long follower pass through a short one. Release at `max(tailEntered, start + D - D*W/(W+w_new)) + gap` (per-lane `(start, width)`).
- A `SnackBar` raised from inside a `showModalBottomSheet` renders under the sheet — show failures inline; after a failed multi-key save, re-`load()` storage instead of restoring a pre-commit snapshot.
- Lane-overlap property test recipe: sample the timeline at 0.1 s, rebuild geometry from `danmakuTextOffset` + `runes.length * danmakuFontSize`, force one lane with `Size(800, 14)`.
- Keep `.openhands/memory/` changes out of feature PRs (`git commit -a` will sweep them in); baz-reviewer flags it as scope creep.

## #1216 PR 1 done (2026-12-21, PR #1246, merge `03a1fa4`)

- Video detail master-detail breakpoint is **661dp of content width** (380 left + 280 right + 1dp divider), measured after subtracting the 320dp queue sidebar; 600–660dp stays single-column. Side pane 38% (280–340) below 840dp, 36% (**340**–400) above — a 280 floor there made 839→840 *shrink* the pane.
- Fixed-width `TabBar` clips labels silently (no RenderFlex error): at 661dp + 2.0x the `播放队列` label laid out 108.0dp vs 112.62dp intrinsic. Assert with `tester.renderObject<RenderParagraph>(find.text(...))`: `size.width >= getMaxIntrinsicWidth()`. The video side pane uses `isScrollable: true`.
- "Has queue" = `items.isNotEmpty || requestedCount > 0`; an all-failed queue must still open `PlaybackQueueSheet` to show the unavailable count.
- PR 2 (2-row control bar, back-button proportions, single-line creator card, 2.0x at 600–660/1280+) is still open on #1216. A closing keyword (Closes / Fixes / Resolves) followed by the issue number closes that issue on merge, even when the sentence around it says not to, and backticks do not disable it — write "refs #N" instead. Never copy such a phrase into a PR body.

## #1216 PR 2 done (2026-12-21, PR #1253, merge `7642047`)

- `_PlayerBackButton`: visual disc 48→36dp via `icon: SizedBox(48, child: Align(topLeft, Container(36)))`; tap target from `minimumSize: Size(48,48)` — **do not** add `tapTargetSize: shrinkWrap` (codacy flagged it as an unclear 48dp guarantee). Centering the disc puts it 14dp from the picture corner instead of `insets.xs` = 8dp; a reviewer measured that exactly.
- Control bar 2-row is **blocked on a product decision**: measured transport row 242dp + secondary row 343dp = 585dp vs ~454dp usable in the foldable's 470dp pane, so `>=440dp → 2 rows` is impossible without an overflow menu that would hide queue/prev/loop (#1219 made the queue entry permanent). Options A/B/C posted on #1216; issue stays open.
- Creator card needed no change: `_creatorActionsInlineMinWidth = 340` (#1145) + left pane >=380dp keeps it inline; covered by a new 760×800 test.
- New tests: 620×900@2.0x (3 tabs), 1280×900@2.0x (three panes), back-button disc geometry + tap outside the disc, creator card single line. All mutation-checked (`_masterDetailMinWidth` 661→600, `_queuePaneMinWidth` 1280→2000, inline width 340→500, disc 36→48, topLeft→center).
- App suite **2155 passed**; analyze/format/subset-check clean. Review: 3 threads (codacy MEDIUM, 2 from liziq21) all FIXED in `56196e5`; devlo/Sourcery/Codex/sinatra/HeyDeer/cubic unavailable, baz+kilo no findings.

## #1218 done (2026-12-21, PR #1252, merge `7223935`)

- Danmaku outline: `danmakuOutlineWidth(outlineRadius, fontSize, baseFontSize)` scales the stroke with the final font size (floor 1px, 0 stays 0); default radius 2 → 1 (ring 2.03 → 1.01px, still closed, contrast unchanged). **`baseFontSize` must be the unscaled `settings.fontSize`** — `_baseFontSize(settings, size)` cancels the viewport factor and leaves small-window outlines at full thickness.
- **Changing a `DanmakuSettings` default requires changing the matching `PreferencesKey` default too**: `load()` reads the preference key's `defaultValue`, so the constructor default never applies to users without stored prefs. Test via `DanmakuSettings.load` on an empty store.
- `Paint.strokeWidth` is float32 → compare with `closeTo(x, 1e-5)`.
- Production-path proof pattern: paint one frame with `DanmakuRenderCache`, then `obtain(...)` with the expected key — a cache **hit** proves the value the painter used.

## SDK bump to Flutter 3.50.4 / Dart 3.14.4 + #1177 icon/ARB fix (2026-12-22, PR #1260)

- Same PR carries the bump and the #1177 item-B-2 fix (`f818304`); auto-merge squash left enabled because the ruleset still names the 3.50.2 checks.
- **Bumping the lower bound removes the old required check name from the matrix** (single-entry matrix → `(3.50.4, 3.14.4)`), so `gh pr merge` answers "the base branch policy prohibits the merge" while every emitted check is green. `--admin` is a bypass; do not use it — report the blocker instead.
- `tool/test_arb_metadata.py` requires **identical placeholder metadata (`type`/`example`/`description`) across locales**; a Chinese placeholder description fails it even though the top-level `description` may differ.
- `check_unused_arb_keys.py` scans `app/test` too, so an ARB-level unit test referencing the key hides a production-code revert to string concatenation. Keep the key referenced only from `app/lib` (assert rendered text in a widget test instead) and the gate becomes the structural guard.
- `AppIcons.libraryAdd = Icons.library_add_rounded` is the "add to local playlist" glyph; `queue` stays for the temporary playback queue, `videoLibrary` for the local-playlist family.
- Linux desktop verification works in this container: `apt-get install clang cmake ninja-build pkg-config libgtk-3-dev libmpv-dev libsqlite3-dev xvfb imagemagick xdotool`, then `flutter build linux --debug`, `Xvfb :99 -screen 0 1400x900x24`, run `build/linux/x64/debug/bundle/app` with `DISPLAY=:99 LIBGL_ALWAYS_SOFTWARE=1`, capture with `import -window root`, drive with `xdotool`. The app reaches the real Bilibili API, so pages render with live data.
- Drift tests need a `libsqlite3.so` symlink in this image: `ln -s /usr/lib/x86_64-linux-gnu/libsqlite3.so.0 /tmp/sqlitelib/libsqlite3.so` + `LD_LIBRARY_PATH=/tmp/sqlitelib`.
## #1177 audit items (2026-12-21)

- Issue #1177 is an umbrella audit of unresolved review threads on merged PRs; each item is claimed with an `[AI CLAIM] openhands — 事项 …` comment and closed with `[AI HANDOFF]`. Claim **one item per PR**.
- Done: A1 (#1168, `9034340`), A2 (#1167 threads, PR #1256 `1c867c7`), A9 (#1160, PR #1259 `0c27e51` — 2026-12-22), A3/A5/A6/A10–A14 earlier. Remaining: A4 (#1137), A7 (#1123), A8 (#1119), B (#1164 ×2, #1161, #1143).
- Player layout contract (from A9): the back-entry overlay must never cover a button **center** (`coveredButtons`); full non-overlap is not always possible — 300dp wide + queue needs 56 + 280 > 300. `_RenderEmbeddedPlayerLayout` keeps controls inside the box by clamping `controlsTop`, combines rows when the box is short, and gives the overlay a left lane capped by `controls.getMinIntrinsicWidth(infinity)` (the non-wrapping transport `Row` does not grow in height, so a too-wide lane overflows silently).
- Feed pagination facts (from #1169): filters are pushed into `FeedDao.getEntriesPage` before `LIMIT`; channel unread is `getUnreadCountsByChannel()` grouped by `(source_id, channel_id)`; global unread is `getUnreadCountForAllSources()`; `availableSourceIds` comes from subscriptions only. Any "window hides X" finding against `FeedCubit` predates this.

## #1233 done (2026-12-21, PR #1247, merge `13cc886`)

- `$styles` is only assigned when an `AppScaffold` builds, so screens that can render outside it (the router `errorBuilder`, `NoMediaSourceScreen`) must read `Theme.of(context).colorScheme.*`; `dark_theme_golden_test` wraps `AppScaffold` and cannot catch this.
- Feature widgets must not import `go_router` / `routing/routes.dart`; pass a `VoidCallback` (`goHomeCallback(context)` supplies it at 8 call sites).
- **A conflicted PR gets no `pull_request` workflow runs at all** — the check suite reads `startup_failure` with 0 check runs and `gh run list` shows nothing, which looks like a GitHub outage. `mergeable: CONFLICTING` is the tell: fetch main, merge it into the branch, and CI starts on the next push. Closing/reopening or pushing empty commits does not help while the conflict stands.
