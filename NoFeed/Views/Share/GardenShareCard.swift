//
//  GardenShareCard.swift
//  NoFeed
//
//  "My garden this week": the Moon Garden as a card to post. Same rules as
//  the other cards (360x450pt at 3x = 1080x1350, always night, literal hex,
//  one quiet line of facts, the NoFeed mark at the foot).
//

import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

struct GardenShareCard: View {
    let garden: MoonGarden
    let moonHex: String

    static let size = CGSize(width: 360, height: 450)

    /// The garden's hill colour, so the ground runs on under the text with
    /// no seam where the drawing ends.
    private let ground = Color(hex: "0D1017")
    private let ink = Color(hex: "E7E8EC")

    var body: some View {
        VStack(spacing: 0) {
            MoonGardenView(garden: garden, moonHex: moonHex)
                .frame(width: Self.size.width, height: 300)

            Text("my garden this week")
                .font(ZTheme.Font.body(13))
                .foregroundStyle(ink.opacity(0.45))
                .padding(.top, 18)

            Text(verbatim: factLine)
                .font(ZTheme.Font.display(17, weight: .medium))
                .foregroundStyle(ink.opacity(0.88))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
                .padding(.top, 6)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                EclipseMark(size: 20, tone: ZTheme.tone(forHex: moonHex), core: ground)
                Text("NoFeed")
                    .font(ZTheme.Font.display(15, weight: .medium))
                    .foregroundStyle(ink.opacity(0.55))
            }
            .padding(.bottom, 24)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(ground)
        .environment(\.colorScheme, .dark)
    }

    private var factLine: String {
        let sessions = String(localized: "\(garden.plants.count) focus sessions")
        guard garden.flowerCount > 0 else { return sessions }
        return sessions + " · " + String(localized: "\(garden.flowerCount) in flower")
    }
}

enum GardenShareCardRenderer {
    @MainActor
    static func image(for garden: MoonGarden, moonHex: String) -> UIImage? {
        let renderer = ImageRenderer(content: GardenShareCard(garden: garden, moonHex: moonHex))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

struct SharedGardenCard: Transferable {
    let image: UIImage

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { card in
            guard let data = card.image.pngData() else { throw CocoaError(.fileWriteUnknown) }
            return data
        }
        .suggestedFileName { _ in "nofeed-moon-garden" }
    }
}
