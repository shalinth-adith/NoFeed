//
//  NoFeedWatchApp.swift
//  NoFeedWatch
//
//  NoFeed on Apple Watch: start a profile, see the countdown, hold to end.
//  Everything happens on the iPhone; see `WatchModel`.
//

import SwiftUI

@main
struct NoFeedWatchApp: App {
    @State private var model = WatchModel()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("NoFeedPreviewFace") {
                WatchFacePreview()
            } else {
                WatchRootView().environment(model)
            }
            #else
            WatchRootView()
                .environment(model)
            #endif
        }
    }
}

struct WatchRootView: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if !model.hasHeardFromPhone {
                    WatchMessageView(text: "Open NoFeed on your iPhone once to connect.")
                } else {
                    switch model.state.phase {
                    case .idle:
                        WatchStartView()
                    case .focus, .held, .breakTime:
                        WatchSessionView()
                    }
                }
            }
        }
    }
}

struct WatchMessageView: View {
    let text: LocalizedStringResource

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "iphone")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(text)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
