# Test: phase 9 (iCloud sync)

Needs **two devices signed in to the same Apple ID** (two iPhones, or an
iPhone and an iPad), both with this build.

## Before testing: one-time setup (you)

- **iCloud container.** The first device build with automatic signing
  registers `iCloud.me.adithyan.shalinth.Zenly` and adds iCloud + Push
  Notifications to the App ID. Confirm it in the developer portal under
  Identifiers › the app › iCloud.
- **Deploy the schema before TestFlight.** Debug builds from Xcode sync
  through CloudKit's *development* environment and create the record types
  there on first sync. TestFlight and App Store builds use *production*, which
  stays empty until you deploy: CloudKit Console › the container › Schema ›
  **Deploy Schema Changes…** › to Production. Do this after step 3 below has
  synced once from an Xcode build, so every record type exists. Without it,
  sync fails silently for testers.

## Turning it on

1. Settings › iCloud › **Sync with iCloud** on. **Expect** "Starts the next
   time you open NoFeed." Force-quit and reopen. **Expect** "On." or
   "Synced just now." under the switch.
2. Do the same on the second device.

## What syncs

3. Finish a session on device A. Within a minute or two (open NoFeed on B),
   **expect** it in B's Insights and history.
4. Create a profile "Reading" on A with **Block everything** off and two apps
   chosen. **Expect** "Reading" on B, reading "… · blocks nothing yet": the
   chosen apps do not travel. Choose apps on B; **expect** A's choice to be
   unchanged.
5. **Expect** one each of Work, Study, Gym and Sleep on both devices, not two:
   the defaults each device made are merged by name.
6. Create a schedule on A for a few minutes from now. **Expect** it on B, and
   **expect** it to start on B at that time without editing it there.

## Turning it off

7. Turn sync off on B and reopen. **Expect** "Stops the next time…" then
   nothing under the switch, all of B's data still there, and new sessions on
   A no longer arriving on B.

## No account

8. On a device signed out of iCloud, turn sync on and reopen. **Expect**
   "Sign in to iCloud in the Settings app to sync." and the app working as
   before.
