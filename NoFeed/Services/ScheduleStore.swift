//
//  ScheduleStore.swift
//  NoFeed
//
//  Owns recurring FocusSchedules (Core Data) and keeps their DeviceActivity
//  monitoring in sync. Each enabled schedule registers one daily monitoring
//  window; the extension applies shields only on the schedule's weekdays.
//

import Foundation
import CoreData
import DeviceActivity
import FamilyControls
import Observation

struct ScheduleDraft {
    var title = ""
    var startHour = 9
    var startMinute = 0
    var endHour = 17
    var endMinute = 0
    var weekdays: Set<Int> = [2, 3, 4, 5, 6] // Mon–Fri (1=Sun…7=Sat)
    var isStrict = false
    var blockAllApps = true
    var block = FamilyActivitySelection()
    var allow = FamilyActivitySelection()
    /// Optional profile this schedule is tied to — supplies the accent color and
    /// session name when the window auto-starts an in-app session.
    var profileName = ""
}

@Observable
@MainActor
final class ScheduleStore {
    private(set) var schedules: [FocusSchedule] = []

    private let context: NSManagedObjectContext
    private let center = ScheduleCenter.shared
    private let blocking = BlockingService()

    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.context = context
        fetch()
        reactivateAll()
        // ProfileStore renames schedules' profile names in the shared context;
        // refetch so the list shows the new name.
        NotificationCenter.default.addObserver(forName: .noFeedProfileRenamed, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fetch() }
        }
        // iCloud sync: a schedule made or changed on another device has to be
        // handed to this device's DeviceActivity too, or it would show here and
        // never run. Batched, since an import arrives as a burst.
        if CloudSync.isActiveThisLaunch {
            NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil,
                                                   queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.remoteChanged() }
            }
        }
    }

    private var remoteChangeTask: Task<Void, Never>?

    private func remoteChanged() {
        remoteChangeTask?.cancel()
        remoteChangeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            print("[NoFeed] ScheduleStore: synced changes arrived; re-arming")
            self.fetch()
            self.reactivateAll()
        }
    }

    func fetch() {
        let request = FocusSchedule.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \FocusSchedule.startHour, ascending: true)]
        schedules = (try? context.fetch(request)) ?? []
    }

    func draft(from schedule: FocusSchedule) -> ScheduleDraft {
        ScheduleDraft(
            title: schedule.title ?? "",
            startHour: Int(schedule.startHour),
            startMinute: Int(schedule.startMinute),
            endHour: Int(schedule.endHour),
            endMinute: Int(schedule.endMinute),
            weekdays: Self.weekdays(from: schedule.weekdaysMask),
            isStrict: schedule.isStrict,
            blockAllApps: schedule.blockAllApps,
            block: schedule.blockSelection,
            allow: schedule.allowSelection,
            profileName: schedule.profileName ?? ""
        )
    }

    @discardableResult
    func create(from draft: ScheduleDraft) -> FocusSchedule {
        let schedule = FocusSchedule(context: context)
        schedule.id = UUID()
        schedule.isEnabled = true
        apply(draft, to: schedule)
        save()
        fetch()
        startMonitoring(schedule)
        return schedule
    }

    func update(_ schedule: FocusSchedule, with draft: ScheduleDraft) {
        stopMonitoring(schedule)
        apply(draft, to: schedule)
        save()
        fetch()
        if schedule.isEnabled { startMonitoring(schedule) }
    }

    func delete(_ schedule: FocusSchedule) {
        stopMonitoring(schedule)
        if let id = schedule.id { DeviceSelections.remove(id) }
        context.delete(schedule)
        save()
        fetch()
    }

    func setEnabled(_ schedule: FocusSchedule, _ enabled: Bool) {
        schedule.isEnabled = enabled
        save() // the row observes the schedule (@ObservedObject) and updates in place;
               // no fetch() here — re-fetching mid-tap rebuilds the list and reverts the toggle.
        if enabled { startMonitoring(schedule) } else { stopMonitoring(schedule) }
    }

    /// Re-register monitoring for every enabled schedule. Call after Screen Time
    /// access is granted — the initial `startMonitoring` is a silent no-op while
    /// unauthorized, so schedules created before consent must be re-armed.
    func rearmEnabled() {
        reactivateAll()
    }

    /// Carry every schedule pointing at `oldName` over to `newName`.
    ///
    /// A schedule references its profile by name, not by object, so renaming a
    /// profile without this leaves its schedules aimed at a profile that no
    /// longer exists — they stay in the list and simply stop starting anything.
    /// Called from the profile editors, which are the only places a name changes.
    func renameProfile(from oldName: String, to newName: String) {
        guard oldName != newName, !oldName.isEmpty, !newName.isEmpty else { return }
        let affected = schedules.filter { ($0.profileName ?? "") == oldName }
        guard !affected.isEmpty else { return }

        for schedule in affected {
            schedule.profileName = newName
            // A title that was just the old profile name follows it too, so the
            // list doesn't keep announcing a profile nobody can find.
            if (schedule.title ?? "") == oldName { schedule.title = newName }
        }
        save()
        fetch()
    }

    func weekdaySummary(_ schedule: FocusSchedule) -> String {
        Self.summary(for: Self.weekdays(from: schedule.weekdaysMask))
    }

    /// How a schedule is named everywhere it appears — the list, the clash
    /// notice, the delete prompt, the start notification.
    ///
    /// The comp writes both halves ("Work · Deep focus"), because the profile
    /// says what gets blocked and the title says what it's for. A schedule with
    /// no title of its own is simply its profile; one whose title repeats its
    /// profile is written once, not twice.
    static func displayName(for schedule: FocusSchedule) -> String {
        let profile = schedule.profileName ?? ""
        let title = schedule.title ?? ""
        if profile.caseInsensitiveCompare(title) == .orderedSame && !profile.isEmpty {
            return profile
        }
        switch (profile.isEmpty, title.isEmpty) {
        case (false, false): return "\(profile) · \(title)"
        case (false, true):  return profile
        case (true, false):  return title
        case (true, true):   return String(localized: "Focus block")
        }
    }

    // MARK: - Glanceable status

    /// Live state of a schedule relative to `now`, for the Schedule cards.
    enum ScheduleStatus {
        case off                    // disabled
        case active(endsAt: Date)   // running right now
        case upcoming(at: Date)     // next start time
        case idle                   // enabled but no upcoming run found
    }

    func status(for schedule: FocusSchedule, now: Date = Date()) -> ScheduleStatus {
        guard schedule.isEnabled else { return .off }
        let days = Self.weekdays(from: schedule.weekdaysMask)
        guard !days.isEmpty else { return .idle }

        let cal = Calendar.current
        let sH = Int(schedule.startHour), sM = Int(schedule.startMinute)
        let eH = Int(schedule.endHour), eM = Int(schedule.endMinute)

        func date(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Date? {
            guard let base = cal.date(byAdding: .day, value: dayOffset, to: now) else { return nil }
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: base)
        }

        // Active right now? Handles windows that wrap past midnight (end ≤ start),
        // e.g. 22:00 → 06:00, whose post-midnight tail belongs to the PREVIOUS
        // day's weekday selection.
        let today = cal.component(.weekday, from: now)
        let overnight = (eH * 60 + eM) <= (sH * 60 + sM)
        if overnight {
            // Evening portion: started today, ends tomorrow.
            if days.contains(today),
               let start = date(0, sH, sM), let end = date(1, eH, eM),
               now >= start, now < end {
                return .active(endsAt: end)
            }
            // Early-morning portion: started yesterday, ends today.
            let yesterday = today == 1 ? 7 : today - 1
            if days.contains(yesterday),
               let start = date(-1, sH, sM), let end = date(0, eH, eM),
               now >= start, now < end {
                return .active(endsAt: end)
            }
        } else if days.contains(today),
                  let start = date(0, sH, sM), let end = date(0, eH, eM),
                  now >= start, now < end {
            return .active(endsAt: end)
        }

        // Next start within the coming week.
        for offset in 0...7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: now) else { continue }
            let wd = cal.component(.weekday, from: day)
            guard days.contains(wd), let start = date(offset, sH, sM), start > now else { continue }
            return .upcoming(at: start)
        }
        return .idle
    }

    // MARK: - Auto-start queries

    /// The first enabled schedule whose focus window is active right now — the
    /// candidate to auto-start an in-app session for.
    func activeNow(_ now: Date = Date()) -> FocusSchedule? {
        schedules.first { schedule in
            if case .active = status(for: schedule, now: now) { return true }
            return false
        }
    }

    /// The enabled schedule whose window opens within `seconds` from now (the
    /// last-minute countdown target), plus its start Date — nil if none imminent.
    func startingSoon(_ now: Date = Date(), within seconds: TimeInterval = 60) -> (FocusSchedule, Date)? {
        for schedule in schedules where schedule.isEnabled {
            if case .upcoming(let at) = status(for: schedule, now: now) {
                let delta = at.timeIntervalSince(now)
                if delta > 0, delta <= seconds { return (schedule, at) }
            }
        }
        return nil
    }

    /// Whole minutes left until the active window closes (≥1), so an auto-started
    /// session runs for exactly the remaining window.
    func remainingMinutes(for schedule: FocusSchedule, now: Date = Date()) -> Int {
        guard case .active(let endsAt) = status(for: schedule, now: now) else { return 0 }
        return max(1, Int(endsAt.timeIntervalSince(now) / 60))
    }

    /// "8h" / "1h30" / "45m" length of the window.
    func durationText(for schedule: FocusSchedule) -> String {
        let raw = (Int(schedule.endHour) * 60 + Int(schedule.endMinute))
            - (Int(schedule.startHour) * 60 + Int(schedule.startMinute))
        let mins = raw > 0 ? raw : raw + 24 * 60
        return FocusTime.text(mins)
    }

    /// What the schedule blocks, for the card subtitle.
    func blockingSummary(for schedule: FocusSchedule) -> String {
        if schedule.blockAllApps { return String(localized: "Blocks all apps") }
        let sel = schedule.blockSelection
        let n = sel.applicationTokens.count + sel.categoryTokens.count + sel.webDomainTokens.count
        return n == 0 ? String(localized: "Nothing blocked") : String(localized: "\(n) apps blocked")
    }

    // MARK: - Conflict detection (Quiet spec, screen 18)

    /// An existing schedule whose window collides with the one being edited.
    struct ScheduleConflict: Identifiable {
        let schedule: FocusSchedule
        /// Weekdays of the *draft* that collide (1 = Sun … 7 = Sat).
        let days: Set<Int>
        /// Minute-of-day the existing schedule frees up — the "start at" repair.
        let existingEndMinutes: Int

        var id: NSManagedObjectID { schedule.objectID }
    }

    /// Two focus windows can't hold the same hour. Compare on a minutes-of-week
    /// line rather than per-day, so a window that runs past midnight is caught
    /// against the next morning's window (and Saturday night against Sunday).
    func conflicts(for draft: ScheduleDraft, excluding schedule: FocusSchedule?) -> [ScheduleConflict] {
        let draftStart = draft.startHour * 60 + draft.startMinute
        let draftEnd = draft.endHour * 60 + draft.endMinute
        // A window with the same start and end has its own error and its own
        // message; reading it as a 24-hour block here would make it collide
        // with everything.
        guard draftStart != draftEnd, !draft.weekdays.isEmpty else { return [] }
        let draftDuration = Self.duration(startMinutes: draftStart, endMinutes: draftEnd)

        var found: [ScheduleConflict] = []
        for other in schedules where other.objectID != schedule?.objectID && other.isEnabled {
            let otherDays = Self.weekdays(from: other.weekdaysMask)
            let otherStart = Int(other.startHour) * 60 + Int(other.startMinute)
            let otherEnd = Int(other.endHour) * 60 + Int(other.endMinute)
            guard otherStart != otherEnd, !otherDays.isEmpty else { continue }
            let otherDuration = Self.duration(startMinutes: otherStart, endMinutes: otherEnd)

            let otherWindows = Self.weekWindows(days: otherDays,
                                                startMinutes: otherStart,
                                                duration: otherDuration)
            var collidingDays: Set<Int> = []
            for day in draft.weekdays {
                let mine = Self.weekWindows(days: [day],
                                            startMinutes: draftStart,
                                            duration: draftDuration)[0]
                if otherWindows.contains(where: { Self.overlap(mine, $0) }) {
                    collidingDays.insert(day)
                }
            }
            if !collidingDays.isEmpty {
                found.append(ScheduleConflict(schedule: other,
                                              days: collidingDays,
                                              existingEndMinutes: otherEnd))
            }
        }
        return found
    }

    /// Window length in minutes. A window that ends at or before it starts is
    /// read as overnight and runs into the next day; equal start and end is
    /// zero, which the editor rejects.
    static func duration(startMinutes: Int, endMinutes: Int) -> Int {
        let raw = endMinutes - startMinutes
        return raw > 0 ? raw : raw + 24 * 60
    }

    private static func weekWindows(days: Set<Int>,
                                    startMinutes: Int,
                                    duration: Int) -> [(start: Int, end: Int)] {
        days.sorted().map { day in
            let start = (day - 1) * 24 * 60 + startMinutes
            return (start: start, end: start + duration)
        }
    }

    /// Half-open overlap on a circular week, so a window running past Saturday
    /// midnight is tested against Sunday morning too.
    private static func overlap(_ a: (start: Int, end: Int), _ b: (start: Int, end: Int)) -> Bool {
        let week = 7 * 24 * 60
        return [-week, 0, week].contains { shift in
            a.start < b.end + shift && b.start + shift < a.end
        }
    }

    // MARK: - Weekday helpers

    static func mask(from weekdays: Set<Int>) -> Int16 {
        var mask = 0
        for day in weekdays { mask |= (1 << day) }
        return Int16(mask)
    }

    static func weekdays(from mask: Int16) -> Set<Int> {
        Set((1...7).filter { (Int(mask) & (1 << $0)) != 0 })
    }

    static func summary(for weekdays: Set<Int>) -> String {
        if weekdays == [2, 3, 4, 5, 6] { return String(localized: "Weekdays") }
        if weekdays == [1, 7] { return String(localized: "Weekends") }
        if weekdays.count == 7 { return String(localized: "Every day") }
        let symbols = ["", String(localized: "Sun"), String(localized: "Mon"), String(localized: "Tue"), String(localized: "Wed"), String(localized: "Thu"), String(localized: "Fri"), String(localized: "Sat")]
        return weekdays.sorted().map { symbols[$0] }.joined(separator: " ")
    }

    /// A whole sentence per case, so no language has to lowercase a label
    /// to fit it into "Repeats …" (German capitalises nouns; "mo." is wrong).
    static func repeatSentence(for weekdays: Set<Int>) -> String {
        if weekdays == [2, 3, 4, 5, 6] { return String(localized: "Repeats on weekdays.") }
        if weekdays == [1, 7] { return String(localized: "Repeats on weekends.") }
        if weekdays.count == 7 { return String(localized: "Repeats every day.") }
        return String(localized: "Repeats on \(summary(for: weekdays)).",
                      comment: "The argument is a list of short weekday names, like “Mon Wed Fri”.")
    }

    // MARK: - Private

    private func apply(_ draft: ScheduleDraft, to schedule: FocusSchedule) {
        schedule.title = draft.title
        schedule.startHour = Int16(draft.startHour)
        schedule.startMinute = Int16(draft.startMinute)
        schedule.endHour = Int16(draft.endHour)
        schedule.endMinute = Int16(draft.endMinute)
        schedule.weekdaysMask = Self.mask(from: draft.weekdays)
        schedule.isStrict = draft.isStrict
        schedule.blockAllApps = draft.blockAllApps
        schedule.blockSelection = draft.block
        schedule.allowSelection = draft.allow
        schedule.profileName = draft.profileName.isEmpty ? nil : draft.profileName
    }

    private static let activityPrefix = "zenly.schedule."

    private func activityName(_ schedule: FocusSchedule) -> DeviceActivityName {
        DeviceActivityName(Self.activityPrefix + (schedule.id?.uuidString ?? UUID().uuidString))
    }

    private func startMonitoring(_ schedule: FocusSchedule) {
        var start = DateComponents()
        start.hour = Int(schedule.startHour)
        start.minute = Int(schedule.startMinute)
        var end = DateComponents()
        end.hour = Int(schedule.endHour)
        end.minute = Int(schedule.endMinute)

        center.startRecurring(
            activity: activityName(schedule),
            block: schedule.blockSelection,
            allow: schedule.allowSelection,
            blockAll: schedule.blockAllApps,
            start: start,
            end: end,
            weekdaysMask: Int(schedule.weekdaysMask),
            // Carries the schedule's own strict flag across the process boundary
            // so the block screen can honour it before the app has ever been
            // opened during the window. Without this a strict schedule read as
            // non-strict to the shield and was offered the unlock pass.
            isStrict: schedule.isStrict,
            // A schedule pauses rather than blocks when the profile it runs
            // with does. Read live at every arm, so toggling the profile's
            // setting reaches its schedules on the next `rearmEnabled()`.
            isMindful: MindfulPause.isOn(forProfile: schedule.profileName)
        )

        // If the window is already open right now, apply the shields immediately.
        // iOS only fires the extension's intervalDidStart at the start boundary and
        // won't do so retroactively for an in-progress interval — so arming a
        // currently-active schedule (or relaunching mid-window) would otherwise not
        // block until tomorrow. This closes that gap. Reconcile (not startBlocking)
        // so composing with any OTHER already-active schedule instead of clobbering
        // it — the store entry was just written by center.startRecurring above.
        if case .active = status(for: schedule) {
            blocking.reconcile()
        }

        // Same name the list shows — a schedule with no title of its own is
        // still "Work", not a generic "Focus block", in its notifications.
        let displayTitle = Self.displayName(for: schedule)

        // A heads-up notification 15 min before the block (independent of Screen
        // Time access — only needs notification permission).
        NotificationService.shared.scheduleStartReminders(
            scheduleID: schedule.id ?? UUID(),
            title: displayTitle,
            startHour: Int(schedule.startHour),
            startMinute: Int(schedule.startMinute),
            weekdays: Self.weekdays(from: schedule.weekdaysMask)
        )

        // A notification AT the start time. iOS can't auto-launch the app from the
        // background, so this is the user's one tap into the running session;
        // opening the app triggers ScheduleAutoStart, which begins the session.
        NotificationService.shared.scheduleStartAlerts(
            scheduleID: schedule.id ?? UUID(),
            title: displayTitle,
            startHour: Int(schedule.startHour),
            startMinute: Int(schedule.startMinute),
            weekdays: Self.weekdays(from: schedule.weekdaysMask)
        )
    }

    private func stopMonitoring(_ schedule: FocusSchedule) {
        center.stop(activityName(schedule))
        // center.stop removed this schedule's shield entry; reconcile so that if
        // its window was active RIGHT NOW, the shields lift immediately (iOS does
        // not fire intervalDidEnd when monitoring is stopped) — or recompose if
        // another schedule still overlaps. Fixes apps staying blocked after a
        // disable/delete mid-window.
        blocking.reconcile()
        if let id = schedule.id {
            NotificationService.shared.cancelStartReminders(scheduleID: id)
            NotificationService.shared.cancelStartAlerts(scheduleID: id)
        }
    }

    private func reactivateAll() {
        for schedule in schedules where schedule.isEnabled {
            startMonitoring(schedule)
        }
        stopOrphanedSchedules()
    }

    /// Stop every schedule monitor that no enabled schedule owns any more.
    ///
    /// `reactivateAll` only ever STARTS monitors. A schedule deleted or turned
    /// off on another iCloud device arrives here as a row that is simply gone
    /// or disabled, so its DeviceActivity monitor, its shield entry and its
    /// start notifications stayed behind. The monitor went on blocking every
    /// day, with no row left in the app to turn it off.
    ///
    /// Skipped when the store failed to open: the in-memory fallback holds no
    /// schedules at all, and sweeping against it would stop every real one.
    private func stopOrphanedSchedules() {
        if case .unavailable = StoreHealth.shared.problem { return }
        let owned = Set(schedules.filter(\.isEnabled).map { activityName($0).rawValue })
        let orphans = center.knownActivities(withPrefix: Self.activityPrefix).subtracting(owned)
        guard !orphans.isEmpty else { return }
        for name in orphans {
            print("[NoFeed] ScheduleStore: stopping orphaned \(name)")
            center.stop(DeviceActivityName(name))
            if let id = UUID(uuidString: String(name.dropFirst(Self.activityPrefix.count))) {
                NotificationService.shared.cancelStartReminders(scheduleID: id)
                NotificationService.shared.cancelStartAlerts(scheduleID: id)
            }
        }
        // As in `stopMonitoring`: iOS sends no intervalDidEnd for a stopped
        // monitor, so lift (or recompose) the shields now.
        blocking.reconcile()
    }

    private func save() {
        guard context.hasChanges else { return }
        do { try context.save() }
        catch { StoreHealth.shared.saveFailed(error, in: "ScheduleStore") }
    }
}

// MARK: - Auto-start

/// Converts "a schedule's window is active right now" into a real in-app focus
/// session — the same flow as tapping Start Focus. Runs only while the app is in
/// the foreground (iOS forbids self-launch from the background); the start-time
/// notification covers the backgrounded case by prompting the user to open the app.
enum ScheduleAutoStart {
    @MainActor
    static func run(schedules: ScheduleStore,
                    session: FocusSessionController,
                    profiles: ProfileStore) {
        // Don't interrupt a session the user is already in.
        guard session.phase == .idle,
              let schedule = schedules.activeNow(),
              let id = schedule.id,
              !ScheduleAutoStartLog.didStart(id) else { return }

        let minutes = schedules.remainingMinutes(for: schedule)
        guard minutes >= 1 else { return }

        // Mark before starting so a manual "end early" doesn't re-trigger while the
        // window is still open, and so the 30s watcher fires only once per window.
        ScheduleAutoStartLog.markStarted(id)

        let profile = profiles.profiles.first { $0.name == schedule.profileName }
        let name = schedule.title?.isEmpty == false
            ? schedule.title!
            : (schedule.profileName?.isEmpty == false ? schedule.profileName! : String(localized: "Focus block"))

        session.startFocus(
            profileName: name,
            accentHex: profile?.accentHex ?? "1A3FA8",
            focusMinutes: minutes,
            breakMinutes: 0,
            isStrict: schedule.isStrict,
            isMindful: MindfulPause.isOn(forProfile: schedule.profileName),
            blockAll: schedule.blockAllApps,
            allowedWebDomains: [],
            block: schedule.blockSelection,
            allow: schedule.allowSelection
        )
    }
}

/// Shows the last-minute Dynamic Island / Live Activity countdown to a scheduled
/// window's start. Foreground-only (a Live Activity can't be *started* in the
/// background without a push server) — but once started, iOS keeps the timer
/// ticking natively even after the app backgrounds, so it counts down to 0:00 on
/// its own. When the window opens, `ScheduleAutoStart` begins the session, whose
/// Live Activity replaces this one (shared `LiveActivityManager`).
enum ScheduleCountdown {
    @MainActor
    static func run(schedules: ScheduleStore,
                    session: FocusSessionController,
                    profiles: ProfileStore) {
        // Don't compete with a running session's own Live Activity.
        guard session.phase == .idle,
              let (schedule, startsAt) = schedules.startingSoon() else { return }

        let profile = profiles.profiles.first { $0.name == schedule.profileName }
        let name = schedule.title?.isEmpty == false
            ? schedule.title!
            : (schedule.profileName?.isEmpty == false ? schedule.profileName! : String(localized: "Focus block"))

        LiveActivityManager.shared.startUpcoming(
            title: name,
            accentHex: profile?.accentHex ?? "1A3FA8",
            startsAt: Date(),
            endsAt: startsAt
        )
    }
}

/// Per-occurrence guard so a window auto-starts at most once per day. Keyed by
/// schedule id + calendar day in the shared App Group.
/// Whether a schedule already auto-started its session today, so reopening
/// NoFeed inside the window doesn't start it twice.
///
/// One key per schedule, holding the day it last started. It used to be one
/// key per schedule PER DAY, never removed, and the App Group defaults that
/// held them are loaded by every extension, the 6 MB Monitor included.
/// Recording a start sweeps any of those old per-day keys away.
enum ScheduleAutoStartLog {
    static func didStart(_ id: UUID, on date: Date = Date(),
                         defaults: UserDefaults = AppGroup.defaults) -> Bool {
        defaults.string(forKey: key(id)) == day(date)
    }

    static func markStarted(_ id: UUID, on date: Date = Date(),
                            defaults: UserDefaults = AppGroup.defaults) {
        defaults.set(day(date), forKey: key(id))
        pruneLegacyKeys(in: defaults)
    }

    /// Removes the old `autostart.<id>.<yyyy-MM-dd>` keys.
    static func pruneLegacyKeys(in defaults: UserDefaults) {
        for name in defaults.dictionaryRepresentation().keys
        where name.hasPrefix(prefix) && name.split(separator: ".").count == 3 {
            defaults.removeObject(forKey: name)
        }
    }

    private static let prefix = "autostart."

    private static func key(_ id: UUID) -> String { prefix + id.uuidString }

    private static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: date)
    }
}
