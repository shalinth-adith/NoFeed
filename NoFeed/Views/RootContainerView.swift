//
//  RootContainerView.swift
//  NoFeed
//
//  Shows onboarding on first launch, then the main tab bar. The completion flag
//  lives in the App Group so it persists.
//

import SwiftUI

struct RootContainerView: View {
    @AppStorage("hasCompletedOnboarding", store: AppGroup.defaults)
    private var hasCompletedOnboarding = false

    private let health = StoreHealth.shared
    private let capacity = MonitoringCapacity.shared

    var body: some View {
        Group {
            if hasCompletedOnboarding {
                RootView()
            } else {
                OnboardingView { hasCompletedOnboarding = true }
            }
        }
        // Over everything, including the session cover, because a session
        // that won't be recorded is exactly when someone needs to know.
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                if let problem = health.problem {
                    StoreProblemBanner(problem: problem) { health.acknowledge() }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                // A schedule, limit or place that iOS refused to run, because
                // the app already has the most activities it allows.
                if capacity.isFull {
                    CapacityBanner { capacity.acknowledge() }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.top, 4)
        }
        .animation(ZTheme.Motion.smooth, value: health.problem)
        .animation(ZTheme.Motion.smooth, value: capacity.isFull)
    }
}
