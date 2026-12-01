# Test: phase 8 (focus with a friend)

SharePlay needs **two iPhones** (yours and a friend's, both with this build
from TestFlight) and, for the in-call path, a FaceTime call between them. The
first device build may ask Xcode to add the **Group Activities** capability to
the App ID: allow it.

## The sheet

1. Start a session. **Expect** a two-people button at the top right of the
   session screen (not during a break, not while held). Tap it.
   **Expect** "Focus with a friend", the end time, **Invite with SharePlay**,
   **Send an invite link**, and the line about what is shared.

## SharePlay over Messages

2. Tap **Invite with SharePlay**, pick your friend in Messages, send.
   On the friend's phone, tap the invitation and join.
   **Expect** the friend's NoFeed to start a session ending at your end time
   (to the minute), on their active profile.
3. **Expect** under "Stay with it." on both phones: "Your friend is focusing
   too" (or "Waiting for your friend" for the few seconds before).
4. Friend ends early (hold to end). **Expect** "Your friend ended early" on
   yours. Let yours finish: **expect** "Your friend finished" on theirs if
   they started another, or nothing if they have left.
5. Open the sheet again: **expect** "Connected on SharePlay" and **Leave
   SharePlay**. Leave: **expect** "Your friend left" on the other phone.

## In a FaceTime call

6. In a FaceTime call with the friend, open the sheet. **Expect** **Start
   SharePlay** instead of the invite button. Tap it; steps 2–5 again.

## Invite link

7. Tap **Send an invite link** and send it to yourself or a friend. Open it.
   **Expect** a page: "A friend is focusing until …" with **Open in NoFeed**.
   NoFeed opens and starts a session ending at the same time.
8. Open the same link after the session has ended. **Expect** "This session
   ended at …" and no Open button.
9. Open a link while a session is already running. **Expect** nothing to
   change: your own session is never replaced.

## What is sent

10. Nothing is sent before step 2 or 7. Without SharePlay, nothing ever comes
    back from the friend.
