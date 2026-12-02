# NoFeed 2.3 (4) — production launch readiness

**Date:** 2026-12-02 · **Code:** `d0070a2` + this commit · **Toolchain:** Xcode 26, iOS 26 / watchOS 26 Simulators

## Update — same day: R1, R3–R11 fixed in code

Every finding below that code can fix is now fixed: R1, R3–R11, plus a new
one (F5) found while fixing R6. The code is covered by **270 unit tests**
(10 new), and the build and full suite were re-run. **R1, R3 and R4 change
behaviour the Simulator cannot show** (Screen Time, background launches), so
they move into the device checklist in §6. R2 is unchanged: it is testing on
the device, not a code change.


**Ready to upload. The decision to launch rests on two device checks, not on code.**

Everything that can run off a real device passes. That covers the automated tests, the Release archive and App Store signing, the privacy manifests, all five languages, the upgrade from an older install, and the iPhone↔Watch sync. Two blockers for upload were found and fixed today.

What remains is in the parts the Simulator cannot run: Screen Time blocking, the Shield and Monitor extensions, iCloud and the Watch on a wrist. One finding there is a real behaviour gap: short sessions can leave apps blocked after the timer ends. Phases 5–10 have not yet been tried on your iPhone. Section 3 rates each risk.

| Area | Result |
|---|---|
| Unit tests (Swift Testing) | **260 / 260 pass**, 36 suites |
| UI tests (XCUITest) | **45 / 46 pass, 1 skipped by design.** The one failure was a flaky test, fixed and re-run green (§2.3) |
| Release archive | **Succeeds.** 7 bundles, all at 2.3 (4) |
| App Store signing (local export, no upload) | **Succeeds.** Apple Distribution on all 7 bundles, `get-task-allow` false |
| Entitlements | Family Controls on the 4 Screen Time bundles; App Group on all 7; push and iCloud set to **Production** |
| Privacy manifests | **Fixed today.** Present in all 7 bundles; the 2 Watch bundles had none |
| Localization | **664 strings × 5 languages, 0 missing** |
| Upgrade from an older install | **Passes.** Data kept, schema migrated (§2.4) |
| Watch ↔ iPhone | **Passes in the Simulator.** Start, pause, resume and hold-to-end, in both directions |
| Debug hooks / dummy data | **Clean.** All launch switches inside `#if DEBUG`; the repo's dummy-data sweep is clean |
| Watch App Store requirements | Icon 1024², no alpha ✓ · screenshots captured at 416×496 ✓ (`docs/screens/watch/`) |

---

## 1. Fixed today

| # | Problem | Why it mattered | Fix |
|---|---|---|---|
| F1 | `NoFeedWatch` and `NoFeedWatchWidget` had **no `PrivacyInfo.xcprivacy`**, though both read `UserDefaults` (the App Group store, and the Watch's state cache) | App Store Connect checks each bundle separately. A required-reason API with no declaration gets ITMS-91053. | Added a manifest to each (`CA92.1`, `1C8F.1`); confirmed inside the signed IPA |
| F2 | The archive made at 11:05 this morning predates F1 | Uploading it would ship the Watch bundles without manifests | Make a new archive (see §5) |
| F3 | App Review notes described the Watch app as it was before the complication | Previous rejections began with notes that didn't match the app | Watch section updated; notes re-pinned to 2.3 (4) |
| F5 | **A Claude Code shell log (`commands.log`) shipped inside `NoFeed.app`.** A hook writes a log into whatever folder a shell changes into. One landed in `NoFeed/Resources/Fonts/` in June, and XcodeGen bundled it. It is in every archive since 2026-09-09, including App Store builds. Its contents are 5 lines from 2026-06-24 (one `cd` and `sed`): no secrets, but they show the Mac username and folder layout. | Anyone can unzip a public app; build artefacts must not ship | Deleted, and every folder source in `project.yml` now excludes `**/.claude/**`. Verified by planting a log in `Shared/` and `Fonts/`: it is not picked up. |
| F4 | Flaky UI test `testSavingAProfileSelectsItAndLeavesTheUserOnFocus` | A red run hides real regressions | Its scroll helper stopped when the button *existed*, not when it was *tappable*, so the button could sit under the floating tab bar. It now waits for tappable. |

---

## 2. What was tested, and how

### 2.1 Automated suites
`xcodebuild test`, scheme `NoFeed`, iPhone Simulator with clean state.
- **Unit tests: 260 pass.** Covers sessions and streaks, the shield reconciler, schedules, limits, the focus score, the Moon Garden day rule and midnight timeline, the weekly recap and challenges, formatting, the Watch payload, locked sessions, the unlock window and iCloud selection handling.
- **UI tests: 46.** Includes the accessibility audit of every screen and onboarding, the profile and schedule editors, the session screens, the profile detail and edit flow (the 1.0 (35) rejection path), and Dynamic Type at XXXL. `LocalizedScreenshots` is skipped unless a language is requested; that is by design.

### 2.2 Release build and App Store signing
- `xcodebuild archive -configuration Release` succeeded.
- `xcodebuild -exportArchive` used `method = app-store-connect` and `destination = export`. That is the same re-signing the Upload button performs, without sending anything. Automatic signing created the distribution profile for the new complication bundle (`…Zenly.watchkitapp.face`) without errors.
- Inside the signed IPA: every bundle is **2.3 (4)**; `aps-environment = production`; `icloud-container-environment = Production`, which matches the CloudKit schema deployed on 2026-12-01.

### 2.3 The one UI failure
It failed once in the full run, which shared the machine with an archive build. Run alone it then passed **3 out of 3** times. After the helper fix, its whole suite (5 tests) passed. Verdict: a flaky test, not an app bug.

### 2.4 Upgrade migration (real test, not a code read)
The audit flagged that the Core Data model was edited in place on 2026-10-16 (`reflectionRaw` added in `1790715`), with no versioned model. I tested it:
1. Built the app at `e180e87`, the commit just before that change, installed it on a clean Simulator and seeded a week of history: 4 sessions, 4 profiles, no `ZREFLECTIONRAW` column.
2. Installed the current build over it and launched without seeding.
3. **Result:** the column was added, **4 sessions and 4 profiles kept**, and the app shows the old history ("4-day streak · 1 hr 50 min today") with no store-error banner. Core Data inferred the migration from the model cached inside the store.

### 2.5 Watch, end to end (Simulator pair)
- Watch: tap **Work** → the session starts on the iPhone → the Watch ring counts down.
- iPhone pause → Watch "HELD · Held on your iPhone".
- iPhone resume → Watch running again.
- Watch hold-to-end (3 s) → the session ends on both.

### 2.6 Static release checks
- Every DEBUG launch switch (`NoFeedSeedDemoHistory`, `NoFeedGrowGardenToday`, `NoFeedUITestBypassScreenTime`, `NoFeedPreviewFace`, …) is compiled out of Release.
- The four greps of the dummy-data checklist return nothing in app code.
- `l10n.py sync` against the Release build found no new keys; `missing` reports 0.

### 2.7 Code audit
An independent read-only audit of the extensions, persistence, the session controller, the Watch link, notifications and the widgets. It found **no reachable crash sites**: every force unwrap, `try!` and index is guarded. Every App Group read falls back safely. No extension loads Core Data, CloudKit, images or network. Its findings, each checked against the code, are in §3.

---

## 3. Risk register

**Chance** = how likely real users hit it. **Impact** = how bad it is when they do. **Fix** = effort to remove it.

### High

| # | Risk | Chance | Impact | Status / fix |
|---|---|---|---|---|
| R1 | **Apps stay blocked after a short session ends.** Sessions under 15 minutes are never handed to Screen Time's scheduler (`ScheduleCenter.swift:70`, a deliberate trade-off documented in the code). If iOS suspends NoFeed, which it does seconds after the user leaves, nothing lifts the shields when the timer ends. The "Focus complete" notification arrives, but apps stay blocked until NoFeed is opened. Answering the reflection from the Lock Screen does not open the app. The same applies to resuming a pause with under 15 minutes left. | **High.** 5 minutes is the minimum, and the review notes invite the reviewer to shorten the session. | **Medium-High.** It looks like "it won't stop blocking". A reviewer who opens a blocked app after the timer may reject it. | **Fixed in code; confirm on device (§6).** Every session is now handed to DeviceActivity. A short one gets an interval that ends at its end and starts 16 minutes earlier, in the past; the shields still follow the session's own recorded window. A start back-dated across midnight carries full dates. `ScheduleCenter.oneOffInterval`, covered by `OneOffIntervalTests` (6 cases). |
| R2 | **Phases 5–10 have never run on a device**: locked sessions (`denyAppRemoval`), weekly challenges, Places (location), Focus with a friend (SharePlay), iCloud sync, Apple Watch on a wrist. Also the unlock window's re-lock (memory note: shield path still unverified). | **High** that *something* in this set behaves differently on a device. The Simulator cannot run Screen Time, region monitoring, SharePlay or real iCloud. | Varies. Locked sessions are the worst case (app deletion denied). | **Not done.** Run `docs/TEST_PHASE_5.md` to `TEST_PHASE_10.md` on your iPhone (and Watch) before *release*. Uploading to TestFlight first is safe. |

### Medium

| # | Risk | Chance | Impact | Status / fix |
|---|---|---|---|---|
| R3 | **Watch "Start" does nothing when the iPhone app isn't running.** A Watch message wakes the iPhone app in the background, but the command handler is set in the root view's `.task` (`NoFeedApp.swift:171`), which never runs without a scene. The command is dropped and the Watch shows no error. Today's Simulator test had the iPhone app open, so it passed. | **Medium.** iOS often terminates background apps. | **Medium.** The Watch's main action fails silently. | **Fixed in code; confirm on device (§6).** The handlers are set in `App.init`, which a background launch runs, and every Watch command restores a killed session first. |
| R4 | **Live Activity "Resume" is lost if the app was killed while paused.** The intent launches the app in the background; `resume()` sees an idle controller and returns (`FocusSessionController.swift:361`). | **Medium.** Pauses can last hours. | **Medium.** The button does nothing; opening the app works. | **Fixed in code; confirm on device (§6).** The Live Activity handler restores first (a no-op if the session is already loaded). |

### Low

| # | Risk | Chance | Impact | Status / fix |
|---|---|---|---|---|
| R5 | A schedule deleted or disabled **on another iCloud device** keeps its DeviceActivity monitor on this one (`ScheduleStore.reactivateAll` only starts monitors, never stops orphans). It then blocks daily and isn't in the UI to turn off. | Low. Needs iCloud sync (off by default) and 2 devices. | **High** when hit | **Fixed.** Every re-arm stops any `zenly.schedule.*` monitor, shield entry and notification that no enabled schedule owns. The sweep is skipped if the store failed to open, so the empty fallback can never stop real schedules. |
| R6 | The 6 MB Monitor extension compiles all of `Shared/`, linking SwiftUI, AppIntents and ActivityKit it never uses. That leaves less memory headroom, and an overrun is a silent kill (no shield change at a schedule's start or end). | Low-Med | High if hit | **Fixed.** The Monitor compiles 9 shared files instead of 30 and no longer links AppIntents. Measuring peak memory with Instruments on a device is still worthwhile. |
| R7 | **Notification cap.** iOS keeps 64 pending notifications. Each every-day schedule queues 21. Three schedules plus the recaps exceed 64, and the extras are silently dropped. | Low | Low-Med | **Fixed.** An every-day schedule uses one daily trigger per notification (3 instead of 21). Upgrading users are migrated on the next launch. |
| R8 | **DeviceActivity's 20-activity limit.** Each schedule, limit and place counts. Past 20, registration fails quietly (it is only `print`ed). | Low | Medium | **Fixed.** A refusal from iOS raises a dismissible banner that says what isn't running and how to fix it (5 languages, checked in English and German). |
| R9 | **Share cards can't be saved to Photos.** No `NSPhotoLibraryAddUsageDescription`, so iOS hides "Save Image". Tested: **no crash**, and Save to Files, Copy and Shared Album work. | n/a (feature gap) | Low | **Fixed.** `NSPhotoLibraryAddUsageDescription` added, with 5 translations. |
| R10 | `ScheduleAutoStartLog` writes one App Group key per schedule per day and never prunes. | Low | Low | **Fixed.** One key per schedule; old per-day keys are swept on the next start. Tested. |
| R11 | A stray untracked `NoFeed 2.xcodeproj` (a Finder copy from Dec 1) sits next to the real project. Archiving from it would ship a stale build. | Low | Medium | **Fixed.** Moved to the Trash (recoverable). |

### Retired by test today
- **Upgrade migration**: passes (§2.4).
- **Share-sheet crash**: does not happen (R9).
- **Missing Watch privacy manifests**: fixed (F1).
- **Flaky UI test**: fixed (F4).

---

## 4. Recommendation

1. **Fix R1 before release.** It's the only finding likely to show up in App Review. Fixing R3 and R4 at the same time is cheap.
2. **Upload 2.3 (4) or later to TestFlight now.** Signing and packaging are proven. Run phases 5–10 and the R1 fix on your iPhone and Watch from that TestFlight build.
3. **Submit for review** once R1 is confirmed on a device and nothing in phases 5–10 is broken. Paste `docs/APP_REVIEW_NOTES.md`, and add the three Watch screenshots from `docs/screens/watch/`.

## 5. Uploading

The project is generated by XcodeGen, so pull and run `xcodegen generate` first; that brings in the Watch manifests. Then in Xcode: **Product › Archive › Distribute App › App Store Connect**. If App Store Connect rejects the upload with **90186 / 90062** (train closed), 2.3 has already been released: raise `MARKETING_VERSION` in `project.yml` to 2.4 and archive again. Upload alone does not submit anything for review.

## 6. Device checklist for this build

The Simulator cannot run Screen Time, so these checks need your iPhone:

1. **R1. Short session ends on its own.** Start a **5-minute** session and leave NoFeed (lock the phone or open another app). After 5 minutes, without opening NoFeed, open a blocked app: it opens normally. Repeat with a 10-minute session, and with a pause that resumes with under 15 minutes left.
2. **R1. Blocking still holds during the session.** In that 5-minute session, a blocked app shows the block screen until the end.
3. **R3. Watch start with the iPhone app closed.** Swipe NoFeed away in the iPhone's app switcher. On the Watch, tap a profile: the session starts on the iPhone and apps are blocked. Then hold to end on the Watch: blocking lifts.
4. **R4. Live Activity resume after a kill.** Pause a session, swipe NoFeed away, then tap Resume on the Lock Screen Live Activity: the countdown runs again.
5. **R2. Phases 5–10.** `docs/TEST_PHASE_5.md` to `TEST_PHASE_10.md`.

