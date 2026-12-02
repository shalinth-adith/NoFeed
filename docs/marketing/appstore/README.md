# App Store screenshots

Ten screenshots at 1320 × 2868, the 6.9" iPhone size App Store Connect requires.
Upload `final/01-…` to `final/10-…` in order. They are opaque RGB PNGs, as App
Store Connect requires. 2.4's features (2, 3, 6) come straight after the hero,
because the first three are the ones a search result shows.

| # | Caption | Screen |
|---|---|---|
| 1 | Block the apps that eat your day | A running session beside real block screens for Instagram, YouTube, X and TikTok |
| 2 | Every session grows your garden | Insights › Moon Garden: a leaf, a bud and two eclipse flowers |
| 3 | Start it from your wrist. | The same session on iPhone and Apple Watch, captured together |
| 4 | A pause, not a lecture. | The block screen for Instagram |
| 5 | It holds. Even if you force-quit. | Lock Screen with the session's Live Activity |
| 6 | Know your focus. Beat your week. | Insights: weekly challenge and focus score |
| 7 | One tap. Work, Study, Gym. | Focus tab with the four built-in profiles |
| 8 | Your mornings, protected automatically | Schedule tab, weekdays 9:00–11:00 |
| 9 | Your garden and streak, right on your Home Screen | A clean Home Screen with the streak widget (Start Work) and the medium Moon Garden widget |
| 10 | No account. No tracking. Nothing leaves your phone. / Free. No subscription. Ever. | Type only |

`final/6.3/` holds the same ten at 1206 × 2622 for the 6.1"/6.3" slot,
resampled from the 6.9" set (the two ratios differ by under 0.1%):

```bash
for f in final/[0-9][0-9]-*.png; do sips -z 2622 1206 "$f" --out "final/6.3/$(basename $f)"; done
```

The product-page header art (`final/header/`) comes from `header.swift`.

Slide 1 is the one most people see, so it carries the most information. iOS's
own app picker would be better still, but it cannot run on Simulator (no Screen
Time, and none of these apps are installed). Capture it on an iPhone with those
apps selected, save it as `raw/01-picker.png`, and `compose.swift` uses it for
slide 1 automatically. A recreated picker with those companies' icons would be a
screen the app never shows, carrying third-party trademarks, so it is not made here.

Caption 9 was once "Streaks and a score you earn", when the app computed a score
it never showed. Since 2.4 Insights shows the focus score, so slide 6 can.

## Recapturing

Every frame in `raw/` is a real Simulator capture from a DEBUG build on an
iPhone 17 Pro Max, with a clean status bar:

```bash
xcrun simctl status_bar booted override --operatorName " " --time 9:41 \
  --wifiBars 3 --cellularBars 4 --batteryState charged --batteryLevel 100
```

Launch arguments, all DEBUG-only:

- **1 and 2 (block screens):** `NoFeedUITestBypassScreenTime NoFeedPreviewBlockScreen <App>`,
  saved as `raw/01-door-<App>.png` (and `raw/01-block.png` for Instagram). Add
  `NoFeedPreviewClock 9:24` and set the status bar to `--time 9:24`, so the screen
  says "Opens at 9:40 AM" whenever it is captured; the countdown stays real.
  Slide 1's phone is `raw/01-session.png`, a session started from the Focus tab
  with the same status-bar time.
  iOS draws the real shield and the Simulator cannot raise one, so this shows the
  extension's own text. Set the status-bar time to now: the screen quotes the real
  clock ("Opens at …").
- **3 (Lock Screen):** start a session, press Lock twice, then capture. Leave
  `--time` out of the override, or the Lock Screen shows the wrong date. The big
  clock and the "until" time are the Mac's real clock, so capture during the day.
- **4, 5, 6:** `NoFeedUITestBypassScreenTime NoFeedUITestResetSession
  NoFeedUITestResetProfiles NoFeedUITestSkipOnboarding NoFeedUITestResetHistory
  NoFeedSeedDemoHistory NoFeedSeedPlainNotes NoFeedUITestResetSchedules
  NoFeedSeedDemoSchedule`, then open Focus, Schedule, and Insights › See all sessions.

Add `-AppleLanguages "(de)" -AppleLocale de_DE` for another language, then edit the
captions in `compose.swift` and run it:

```bash
cd docs/marketing/appstore && swift compose.swift
```

### The 2.4 slides (2, 3, 6)

All in dark mode (`xcrun simctl ui booted appearance dark`), with the status bar
override above, after launching with:

```
NoFeedUITestBypassScreenTime NoFeedUITestResetSession NoFeedUITestResetProfiles
NoFeedUITestSkipOnboarding NoFeedUITestResetHistory NoFeedSeedDemoHistory
NoFeedSeedPlainNotes NoFeedSeedGardenWeek 1,2,4 NoFeedGrowGardenToday 4
NoFeedUITestResetSchedules NoFeedSeedDemoSchedule
```

`NoFeedSeedGardenWeek 1,2,4` adds sessions to the week's first three days so the
garden shows a leaf, a bud and a flower (a plant's stage is its day's session
count); `NoFeedGrowGardenToday 4` makes today a flower too.

- **2, `raw/06-garden.png`:** the Insights tab as it opens.
- **6, `raw/07-score.png`:** Insights scrolled so "Your week in review" sits
  below the clock. The page has no bar to hide what scrolls under the status
  bar, so the top 157 px are replaced with the status bar from `06-garden.png`
  and rows 157–250 filled with the page background. Nothing below that is touched.
- **3, `raw/08-watch-phone.png` + `raw/08-watch.png`:** start Work on the
  iPhone, open NoFeed on the paired Watch Simulator, and capture both in the
  same second (`simctl io … screenshot` for each, in parallel) so the
  countdowns agree. `compose.swift` crops the Watch's status row: its clock
  can't be set to 9:41, and the Simulator shows a "disconnected" icon.
- **9, `raw/09-widgets.png`:** a fresh Simulator ("NoFeed Marketing"), so the
  Home Screen holds only Apple's apps, with the same launch arguments run once
  to seed the store. Edit › Add Widget › NoFeed: the small streak widget and the
  medium Moon Garden. (Slide 9 was "Streaks you earn", whose streak and goals
  slide 6 now shows.)

