# Test: phase 10 (Apple Watch)

Needs an iPhone with this build and a paired Apple Watch (watchOS 10 or
later). The Watch app installs with the iPhone app: if it does not appear,
open the Watch app on the iPhone › My Watch › NoFeed › Install.

The first device build may ask Xcode to register the Watch app's bundle id
(`me.adithyan.shalinth.Zenly.watchkitapp`). Allow it.

## Connecting

1. Open NoFeed on the Watch before ever opening it on the iPhone (fresh
   install). **Expect** "Open NoFeed on your iPhone once to connect."
2. Open NoFeed on the iPhone. **Expect** the Watch to list your profiles with
   their colours and lengths.

## Starting

3. On the Watch, tap **Work**. **Expect** a Work session to start on the
   iPhone (shields on) and the Watch to show "FOCUSING · WORK" counting down
   from the same time as the iPhone.
4. Lock the iPhone and put it away, then start from the Watch again after
   ending (step 6). **Expect** it to start without unlocking the iPhone.

## Ending

5. Tap the **Hold to end** ring briefly. **Expect** the ring to fill and empty
   again; nothing ends.
6. Hold it for three seconds. **Expect** the session to end on the iPhone
   ("You made a start.") and the Watch to return to the profile list.
7. For a strict or locked profile, **expect** "Hold 1 min to end", and only
   a full minute's hold to end it.

## Following the iPhone

8. Start a session on the iPhone. Raise the Watch: **expect** the countdown.
9. Pause on the iPhone. **Expect** "HELD · WORK" and "Held on your iPhone".
10. Let a session finish with a break. **Expect** "BREAK" and its countdown.

## Out of reach

11. Turn the iPhone's Bluetooth off and tap a profile on the Watch.
    **Expect** "Open NoFeed on your iPhone, then try again." or "Couldn't
    reach your iPhone." and nothing started.
