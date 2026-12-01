//
//  ChallengeShareCard.swift
//  NoFeed
//
//  The card a finished weekly challenge ends in. Only offered once it is done:
//  a card saying "3 of 5" is not something anyone posts.
//
//  Same rules as `WeeklyRecapShareCard` and `SessionShareCard`, which it sits
//  beside in a feed: 360x450pt at 3x (1080x1350, 4:5), always night with
//  literal hex, neutral ground and one tone, the app icon's mark large and
//  padded tight.
//

import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

struct ChallengeShareCard: View {
    let challenge: WeeklyChallenge
    let accentHex: String?
    /// How many weekly challenges have been done, this one included.
    let doneCount: Int

    static let size = CGSize(width: 360, height: 450)

    private let ground     = Color(hex: "07080A")
    private let groundLift = Color(hex: "12151F")
    private let ink        = Color(hex: "E7E8EC")

    private var tone: Color { ZTheme.tone(forHex: accentHex) }

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [groundLift, ground],
                center: UnitPoint(x: 0.5, y: 0.18),
                startRadius: 0,
                endRadius: Self.size.width * 0.95
            )
            .background(ground)

            VStack(spacing: 0) {
                EclipseMark(size: 108, tone: tone, core: Color(hex: "080A0E"))
                    .padding(.top, 30)

                Text("weekly challenge")
                    .font(ZTheme.Font.body(13))
                    .foregroundStyle(ink.opacity(0.45))
                    .padding(.top, 10)

                Text("Done")
                    .font(ZTheme.Font.numeral(56, weight: .regular))
                    .foregroundStyle(ink)
                    .padding(.top, 2)

                Rectangle()
                    .fill(ink.opacity(0.10))
                    .frame(width: 44, height: 1)
                    .padding(.top, 20)

                // What was done, in the brighter ink: the card's one sentence.
                Text(challenge.doneLine)
                    .font(ZTheme.Font.display(17, weight: .medium))
                    .foregroundStyle(ink.opacity(0.88))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 38)
                    .padding(.top, 18)

                Text(metaLine)
                    .font(ZTheme.Font.body(13))
                    .foregroundStyle(ink.opacity(0.42))
                    .padding(.top, 14)

                Spacer(minLength: 0)

                HStack(spacing: 8) {
                    EclipseMark(size: 20, tone: tone, core: ground)
                    Text("NoFeed")
                        .font(ZTheme.Font.display(15, weight: .medium))
                        .foregroundStyle(ink.opacity(0.55))
                }
                .padding(.bottom, 28)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }

    /// "Week of 30 Nov", plus the running count once there is more than one.
    private var metaLine: String {
        let week = String(localized: "Week of \(challenge.weekStart.formatted(.dateTime.day().month(.abbreviated)))")
        guard doneCount > 1 else { return week }
        return week + " · " + String(localized: "\(doneCount) challenges done")
    }
}

// MARK: - Rasterising

enum ChallengeShareCardRenderer {
    static let scale: CGFloat = 3

    @MainActor
    static func image(for challenge: WeeklyChallenge, accentHex: String?, doneCount: Int) -> UIImage? {
        let renderer = ImageRenderer(
            content: ChallengeShareCard(challenge: challenge, accentHex: accentHex, doneCount: doneCount)
        )
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

// MARK: - Handing it to the share sheet

struct SharedChallengeCard: Transferable {
    let image: UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { card in
            guard let data = card.image.pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            return data
        }
        .suggestedFileName { _ in "nofeed-weekly-challenge" }
    }
}

#Preview {
    ChallengeShareCard(
        challenge: WeeklyChallenge(weekStart: Date(), kind: .days, target: 5, longMinutes: 0),
        accentHex: "7C93E8",
        doneCount: 3
    )
}
