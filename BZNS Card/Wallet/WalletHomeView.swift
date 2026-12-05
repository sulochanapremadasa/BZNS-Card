//
//  WalletHomeView.swift
//  BZNS Card
//

import SwiftUI
import SwiftData
import StoreKit

/// Outcome of a manual iCloud action, shown in an alert.
private struct SyncAlert {
    let title: String
    let message: String
}

/// Screen 1: the card holder. Search, filter pills, stack/grid toggle and the scan button.
struct WalletHomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(PurchaseManager.self) private var purchases
    @Environment(CloudSyncMonitor.self) private var cloudSync

    @Query(sort: \BusinessCard.createdAt, order: .reverse) private var cards: [BusinessCard]
    @Query(sort: \CardTag.sortOrder) private var tags: [CardTag]

    @AppStorage("walletLayout") private var layout: WalletLayout = .stack
    @AppStorage("appearance") private var appearance: AppAppearance = .system
    @State private var searchText = ""
    @State private var filter: CardFilter = .all

    @State private var isScanning = false
    @State private var scanResult: CapturedCard?
    @State private var cardToReview: CapturedCard?
    @State private var isShowingPaywall = false
    @State private var isShowingManageSubscriptions = false
    @State private var scanTaps = 0
    @State private var isRunningManualSync = false
    @State private var syncAlert: SyncAlert?

    @Namespace private var cardNamespace

    private var visibleCards: [BusinessCard] {
        cards.filter { filter.includes($0) && (searchText.isEmpty || $0.matches(searchText)) }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Cards")
                .searchable(text: $searchText, prompt: "Names, companies, notes, any text")
                .toolbar { toolbarContent }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if !cards.isEmpty {
                        FilterPillsBar(selection: $filter, tags: tags)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !cards.isEmpty { scanButton }
                }
                .navigationDestination(for: BusinessCard.self) { card in
                    CardDetailView(card: card)
                        .navigationTransition(.zoom(sourceID: card.id, in: cardNamespace))
                }
                .background { AuroraBackground() }
        }
        .task {
            // Cards saved before position/phone fields existed get them filled from OCR once.
            for card in cards where card.jobTitle.isEmpty && card.phoneNumber.isEmpty {
                card.autofillDetailsFromOCR()
                card.rebuildSearchIndex()
            }
        }
        .fullScreenCover(isPresented: $isScanning, onDismiss: {
            // Present the review sheet only once the scanner has fully dismissed.
            if let scanResult {
                cardToReview = scanResult
                self.scanResult = nil
            }
        }) {
            ScannerView(mode: .bothSides) { scanResult = $0 }
        }
        .sheet(item: $cardToReview) { capture in
            ReviewSheet(capture: capture)
        }
        .sheet(isPresented: $isShowingPaywall) {
            PaywallView()
        }
        .alert(
            syncAlert?.title ?? "",
            isPresented: Binding(get: { syncAlert != nil }, set: { if !$0 { syncAlert = nil } }),
            presenting: syncAlert
        ) { _ in
            Button("OK") {}
        } message: { alert in
            Text(alert.message)
        }
        .manageSubscriptionsSheet(isPresented: $isShowingManageSubscriptions)
        .onChange(of: isShowingManageSubscriptions) {
            // Pick up cancellations or plan changes made in the sheet.
            if !isShowingManageSubscriptions { Task { await purchases.refreshEntitlements() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        if cards.isEmpty {
            EmptyWalletView(onScan: startScan)
        } else if visibleCards.isEmpty {
            if searchText.isEmpty {
                ContentUnavailableView(
                    "No Cards Here",
                    systemImage: "rectangle.stack",
                    description: Text("Cards you tag or favorite will appear in this filter.")
                )
            } else {
                ContentUnavailableView.search(text: searchText)
            }
        } else {
            switch layout {
            case .stack: WalletStackView(cards: visibleCards, namespace: cardNamespace)
            case .list: WalletListView(cards: visibleCards, namespace: cardNamespace)
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                withAnimation(.snappy) { layout = layout == .stack ? .list : .stack }
            } label: {
                Label(
                    layout == .stack ? "List View" : "Stack View",
                    systemImage: layout == .stack ? "list.bullet" : "rectangle.stack"
                )
            }
            .disabled(cards.isEmpty)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
                Picker(selection: $appearance) {
                    ForEach(AppAppearance.allCases) { option in
                        Label(option.title, systemImage: option.systemImage).tag(option)
                    }
                } label: {
                    Label("Appearance", systemImage: appearance.systemImage)
                }
                .pickerStyle(.menu)
                Divider()
                Section {
                    Button("Upload All to iCloud", systemImage: "icloud.and.arrow.up") {
                        Task { await uploadAllToICloud() }
                    }
                    Button("Restore from iCloud", systemImage: "icloud.and.arrow.down") {
                        Task { await restoreFromICloud() }
                    }
                } header: {
                    Text(syncStatusText)
                }
                .disabled(isRunningManualSync)
                Divider()
                if purchases.hasLifetime {
                    Label("Lifetime Unlock Active", systemImage: "checkmark.seal.fill")
                } else if purchases.hasActiveSubscription {
                    Label("Premium Active", systemImage: "checkmark.seal.fill")
                    Button("Manage Subscription", systemImage: "creditcard") { isShowingManageSubscriptions = true }
                } else {
                    Button("Unlock Unlimited Cards", systemImage: "infinity") { isShowingPaywall = true }
                    Button("Restore Purchases", systemImage: "arrow.clockwise") {
                        Task { await purchases.restore() }
                    }
                }
            }
        }
    }

    private var scanButton: some View {
        Button(action: startScan) {
            Image(systemName: "camera.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "plus")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .offset(x: 9, y: -7)
                }
                .frame(width: 64, height: 64)
                .background(Theme.brandGradient, in: .circle)
                .overlay {
                    Circle().strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                }
                .shadow(color: Theme.accent.opacity(0.45), radius: 16, y: 8)
        }
        .buttonStyle(PressableStyle(scale: 0.9))
        .sensoryFeedback(.impact(weight: .medium), trigger: scanTaps)
        .padding(.trailing, 20)
        .padding(.bottom, 12)
        .accessibilityLabel("Scan new card")
    }

    // MARK: - iCloud

    private var syncStatusText: String {
        if case .unavailable = cloudSync.accountState { return "iCloud Unavailable" }
        if cloudSync.isSyncing || isRunningManualSync { return "iCloud: Syncing…" }
        if let date = cloudSync.lastSyncDate {
            return "iCloud: Synced \(date.formatted(.relative(presentation: .named)))"
        }
        return "iCloud Sync"
    }

    private func uploadAllToICloud() async {
        isRunningManualSync = true
        defer { isRunningManualSync = false }
        do {
            let count = try await cloudSync.uploadAll(in: modelContext)
            syncAlert = SyncAlert(
                title: "Uploading to iCloud",
                message: count == 0
                    ? "There are no cards on this device to upload."
                    : "\(count) card\(count == 1 ? "" : "s") queued for upload. Keep the app open for a moment while images upload."
            )
        } catch {
            syncAlert = SyncAlert(title: "Upload Failed", message: error.localizedDescription)
        }
    }

    private func restoreFromICloud() async {
        isRunningManualSync = true
        defer { isRunningManualSync = false }
        do {
            let remote = try await cloudSync.cardCountInICloud()
            SyncMaintenance.run(in: modelContext)
            let local = cards.count
            let message = if remote == 0 {
                "No cards were found in iCloud. Use “Upload All to iCloud” on the device that has your cards."
            } else if local >= remote {
                "All \(remote) card\(remote == 1 ? "" : "s") from iCloud are on this device."
            } else {
                "iCloud has \(remote) cards and \(local) are on this device so far. The rest are downloading. Keep the app open and they’ll appear automatically."
            }
            syncAlert = SyncAlert(title: "Restore from iCloud", message: message)
        } catch {
            syncAlert = SyncAlert(title: "Restore Failed", message: error.localizedDescription)
        }
    }

    private func startScan() {
        scanTaps += 1
        if purchases.canAddCard(userCardCount: cards.count) {
            isScanning = true
        } else {
            isShowingPaywall = true
        }
    }
}
