//
//  BZNS_CardApp.swift
//  BZNS Card
//
//  Created by Sulochana Premadasa on 2026-11-17.
//

import SwiftUI
import SwiftData

@main
struct BZNS_CardApp: App {
    @State private var purchases = PurchaseManager()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appearance") private var appearance: AppAppearance = .system
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environment(purchases)
                    .preferredColorScheme(appearance.colorScheme)
                    .task { await purchases.load() }

                if showSplash {
                    SplashView()
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .task {
                // Hold the branded splash briefly, then fade into the wallet.
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.easeOut(duration: 0.45)) { showSplash = false }
            }
        }
        .onChange(of: scenePhase) {
            // Subscriptions can lapse while the app is backgrounded; re-check on return.
            if scenePhase == .active { Task { await purchases.refreshEntitlements() } }
        }
        .modelContainer(for: [BusinessCard.self, CardTag.self])
    }
}
