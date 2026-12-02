# App Review notes — paste into App Store Connect

Kept in the repo because these notes have drifted from the app twice, and a
reviewer sent looking for something that does not exist is how both previous
rejections started. Update this file in the same commit as any change to the
onboarding, the tab names, or the blocking flow.

Everything below is checked against version 2.3 (4).

---

## Paste from here

**NoFeed needs a physical device.** Screen Time (Family Controls / Managed
Settings) does nothing at all in the Simulator — permission cannot be granted
and no app can be blocked. Please test on an iPhone.

NoFeed is an iPhone app. It runs on iPad in iPhone compatibility mode; Screen
Time must be granted on whichever device is used.

### Seeing an app get blocked — about 60 seconds

1. Launch the app and step through onboarding. On the "Screen Time Access"
   page, tap **Grant Screen Time Access** and allow the system prompt. (The
   device must not already have a Screen Time passcode set by someone else.)
2. Tap **Start Focusing** to reach the app. (If Screen Time was not granted,
   this page reads **Almost there** instead, with a second chance to grant it
   and a **Continue without blocking** option. Without the permission the app
   can time a session but cannot block anything.)
3. You land on the **Focus** tab with the **Work** profile selected. Use the
   **−** button to shorten the session if you like; five minutes is the
   minimum.
4. Tap **Begin focus**. The first time only, a short alert explains that
   NoFeed will ask to send notifications (one when a session ends, one before
   a scheduled session). Tap **Continue**, then allow or decline the system
   prompt; the session starts either way.
5. Leave NoFeed and open any other app. NoFeed's block screen appears in its
   place: *"<App> is behind this door."* with a **Back to focus** button.

No setup is required to see this. All four bundled profiles — Work, Study, Gym,
Sleep — block everything by default, so step 1 to step 5 is the whole path.

### Choosing specific apps to block

1. **Settings** tab → **Focus profiles**. (The same list also opens from the
   **Schedule** tab → **All profiles**.)
2. Tap any profile (for example **Gym**) to open it.
3. Tap **Edit** at the top right.
4. Turn **Block everything** off. A **Blocked apps** row appears.
5. Tap the **Choose** row and pick apps in the system picker.
6. Tap **Save**.

### Ending a session

Hold **Hold to end early** at the bottom of the session screen for three
seconds. If the profile has **Strict mode** on, the hold is a full minute and
the label says so. There is no confirmation dialog in either case.

### Locked sessions (optional, off by default)

A profile with Strict mode on can also be set to **Lock it** (profile editor,
under Strict mode). Before a locked session starts, an alert explains exactly
what it does and asks the user to confirm. While it runs:

- it behaves like Strict mode: no pause, and ending early is a one-minute
  hold on **Hold for a minute to end early**, available at any time;
- no app can be deleted from the device (`ManagedSettings`
  `application.denyAppRemoval`), so deleting NoFeed is not a way around it.

The restriction is always temporary and always the user's own choice. It ends
when the session's time is up, including when NoFeed is not running: the
DeviceActivity monitor releases it. Ending the session early releases it at
once. Nothing is locked unless the user turns this on for a profile and
confirms the alert.

### Places and location (optional, off by default)

**Schedule** tab → **Places** → **Save where you are now**. A saved place
blocks a chosen profile's apps while the user is there. Location is requested
only at that moment: While Using first, then **Always**, because arrivals have
to be noticed with NoFeed closed (iOS region monitoring, `CLMonitor`). Without
a saved place NoFeed never asks for location. The location is used only on
the device; nothing is stored apart from each saved place's centre, radius
and name, and nothing is sent anywhere. A block started by arriving ends when
the user leaves, and after twelve hours at most. One switch (**Use places**) turns
the whole feature off, and each arrival can be waved off with **Not this
time**, in the arrival notification or on the Places screen.

### Focus with a friend (SharePlay, optional)

During a session, the **two people** button at the top right opens **Focus
with a friend**. **Invite with SharePlay** (or **Start SharePlay** in a
FaceTime call) starts a `GroupActivity`; the friend's NoFeed starts a session
ending at the same time, and each sees one line about the other: focusing,
ended early, finished or left. That word and the end time are all that is
exchanged (`GroupSessionMessenger`). **Send an invite link** shares a web link
that opens NoFeed to a session ending at the same time, with nothing sent
back. Nothing is shared unless the user starts or joins.

### iCloud sync (optional, off by default)

**Settings** → **iCloud** → **Sync with iCloud** mirrors sessions, profiles
and schedules to the user's private CloudKit database. It takes effect the
next time the app opens. The apps a profile blocks (Screen Time tokens) are
never synced, since they only work on the device that chose them.

### Apple Watch

NoFeed's Watch app lists the profiles and starts one on the iPhone, shows the
running session's countdown in a ring, and ends it with **Hold to end** (a
minute for strict profiles). It needs the iPhone: Screen Time blocking happens
only there. Open NoFeed on the iPhone once so the Watch receives the profiles.

There is also a **NoFeed** complication for the watch face (long-press the
face › Edit › Complications). During a session it shows the countdown; at
other times it shows today's plant, which grows with each session that day.

### The four tabs

**Focus** · **Insights** · **Schedule** · **Settings**

### Privacy

NoFeed uses Apple's Screen Time APIs. App usage stays on the device inside the
Family Controls sandbox — the app never receives, stores or transmits which
apps the user has installed or opened. There is no account and no server.

## Paste to here

---

## Things these notes must NOT say

Each of these was wrong in a previous version and cost a submission:

- **No Apple Music or Spotify integration.** It has never existed. Zero matches
  for `Spotify`, `MusicKit` or `Apple Music` anywhere in the project.
- **Apps are not picked on the Focus tab.** The picker lives in the profile
  editor and the schedule editor only.
- **There is no "I need it for 5 minutes" button.** It was removed at `bffd52c`:
  Screen Time withholds the `ApplicationToken` from a category shield, so the
  pass had no app to name and the button could never work.
- **There is no 5-second wait screen for strict sessions.** It was replaced
  in 2.3 by a 60-second hold on the session screen.
- **The CTA is "Begin focus", not "Start Focus".** The tabs are "Focus /
  Insights / Schedule / Settings" — not "Home", not "Profiles", not
  "Schedules". The onboarding button is "Grant Screen Time Access".

## What the two rejected findings were, and what changed

Useful if a reviewer raises either again.

**"In the Profiles section, the features were unresponsive, preventing us from
selecting a specific app to block."** Correct. Every row in the Profiles list
drew a disclosure chevron but the tap only set the active profile, which
changes nothing visible; the editor was reachable solely by an undiscoverable
trailing swipe. Screens 20b and 20c were built and the row now navigates
(`35882ef`).

**"The app failed to block other apps after turning on Focus."** A session
shorter than fifteen minutes registered no DeviceActivity entry, and the shield
reconciler derives its whole state from that store — so it read "nothing is
enforcing" and cleared every shield mid-session while the countdown carried on
(`80b7175`). Fixed and confirmed blocking on device. Note this was traced from
the code rather than reproduced, because Screen Time cannot be exercised in the
Simulator.
