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
    @State private var cloudSync = CloudSyncMonitor(containerIdentifier: Self.cloudContainerID)

    private static let cloudContainerID = "iCloud.com.sulo.BZNS-Card"

    /// SwiftData store mirrored to the user's private iCloud database.
    private let modelContainer: ModelContainer = {
        let configuration = ModelConfiguration(
            cloudKitDatabase: .private(cloudContainerID)
        )
        do {
            return try ModelContainer(for: BusinessCard.self, CardTag.self, configurations: configuration)
        } catch {
            fatalError("Could not create the SwiftData container: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environment(purchases)
                    .environment(cloudSync)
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
            .task {
                // Restore images (and merge tags) for every batch of records iCloud delivers.
                let context = modelContainer.mainContext
                cloudSync.onImportFinished = { SyncMaintenance.run(in: context) }
                await cloudSync.start()
            }
        }
        .onChange(of: scenePhase) {
            // Subscriptions can lapse while the app is backgrounded; re-check on return.
            guard scenePhase == .active else { return }
            Task {
                await purchases.refreshEntitlements()
                await cloudSync.refreshAccountStatus()
            }
            // Fold in anything that synced while we were away.
            SyncMaintenance.run(in: modelContainer.mainContext)
        }
        .modelContainer(modelContainer)
    }
}
