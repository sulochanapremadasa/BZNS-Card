//
//  ContentView.swift
//  BZNS Card
//
//  Created by Sulochana Premadasa on 2026-11-17.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    var body: some View {
        ZStack {
            WalletHomeView()

            if !hasCompletedOnboarding {
                OnboardingView {
                    withAnimation(.easeOut(duration: 0.4)) { hasCompletedOnboarding = true }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(PurchaseManager())
        .environment(CloudSyncMonitor(containerIdentifier: "iCloud.com.sulo.BZNS-Card"))
        .modelContainer(for: [BusinessCard.self, CardTag.self], inMemory: true)
}
