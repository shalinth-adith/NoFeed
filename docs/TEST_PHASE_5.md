# Test: phase 5 (locked sessions)

Run on a real iPhone with Screen Time access granted. The Simulator can show
the screens but cannot block apps or stop them being deleted.

Setup: Settings › Focus profiles › Work › Edit. Turn on **Hold me to it**.
**Expect** a new row, **Lock it**, under it. Turn it on and Save. The Profiles
list should read "… · locked" under Work.

Use a 15-minute session for these steps, so the system takes part as it would
in real use.

## Starting

1. On Focus, pick Work and tap **Begin focus**.
   **Expect** "Lock this session?" with the end time. **Cancel** starts
   nothing; **Lock it** starts the session.
2. **Expect** the session screen to say "Locked. Stay with it.", no pause
   button, and **Hold for a minute to end early** at the bottom.

## No app can be deleted

3. Go to the Home Screen and long-press any app (NoFeed too) › Remove App.
   **Expect** iOS to refuse: deleting is not allowed while the session runs.
4. Open a blocked app. **Expect** a one-button block screen (no unlock, no
   pause), even if Settings › Unlock window is on.
5. Force-quit NoFeed from the app switcher and open it again.
   **Expect** the session still running and still locked.

## Ending early

6. Hold **Hold for a minute to end early** for the full minute.
   **Expect** the session to end as "ended early", and deleting apps allowed
   again straight away (cancel before anything is actually removed).

## The end lets go

7. Start another locked session and let it finish. **Expect** deleting
   allowed again.
8. Start another locked session, force-quit NoFeed, and leave it closed past
   the end time (give it two minutes more). Without opening NoFeed, try
   deleting an app. **Expect** deletion allowed: the system released the lock
   with the app closed.

## Only where it was asked for

9. Start a **Study** session (not locked). **Expect** no alert, the usual
   three-second hold to end, and apps can be deleted.
10. A schedule that runs with Work starts a session on its own.
    **Expect** it **not** to be locked: locks apply to sessions you start
    yourself (Focus tab, widget, Siri, Control Center).
