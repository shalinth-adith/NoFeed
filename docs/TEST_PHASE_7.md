# Test: phase 7 (location triggers)

Run on a real iPhone with Screen Time access granted, ideally with a real
place to walk to (office, gym, a café). Location never asked for before step 1
is part of what is being tested.

## Opt-in

1. Before saving any place, check iOS Settings › NoFeed.
   **Expect** no Location row: NoFeed has never asked.
2. Schedule tab › **Places**. **Expect** a short explanation and **Save where
   you are now**. Tap it.
   **Expect** the location prompt (While Using), then the Always prompt.
   Choose **Change to Always Allow**.
3. **Expect** the editor: "Here, within 150 m", a radius choice (100 / 150 /
   250 / 400 m) and a profile choice. Name it, pick **Work**, **Save place**.
   The list shows "Work · 150 m".

## Arriving and leaving

4. Save a place where you are now. Within a minute or two,
   **Expect** Work's apps blocked (iOS reports you are already inside), and the
   row reading "Work · Blocking now". No session runs in NoFeed.
5. Walk (or drive) well outside the radius, 300 m or more.
   **Expect** the block to lift within a few minutes.
6. Force-quit NoFeed and come back to the place.
   **Expect** the block to start on arrival without opening NoFeed.

## Not now, and off

7a. On arriving, **expect** a notification: "Work is on. You're at Office. Its
    apps are blocked until you leave." Long-press it and tap **Not this
    time**. **Expect** the block to lift without opening NoFeed, and the row
    to read "Off until you leave". Leave and come back: **expect** it to block
    again as usual.
7b. Same from the app: while it reads "Blocking now", tap **Not this time**
    on the row.
7c. Turn **Use places** off. **Expect** every place's block to lift at once,
    the rows dimmed, and nothing to happen on arriving anywhere. Turn it back
    on while at a place: **expect** the block to start again within a minute.

## Alongside everything else

7. At the place, start a **Study** session and end it early.
   **Expect** Work's apps still blocked: you are still there.
8. Turn the place's switch off while there. **Expect** the block to lift at
   once. Turn it back on: it starts again when iOS next reports you are inside.

## Permission off

9. iOS Settings › NoFeed › Location › **While Using**.
   **Expect** a line on the Places screen asking for Always, with a button to
   Settings. Set **Never**: **expect** it to say location is off.

## Editing

10. Change a place's radius or profile. **Expect** the change to apply from
    the next arrival. Delete a place while blocking: **expect** the block to
    lift.

## The twelve-hour cap

11. Stay at a place over twelve hours (home overnight is the easy way).
    **Expect** the block to have lifted at twelve hours even though you never
    left.
