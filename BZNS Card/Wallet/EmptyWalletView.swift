//
//  EmptyWalletView.swift
//  BZNS Card
//

import SwiftUI

/// First-launch prompt to scan the first card.
struct EmptyWalletView: View {
    let onScan: () -> Void

    @Environment(CloudSyncMonitor.self) private var cloudSync
    @State private var tilt = false

    var body: some View {
        VStack(spacing: 28) {
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(
                            colors: [Color.accentColor.opacity(0.25 + Double(index) * 0.2), Color.accentColor.opacity(0.1)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08))
                        }
                        .frame(width: 210, height: 120)
                        .rotationEffect(.degrees(Double(index - 1) * (tilt ? 9 : 5)))
                        .offset(y: Double(index - 1) * 12)
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                }
                Image(systemName: "person.text.rectangle")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.tint)
                    .rotationEffect(.degrees(tilt ? 9 : 5))
                    .offset(y: 12)
            }
            .frame(height: 190)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { tilt = true }
            }

            VStack(spacing: 8) {
                Text("Your card wallet is empty")
                    .font(.title2.bold())
                Text("Scan both sides of a business card. Everything is read on this device and kept in sync privately with your iCloud.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            syncStatus

            Button(action: onScan) {
                Label("Scan Your First Card", systemImage: "camera.viewfinder")
                    .font(.headline)
                    .frame(maxWidth: 280)
                    .padding(.vertical, 6)
            }
            .adaptiveGlassButtonStyle(prominent: true)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Explains why previously synced cards may not have appeared yet.
    @ViewBuilder
    private var syncStatus: some View {
        if case .unavailable(let message) = cloudSync.accountState {
            Label(message, systemImage: "icloud.slash")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        } else if cloudSync.isImporting {
            HStack(spacing: 8) {
                ProgressView()
                Text("Checking iCloud for your cards…")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
    }
}
