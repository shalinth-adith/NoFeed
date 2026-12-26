//
//  YearWrapShareCard.swift
//  NoFeed
//
//  The Wrap as one image for a Story: what the summary card's Share button posts.
//
//  It carries NoFeed's own year only. The Screen Time numbers on the summary are
//  drawn by the report extension, and iOS never lets them out of it, so they
//  cannot be printed here; that is also the right privacy line for a post.
//
//  Inherits the share cards' rules (see `WeeklyRecapShareCard`): literal hex
//  colours because ImageRenderer resolves adaptive ones unreliably, always dark,
//  and `EclipseMark` for the logo. It differs in shape: 360x640pt at 3x is
//  1080x1920, the full-screen 9:16 of a Story, because that is where a Wrap goes.
//  It ends on the Wrap's own sunrise, so the image looks like the moment it came from.
//

import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

struct YearWrapShareCard: View {
    let focus: WrapFocusYear

    static let size = CGSize(width: 360, height: 640)

    private let ground = Color(hex: "07080A")
    private let ink = Color(hex: "E7E8EC")
    private var tone: Color { Color(hex: focus.accentHex) }

    var body: some View {
        ZStack {
            backdrop

            VStack(spacing: 0) {
                Spacer(minLength: 36)

                EclipseMark(size: 112, tone: tone, core: Color(hex: "080A0E"))

                Text("\(String(focus.year)) WRAPPED")
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(ink.opacity(0.6))
                    .padding(.top, 6)

                Text(WrapTierCopy.title(focus.tier))
                    .font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 34)
                    .padding(.top, 20)

                // A fresh start posts its title and the year ahead, never a zero
                // or "you haven't finished a session yet".
                if focus.tier != .freshStart {
                    Text(focus.daysShowedUp.formatted())
                        .font(.system(size: 96, weight: .light).monospacedDigit())
                        .foregroundStyle(ink)
                        .padding(.top, 18)
                    Text("^[\(focus.daysShowedUp) day](inflect: true) of focus")
                        .font(.system(size: 17))
                        .foregroundStyle(ink.opacity(0.72))

                    HStack(alignment: .top, spacing: 30) {
                        stat(FocusHours.text(focus.focusMinutes), "of focus")
                        stat(focus.sessionsFinished.formatted(), "sessions")
                        if focus.bestStreak > 1 {
                            stat(focus.bestStreak.formatted(), "best run, in days")
                        }
                    }
                    .padding(.top, 26)
                }

                Spacer(minLength: 40)

                Text("Starting \(String(focus.year + 1)) with focus.")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [WrapPalette.dawn, tone],
                                                    startPoint: .leading, endPoint: .trailing))

                HStack(spacing: 8) {
                    EclipseMark(size: 22, tone: tone, core: ground)
                    Text(verbatim: "NoFeed")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(ink.opacity(0.75))
                }
                .padding(.top, 16)
                .padding(.bottom, 44)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }

    /// The summary's sunrise, drawn still.
    private var backdrop: some View {
        ZStack {
            ground
            RadialGradient(colors: [tone.opacity(0.30), .clear], center: UnitPoint(x: 0.5, y: 0.2),
                           startRadius: 0, endRadius: Self.size.height * 0.55)
            Rectangle()
                .fill(EllipticalGradient(colors: [WrapPalette.dawn.opacity(0.62), tone.opacity(0.40), tone.opacity(0)],
                                         center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                .frame(width: Self.size.width * 2.2, height: Self.size.height * 0.9)
                .position(x: Self.size.width / 2, y: Self.size.height)
        }
    }

    private func stat(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 24, weight: .medium).monospacedDigit())
                .foregroundStyle(tone)
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(ink.opacity(0.65))
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - Handing it to the share sheet

/// Rendered only when the person picks somewhere to send it: `ImageRenderer`
/// is synchronous, and doing it as the summary appears would hitch the finale.
struct SharedYearWrapCard: Transferable {
    let focus: WrapFocusYear

    var suggestedName: String { "nofeed-\(focus.year)-wrapped" }

    @MainActor
    func pngData() throws -> Data {
        let renderer = ImageRenderer(content: YearWrapShareCard(focus: focus))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let data = renderer.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { card in try await card.pngData() }
            .suggestedFileName { $0.suggestedName }
    }
}
