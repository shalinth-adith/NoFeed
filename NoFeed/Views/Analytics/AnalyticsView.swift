//
//  AnalyticsView.swift
//  NoFeed
//
//  Insights — the Quiet comp exactly (NoFeed Quiet.dc.html · screens 04 + 05):
//  a HISTORY section (weekly hours numeral, vs-last-week delta, a flat 7-bar
//  chart with today in the tone, recent session rows) and a GOALS section
//  (weekly focus + sessions hairline progress bars, current streak). No cards,
//  no chrome — flat rows separated by hairlines on the quiet surface.
//
//  First run (no sessions yet) shows the comp-05 empty state: a thin circle
//  with a tone dot and a "Begin your first focus" call that jumps to Focus.
//

import SwiftUI

struct AnalyticsView: View {
    @Environment(AnalyticsService.self) private var analytics
    @Environment(ProfileStore.self) private var profiles
    @Environment(ChallengeService.self) private var challenges

    @AppStorage("dailyGoalMinutes", store: AppGroup.defaults) private var dailyGoalMinutes = 120
    @AppStorage("dailySessionsGoal", store: AppGroup.defaults) private var dailySessionsGoal = 3

    @State private var stats: [DayStat] = []
    @State private var recent: [FocusSession] = []
    @State private var previousWeekMinutes = 0
    @State private var weekSessions = 0
    @State private var streak = 0
    @State private var hadPreviousWeek = true
    @State private var showingRecap = false
    @State private var showingWrap = false
    /// Rendered when Insights appears, and only once the challenge is done.
    @State private var challengeCard: SharedChallengeCard?
    @State private var garden: MoonGarden = .empty(weekStart: Date())
    @State private var gardenCard: SharedGardenCard?
    @State private var showingAlbum = false
    /// Completed sessions nobody has said anything about yet; the card asks
    /// about the first and moves on as each is answered.
    @State private var unreflected: [FocusSession] = []
    @State private var pendingReflection: SessionReflection = .none
    @State private var rules: InsightRules = .empty
    @State private var score = FocusScore.compute(minutesPerDay: [], dailyGoalMinutes: 1, started: 0, finished: 0)

    /// The single accent — the active profile's Quiet tone.
    private var tone: Color { ZTheme.tone(forHex: profiles.activeProfile?.accentHex) }

    var body: some View {
        NavigationStack {
            ZStack {
                NoFeedBackground()

                if recent.isEmpty {
                    emptyState
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            title

                            sectionLabel("Moon garden")
                                .padding(.bottom, 14)
                            gardenBlock
                                .padding(.bottom, 34)

                            sectionLabel("History")
                                .padding(.bottom, 14)
                            weeklyHours
                            barChart
                                .padding(.top, 40)
                            distractionRow
                                .padding(.top, 30)
                            hairline(strong: true)
                                .padding(.top, 28)
                            sessionRows
                            if let asking = unreflected.first {
                                hairline()
                                reflectCard(asking)
                            }
                            historyLink
                            hairline()
                            recapLink
                            if WrapSeason.showsOnInsights() {
                                hairline()
                                YearWrapEntry(compact: true) { showingWrap = true }
                            }

                            sectionLabel("This week\u{2019}s challenge")
                                .padding(.top, 34)
                                .padding(.bottom, 14)
                            challengeBlock

                            if !rules.isEmpty {
                                sectionLabel("What works for you")
                                    .padding(.top, 34)
                                    .padding(.bottom, 14)
                                insightLines
                            }

                            if !score.isEmpty {
                                sectionLabel("Focus score")
                                    .padding(.top, 34)
                                    .padding(.bottom, 14)
                                scoreBlock
                            }

                            sectionLabel("Goals")
                                .padding(.top, 34)
                                .padding(.bottom, 18)
                            goalRows
                        }
                        .padding(.horizontal, 28)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear(perform: refresh)
            .sheet(isPresented: $showingRecap) { WeeklyRecapView() }
            .fullScreenCover(isPresented: $showingWrap) { YearWrapView() }
            .sheet(isPresented: $showingAlbum) { GardenAlbumView() }
        }
    }

    // MARK: - Data

    private func refresh() {
        stats = analytics.calendarWeekStats()
        recent = analytics.recentSessions(limit: 5)
        previousWeekMinutes = analytics.previousCalendarWeekMinutes()
        weekSessions = analytics.calendarWeekSessionCount()
        streak = analytics.streak()
        hadPreviousWeek = analytics.hasHistoryBeforeThisWeek()
        unreflected = analytics.unreflectedSessions()
        pendingReflection = .none
        rules = analytics.insightRules()
        score = analytics.focusScore(dailyGoalMinutes: dailyGoalMinutes)
        challenges.refresh()
        garden = GardenKeeper.current(history: analytics.history)
        GardenStore.save(garden)   // fireflies change without a session
        gardenCard = garden.isEmpty ? nil
            : GardenShareCardRenderer.image(for: garden, moonHex: profiles.activeProfile?.accentHex ?? "7C93E8")
                .map(SharedGardenCard.init)
        challengeCard = challenges.isComplete
            ? ChallengeShareCardRenderer.image(for: challenges.challenge,
                                               accentHex: profiles.activeProfile?.accentHex,
                                               doneCount: challenges.completed.count)
                .map(SharedChallengeCard.init)
            : nil
        analytics.updateSnapshot()
    }

    // MARK: - Moon garden

    /// This week's garden, what it is made of, and the way to the album.
    private var gardenBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            MoonGardenView(garden: garden, moonHex: profiles.activeProfile?.accentHex ?? "7C93E8")
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityIdentifier("insights-garden")

            Text(verbatim: gardenCaption)
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ZTheme.Palette.text(0.55))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 18) {
                if let card = gardenCard {
                    ShareLink(item: card,
                              preview: SharePreview(Text("My garden this week"), image: Image(uiImage: card.image))) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(ZTheme.Font.body(14, weight: .medium))
                            .foregroundStyle(tone)
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("insights-garden-share")
                }
                Button {
                    Haptics.light()
                    showingAlbum = true
                } label: {
                    Text("Past gardens")
                        .font(ZTheme.Font.body(14, weight: .medium))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("insights-garden-album")
            }
        }
    }

    private var gardenCaption: String {
        if garden.isEmpty {
            return String(localized: "Each day grows one plant. Every focus session grows it a step, and five in a day open it into an eclipse. A new plot starts each week.")
        }
        let plants = String(localized: "\(garden.sessionCount) focus sessions")
        let flowers = garden.flowerCount > 0 ? " · " + String(localized: "\(garden.flowerCount) in flower") : ""
        let fireflies = garden.fireflies > 0 ? " · " + String(localized: "\(garden.fireflies) fireflies") : ""
        return plants + flowers + fireflies
    }

    // MARK: - This week's challenge

    /// The challenge, how far along it is, and once it is done, its card.
    private var challengeBlock: some View {
        let challenge = challenges.challenge
        let done = challenges.isComplete
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: challenge.title)
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(verbatim: done ? String(localized: "Done") : challenge.progressText(challenges.progress))
                    .font(ZTheme.Font.numeral(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ZTheme.Palette.glassFill)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(tone)
                        .frame(width: challenges.fraction * geo.size.width)
                }
            }
            .frame(height: 3)

            if done, let card = challengeCard {
                ShareLink(item: card,
                          preview: SharePreview(challenge.doneLine, image: Image(uiImage: card.image))) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Share")
                    }
                    .font(ZTheme.Font.body(14, weight: .medium))
                    .foregroundStyle(tone)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("insights-challenge-share")
            } else {
                Text("A new one each week, sized from your last few weeks.")
                    .font(ZTheme.Font.body(13))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insights-challenge")
    }

    // MARK: - What works for you

    /// Up to three plain sentences, each a fact about this person's own
    /// sessions. No chart: the point is that it can be read in one glance.
    private var insightLines: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rules.lines.enumerated()), id: \.offset) { index, line in
                if index > 0 { hairline() }
                Text(line)
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12)
            }
        }
        .accessibilityIdentifier("insights-rules")
    }

    // MARK: - Reflect

    /// "How did Tue · Work, 25 min feel?" with the three chips. Choosing one
    /// saves it and the card asks about the next session, or disappears. Lives
    /// here rather than as a notification follow-up because a session finished
    /// with the phone in a pocket never shows its summary screen.
    private func reflectCard(_ session: FocusSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How did \(reflectSubject(session)) feel?")
                .font(ZTheme.Font.body(15))
                .foregroundStyle(ZTheme.Palette.textPrimary)
            ReflectionChips(selection: $pendingReflection, tone: tone, idPrefix: "insights")
                .onChange(of: pendingReflection) { _, choice in
                    guard choice != .none else { return }
                    analytics.saveReflection(choice, for: session)
                    withAnimation(ZTheme.Motion.smooth) {
                        unreflected.removeAll { $0.objectID == session.objectID }
                        pendingReflection = .none
                    }
                }
        }
        .padding(.vertical, 16)
        .accessibilityIdentifier("insights-reflect-card")
    }

    /// "Tue · Work, 25 min" — enough to place the session, nothing more.
    private func reflectSubject(_ session: FocusSession) -> String {
        let day = dayLabel(session.startedAt)
        let name = session.profileName ?? String(localized: "Focus")
        return String(localized: "\(day) · \(name), \(session.completedMinutes) min")
    }

    private var weekMinutes: Int { stats.reduce(0) { $0 + $1.focusMinutes } }
    private var weekAttempts: Int { stats.reduce(0) { $0 + $1.attempts } }
    private var todayAttempts: Int {
        stats.first { Calendar.current.isDateInToday($0.date) }?.attempts ?? 0
    }
    private var weekHours: Double { Double(weekMinutes) / 60 }
    private var weeklyGoalHours: Double { Double(dailyGoalMinutes * 7) / 60 }
    private var weeklySessionsGoal: Int { dailySessionsGoal * 7 }

    /// "+1 hr 10 min vs last week" / "−25 min vs last week" / "Same as last week".
    private var deltaText: String {
        // Same rule as the recap: a first week has nothing to be compared to,
        // and "+6.9 h vs last week" against a week that never happened is
        // noise (review 2.3, L3).
        guard hadPreviousWeek else { return String(localized: "Your first week") }
        let delta = weekMinutes - previousWeekMinutes
        if abs(delta) < 3 { return String(localized: "Same as last week") }
        let sign = delta > 0 ? "+" : "−"
        return String(localized: "\(sign)\(FocusTime.text(abs(delta))) vs last week")
    }

    // MARK: - Header

    private var title: some View {
        Text("Insights")
            .font(ZTheme.Font.display(24, weight: .semibold))
            .foregroundStyle(ZTheme.Palette.textPrimary)
            .padding(.bottom, 34)
    }

    private func sectionLabel(_ text: LocalizedStringResource) -> some View {
        Text(text)
            .textCase(.uppercase)
            .font(ZTheme.Font.body(11))
            .tracking(1.8)
            .foregroundStyle(ZTheme.Palette.text(0.30))
    }

    // MARK: - History

    private var weeklyHours: some View {
        VStack(alignment: .leading, spacing: 8) {
            // "25 min", "1 hr 25 min", "7 hr": the numbers large, the units
            // small. "0.1 hours" said six minutes in a way nobody reads.
            (FocusTime.styled(weekMinutes, number: ZTheme.Font.numeral(52, weight: .regular),
                               unit: ZTheme.Font.body(18), color: ZTheme.Palette.textPrimary)
             + Text(verbatim: "  ")
             + Text("this week")
                .font(ZTheme.Font.body(16))
                .foregroundColor(ZTheme.Palette.text(0.55)))
                .fixedSize(horizontal: false, vertical: true)
            Text(deltaText)
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ZTheme.Palette.text(0.55))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: FocusTime.text(weekMinutes, width: .wide) + " "
                                 + String(localized: "this week") + ". " + deltaText))
        .accessibilityIdentifier("insights-week-total")
    }

    /// Shield hits this week. The Shield extensions record every attempt to open
    /// a blocked app into the App Group; `weeklyStats()` folds them in per day.
    /// Surfacing the count is what makes TC-6.3 observable — the data already fed
    /// the productivity score but had nowhere to show.
    private var distractionRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(weekAttempts, format: .number)
                .font(ZTheme.Font.numeral(30, weight: .regular))
                .foregroundStyle(ZTheme.Palette.textPrimary)
            Text(weekAttempts == 1
                 ? String(localized: "distraction blocked this week", comment: "Follows a large count of exactly one.")
                 : String(localized: "distractions blocked this week", comment: "Follows a large count other than one."))
                .font(ZTheme.Font.body(14))
                .foregroundStyle(ZTheme.Palette.text(0.55))
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            todayAttempts > 0
                ? String(localized: "\(weekAttempts) distractions blocked this week, \(todayAttempts) today")
                : String(localized: "\(weekAttempts) distractions blocked this week"))
    }

    /// The recap's door inside the app.
    ///
    /// It has to have one. The notification is the reason most people will see a
    /// recap, but a feature reachable *only* from a notification is invisible to
    /// anyone who declined notification permission, turned the recap off, or
    /// simply swiped the banner away — and it is the same screen either way.
    private var recapLink: some View {
        Button {
            Haptics.light()
            showingRecap = true
        } label: {
            HStack {
                Text("Your week in review")
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ZTheme.Palette.text(0.30))
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("insights-weekly-recap")
        .accessibilityHint("Opens this week's recap, with the time you focused and the distractions you turned down")
    }

    /// Push into the full chronological log. Insights shows only the 5 most
    /// recent sessions inline.
    private var historyLink: some View {
        NavigationLink {
            HistoryView()
        } label: {
            HStack {
                Text("See all sessions")
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ZTheme.Palette.text(0.30))
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the full history of past focus sessions")
    }

    /// The comp's flat week chart — plain rounded bars on the raise fill, with
    /// today's bar and today's letter in the tone (the design's one highlight).
    ///
    /// Comp geometry: 120pt tall, bars capped at 100pt, 20pt wide, 6pt radius,
    /// 10pt gap, letter 10pt below.
    private var barChart: some View {
        let maxMinutes = max(1, stats.map(\.focusMinutes).max() ?? 1)
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(stats) { stat in
                let isToday = Calendar.current.isDateInToday(stat.date)
                VStack(spacing: 10) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isToday ? tone : ZTheme.Palette.chartBar)
                        .frame(width: 20,
                               height: stat.focusMinutes == 0
                                   ? 4
                                   : max(8, CGFloat(stat.focusMinutes) / CGFloat(maxMinutes) * 100))
                    Text(String(stat.label.prefix(1)))
                        .font(ZTheme.Font.body(11))
                        .foregroundStyle(isToday ? ZTheme.Palette.textPrimary
                                                 : ZTheme.Palette.text(0.30))
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(isToday
                    ? String(localized: "\(stat.label): \(stat.focusMinutes) minutes, today")
                    : String(localized: "\(stat.label): \(stat.focusMinutes) minutes"))
            }
        }
        .frame(height: 134)
        .animation(ZTheme.Motion.smooth, value: weekMinutes)
    }

    private var sessionRows: some View {
        ForEach(Array(recent.enumerated()), id: \.element.objectID) { index, session in
            VStack(spacing: 0) {
                if index > 0 { hairline() }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(dayLabel(session.startedAt)) · \(session.profileName ?? "Focus")")
                            .font(ZTheme.Font.body(15))
                            .foregroundStyle(ZTheme.Palette.textPrimary)
                        Text(rowNote(session))
                            .font(ZTheme.Font.body(12))
                            .foregroundStyle(ZTheme.Palette.text(0.30))
                    }
                    Spacer()
                    Text(session.completedMinutes == 0 ? "under a minute" : "\(session.completedMinutes) min")
                        .font(ZTheme.Font.numeral(15))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                }
                .padding(.vertical, 14)
            }
        }
    }

    /// The comp's second line on a history row ("Deep focus", "Reading",
    /// "Workout") — what the session was, in the user's own words.
    ///
    /// That is the note taken on the summary screen. When there isn't one, the
    /// row falls back to how the session ended, which is the next most useful
    /// thing it can say. Never a stand-in sentence: an empty note means the user
    /// didn't write one, and inventing "Deep focus" for them would be a lie the
    /// row tells every time.
    private func rowNote(_ session: FocusSession) -> String {
        let note = (session.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty { return note }
        return session.wasCompleted ? String(localized: "Completed") : String(localized: "Ended early")
    }

    private func dayLabel(_ date: Date?) -> String {
        guard let date else { return "—" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return String(localized: "Today") }
        if calendar.isDateInYesterday(date) { return String(localized: "Yesterday") }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    // MARK: - Goals

    private var goalRows: some View {
        VStack(alignment: .leading, spacing: 0) {
            goalRow(title: "Weekly focus",
                    value: "\(FocusTime.text(weekMinutes)) / \(FocusTime.text(dailyGoalMinutes * 7))",
                    progress: weeklyGoalHours > 0 ? weekHours / weeklyGoalHours : 0,
                    fill: tone)
            hairline()
                .padding(.top, 20)
            goalRow(title: "Sessions",
                    value: "\(weekSessions) / \(weeklySessionsGoal)",
                    progress: weeklySessionsGoal > 0 ? Double(weekSessions) / Double(weeklySessionsGoal) : 0,
                    fill: ZTheme.Palette.text(0.30))
                .padding(.top, 18)
            hairline()
                .padding(.top, 20)
            HStack {
                Text("Current streak")
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Spacer()
                Text("\(streak) days")
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
            }
            .padding(.vertical, 16)
        }
    }

    // MARK: - Focus score

    /// The number, then what it is made of, so it is never a mystery grade.
    private var scoreBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(score.total, format: .number)
                    .font(ZTheme.Font.numeral(44, weight: .regular))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Text("out of 100, last 7 days")
                    .font(ZTheme.Font.body(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("insights-focus-score")
            .padding(.bottom, 14)
            scorePart("Time toward your goal", score.time, of: FocusScore.timeWeight)
            hairline()
            scorePart("Days you focused", score.consistency, of: FocusScore.consistencyWeight)
            hairline()
            scorePart("Sessions you finished", score.followThrough, of: FocusScore.followThroughWeight)
            if let next = score.nextStep {
                Text(verbatim: next)
                    .font(ZTheme.Font.body(13))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
                    .padding(.top, 12)
            }
        }
    }

    private func scorePart(_ title: LocalizedStringResource, _ points: Int, of weight: Int) -> some View {
        goalRow(title: title, value: "\(points) / \(weight)",
                progress: Double(points) / Double(weight), fill: tone)
            .padding(.vertical, 12)
    }

    private func goalRow(title: LocalizedStringResource, value: String, progress: Double, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(ZTheme.Font.body(15))
                    .foregroundStyle(ZTheme.Palette.textPrimary)
                Spacer()
                Text(value)
                    .font(ZTheme.Font.numeral(14))
                    .foregroundStyle(ZTheme.Palette.text(0.55))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(ZTheme.Palette.glassFill)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(fill)
                        .frame(width: max(0, min(1, progress)) * geo.size.width)
                }
            }
            .frame(height: 3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title) + Text(verbatim: ": \(value)"))
    }

    /// "10" not "10.0" for whole-hour goals.
    private func hairline(strong: Bool = false) -> some View {
        Rectangle()
            .fill(strong ? ZTheme.Palette.glassStroke : ZTheme.Palette.glassStroke.opacity(0.6))
            .frame(height: 1)
    }

    // MARK: - Empty state (comp 05 · first run)

    /// Wrapped in a scroll view even though the comp's layout fits: at the
    /// largest accessibility text sizes the copy and the 50pt call no longer do,
    /// and a first-run screen that clips its only button is a dead end. The
    /// `minHeight` keeps it optically centred at normal sizes.
    private var emptyState: some View {
        GeometryReader { geo in
            ScrollView {
                emptyStateContent
                    .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var emptyStateContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
            Spacer(minLength: 0)
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .stroke(ZTheme.Palette.glassStroke, lineWidth: 2)
                        .frame(width: 108, height: 108)
                    Circle()
                        .fill(tone)
                        .frame(width: 6, height: 6)
                }
                VStack(spacing: 8) {
                    Text("Your focus story starts here")
                        .font(ZTheme.Font.display(19, weight: .semibold))
                        .foregroundStyle(ZTheme.Palette.textPrimary)
                    Text("Finish your first session and this space fills in — hours focused, streaks, and the goals you set.")
                        .font(ZTheme.Font.body(14))
                        .foregroundStyle(ZTheme.Palette.text(0.55))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: 270)
                }
                Button {
                    Haptics.light()
                    NotificationCenter.default.post(name: .noFeedOpenFocus, object: nil)
                } label: {
                    Text("Begin your first focus")
                        .font(ZTheme.Font.display(15, weight: .semibold))
                        .foregroundStyle(Color(hex: "0A0B0E"))
                        .padding(.horizontal, 30)
                        .frame(height: 50)
                        .background(tone, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("insights-begin-first-focus")
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
    }
}
