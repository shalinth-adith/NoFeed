# Test: phase 4 (Focus mode link)

Run on a real iPhone with Screen Time access granted. The Simulator has no
Focus modes and never draws the block screen.

Setup: iOS Settings › Focus › **Work** (or any Focus) › **Add Filter** (under
Focus Filters) › **NoFeed**. Pick **Profile: Work**, leave **Block its apps**
on, and tap Add. The filter should read "Block Work".

If you set up the NoFeed filter in an earlier build, it typed a profile name.
That field is gone: remove the old filter and add it again.

## On and off

1. **Turn the Work Focus on** from Control Center. Open a blocked app.
   **Expect** the block screen, with no session running in NoFeed.
2. **Turn the Focus off.** Open the same app.
   **Expect** it to open. The block ends with the Focus, within a few seconds.
3. **Open NoFeed while the Focus is on.**
   **Expect** Home to have switched to Work, as before.

## Runs alongside sessions and schedules

4. Turn the Focus on, then start a **Study** session in NoFeed and end it early.
   **Expect** Work's apps still blocked: the Focus is still on.
5. Start a Study session, turn the Focus on, then turn the Focus off.
   **Expect** Study's apps still blocked until the session ends.

## Profile settings carry over

6. Turn on **Pause, don't block** for Work. Turn the Focus on, open a blocked
   app. **Expect** "I still want it" and the ten-second wait from phase 3.
7. Turn on **Hold me to it** for Work. Turn the Focus on.
   **Expect** a one-button block screen.

## Switch only

8. Edit the filter, turn **Block its apps** off. It should read "Switch to
   Work". Turn the Focus on. **Expect** nothing blocked, and Home on Work.
9. With the Focus on and blocking, change the filter to switch-only.
   **Expect** the block to lift.

## The twelve-hour cap

10. Leave a Focus on for more than twelve hours (overnight with Sleep is the
    easy way). **Expect** the block to have lifted at the twelve-hour mark even
    though the Focus is still on. This is what stops a missed "off" from
    leaving apps blocked for good.

## Scheduled Focus

11. Give the Work Focus a schedule (e.g. starting in two minutes) with NoFeed
    closed. **Expect** the block to start with the Focus, without opening
    NoFeed.
