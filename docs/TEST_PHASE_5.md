# Test: phase 5 (locked sessions)

Run on a real iPhone with Screen Time access granted. The Simulator can show
the screens but cannot block apps or stop them being deleted.

Setup: Settings › Focus profiles › Work › Edit. Turn on **Hold me to it**.
**Expect** a new row, **Lock it**, under it. Turn it on and Save. The Profiles
list should read "… · locked" under Work.

Use a 15-minute session for steps 1–6, so the system takes part as it would
in real use.

## Starting

1. On Focus, pick Work and tap **Begin focus**.
   **Expect** "Lock this session?" with the end time. **Cancel** starts
   nothing; **Lock it** starts the session.
2. **Expect** the session screen to say "Locked. Stay with it.", with no pause
   button and no "Hold to end early". At the bottom: **Emergency exit — hold
   for five minutes**.

## Nothing gets you out

3. Go to the Home Screen and long-press any app (NoFeed too) › Remove App.
   **Expect** iOS to refuse: deleting is not allowed while the session runs.
4. Open a blocked app. **Expect** a one-button block screen (no unlock, no
   pause), even if Settings › Unlock window is on.
5. Force-quit NoFeed from the app switcher and open it again.
   **Expect** the session still running and still locked.

## The end lets go

6. Let the session finish, then try deleting an app again (cancel before it
   is actually removed). **Expect** iOS to offer deletion as normal.
7. Start another locked session, force-quit NoFeed, and leave it closed past
   the end time (give it two minutes more). Without opening NoFeed, try
   deleting an app. **Expect** deletion allowed: the system released the lock
   with the app closed.

## The emergency exit

8. Start a locked session and hold **Emergency exit** for five minutes. Lifting
   the finger early starts the hold over.
   **Expect** the session to end as "ended early", and deleting apps allowed.
9. Start another locked session the same week.
   **Expect** no exit control, and "This week's emergency exit is used; the
   next one comes on …" naming the first day of next week.

## Only where it was asked for

10. Start a **Study** session (not locked). **Expect** no alert, the usual
    hold to end, and apps can be deleted.
11. A schedule that runs with Work starts a session on its own.
    **Expect** it **not** to be locked: locks apply to sessions you start
    yourself (Focus tab, widget, Siri, Control Center).
