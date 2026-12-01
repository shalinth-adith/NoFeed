# Test: Moon Garden

Runs on the Simulator or a real iPhone. Sessions are what grow it, so a few
short ones help (a 5-minute session counts as much as a long one); Screen
Time is not needed to see the garden.

## The rule

Each day grows one plant. Every finished focus session that day grows it one
step, whatever its length: 1 session a sprout, 2 leaves, 3–4 a bud, 5 or more
a flower whose bloom opens into the eclipse (a lit ring with a dark disc).

## In the app

1. Insights. **Expect** "Moon garden" at the top: a night sky, the eclipse
   moon in the active profile's tone, and a hill. With no finished session
   this week: "Each day grows one plant…", and a glowing seed in the soil.
2. Finish a 5-minute session. **Expect** a sprout in today's patch, in that
   profile's tone. Finish more today: **expect** the same plant to grow
   (leaves at two, a bud at three, the eclipse flower at five), not new
   plants beside it.
3. Hold to end a session early. **Expect** nothing grown, and nothing taken
   away.
4. **Expect** the week laid out in seven patches, first day of the week on
   the left: a day with no session is bare ground, and today's patch holds a
   seed until its first session.
5. Reach for a blocked app during a session and go back. **Expect** a
   firefly next time Insights opens (up to twelve).
6. **Share**: **expect** a dark card, "my garden this week", the session and
   flower counts.
7. **Past gardens**: **expect** last week's garden, if it grew anything, and
   its session count.

## The widget

8. Long-press the Home Screen › + › NoFeed › **Moon garden**. **Expect**
   small, medium and large. The gallery shows a sample week.
9. Add the **small** one. **Expect** today's plant alone: a glowing seed
   before today's first session, then growing a step per session, the
   eclipse flower at five.
   **Expect** it back to a seed after midnight, without opening NoFeed.
10. Add the medium and large ones. **Expect** the week's seven patches, the
    same as Insights, and "N sessions" counting every session this week.
    Finish a session: **expect** today's plant to grow within a minute.
11. Tap the widget. **Expect** NoFeed to open on Insights.
12. On the first day of next week, without opening NoFeed, **expect** the
    widget to show a fresh plot, and last week's garden under Past gardens.

## On the Simulator (no Screen Time)

The Simulator cannot run a real session, so a DEBUG launch argument records
finished 5-minute sessions today and refreshes the widgets the way a real
session does:

    xcrun simctl launch --terminate-running-process booted me.adithyan.shalinth.Zenly NoFeedGrowGardenToday 1

13. Add the small Moon garden widget, then launch with `NoFeedGrowGardenToday 1`
    and go Home, once per session. **Expect** it to grow a step each time and
    open into the eclipse flower at today's fifth session.
14. The midnight change is covered by `MoonGardenTests`
    (`theWidgetRedrawsEachMidnight`, `theSmallWidgetIsASeedAfterMidnight`):
    the Simulator follows the Mac's clock, so it cannot be fast-forwarded.
