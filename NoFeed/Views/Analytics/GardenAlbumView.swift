//
//  GardenAlbumView.swift
//  NoFeed
//
//  Past Moon Gardens, a week each, newest first. Rebuilt from session history
//  every time it opens (see `MoonGarden`), so it always agrees with Insights.
//

import SwiftUI

struct GardenAlbumView: View {
    @Environment(AnalyticsService.self) private var analytics
    @Environment(ProfileStore.self) private var profiles
    @Environment(\.dismiss) private var dismiss
    @State private var gardens: [MoonGarden] = []

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ZStack {
                NoFeedBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("Past gardens")
                                .font(ZTheme.Font.display(24, weight: .semibold))
                                .foregroundStyle(ZTheme.Palette.textPrimary)
                            Spacer()
                            Button("Done") { dismiss() }
                                .font(ZTheme.Font.body(15))
                                .foregroundStyle(ZTheme.Palette.text(0.55))
                                .frame(minHeight: 44)
                        }
                        .padding(.bottom, 8)

                        if gardens.isEmpty {
                            Text("Each week\u{2019}s garden comes here when the week ends.")
                                .font(ZTheme.Font.body(14))
                                .foregroundStyle(ZTheme.Palette.text(0.55))
                                .padding(.top, 8)
                        } else {
                            LazyVGrid(columns: columns, spacing: 18) {
                                ForEach(gardens, id: \.weekStart) { garden in
                                    VStack(alignment: .leading, spacing: 6) {
                                        MoonGardenView(garden: garden,
                                                       moonHex: profiles.activeProfile?.accentHex ?? "7C93E8")
                                            .frame(height: 120)
                                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        Text(verbatim: weekLabel(garden))
                                            .font(ZTheme.Font.body(12.5))
                                            .foregroundStyle(ZTheme.Palette.text(0.55))
                                    }
                                }
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 24)
                    .padding(.bottom, 30)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { gardens = GardenKeeper.album(history: analytics.history) }
        }
    }

    private func weekLabel(_ garden: MoonGarden) -> String {
        let week = String(localized: "Week of \(garden.weekStart.formatted(.dateTime.day().month(.abbreviated)))")
        return week + " · " + String(localized: "\(garden.sessionCount) sessions")
    }
}
