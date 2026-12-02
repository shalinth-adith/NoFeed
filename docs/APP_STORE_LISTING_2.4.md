# NoFeed 2.4 — App Store listing text

Paste into App Store Connect › 2.4. What's New is in `WHATS_NEW_2.4.md`.
Every claim below was checked against the code on 2026-12-02: unlock-window
lengths (`UnlockWindow.choices`), the locked session's one-minute hold
(`1752c3b`), Siri phrases (`ChallengeIntent.swift`), iOS 17 (`project.yml`),
and no ads or analytics SDK in the project.

## Promotional Text (170 max; editable any time without review)

New: NoFeed on Apple Watch, and a Moon Garden that grows with every session. Block the apps that eat your day. No account, no tracking, free.

## Description (4,000 max)

```
NoFeed keeps the apps that eat your day behind a door. Choose what to block, start a session, and get back to the work, study or rest you meant to do.

BLOCK WHAT PULLS AT YOU
• Block every app at once, or pick the apps, categories and websites that take your time.
• Four ready-made profiles, Work, Study, Gym and Sleep, or make your own.
• Open a blocked app and you meet a calm block screen, not a lecture. One tap takes you back to focus.
• It holds: blocking keeps working even if you close NoFeed or force-quit it.

MAKE IT STICK
• Strict mode: ending early takes a one-minute hold, so a passing impulse isn't enough.
• Locked sessions: while one runs, no app can be deleted, NoFeed included.
• Mindful pause: a blocked app can ask you to wait ten seconds instead of shutting you out.
• Daily limits: give an app a daily allowance. Once it's used up, it stays locked until midnight.
• Unlock window, off unless you turn it on: when you really need your phone, open everything for 15, 30 or 60 minutes, and it locks again by itself.

LET IT RUN ITSELF
• Schedules block your mornings, evenings or working hours automatically.
• Places: arriving somewhere you saved, like the office or the library, blocks a profile's apps.
• Link an iOS Focus such as Work, so turning it on blocks a profile too.
• Start a session with Siri or Shortcuts.

WATCH IT GROW
• Moon Garden: every day you focus grows a plant, and five sessions in a day bring it into flower.
• A focus score, a weekly challenge sized from your own weeks, goals and streaks.
• After each session, say how it felt: Focused, Distracted or Interrupted. NoFeed shows you what works.
• A weekly recap, and cards to share your garden and your sessions.

EVERYWHERE YOU LOOK
• Apple Watch: start, follow and end a session from your wrist, with a complication for your watch face.
• Home Screen and Lock Screen widgets, plus a Live Activity in the Dynamic Island.
• Focus with a friend over SharePlay, or send a link so you finish together.

PRIVATE BY DESIGN
• No account. No tracking. No ads.
• Your data stays on your iPhone. Optional iCloud sync keeps sessions, profiles and schedules on your own devices.
• Which apps you block stays inside Apple's Screen Time. NoFeed never sees it.
• Free. No subscription.

In English, Spanish, French, German, Japanese and Brazilian Portuguese.

NoFeed blocks apps with Apple's Screen Time, so it asks for that permission once. Requires iOS 17 or later.
```

## Keywords (100 max; comma-separated, no spaces)

```
blocker,focus,screen,time,detox,social,media,distraction,pomodoro,study,limit,habit,doomscroll,work
```

99 characters, 14 words. Single words because Apple combines them across the
field ("screen" + "time", "social" + "media", "app" + "blocker"). Left out on
purpose: "NoFeed" and anything already in the subtitle (indexed anyway), "app"
(ignored), plurals (matched automatically), and other companies' app names
(Apple rejects trademarks in keywords). If the subtitle already says "focus"
or "blocker", swap that word for `timer` or `deep`.
