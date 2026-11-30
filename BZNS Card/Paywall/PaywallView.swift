//
//  PaywallView.swift
//  BZNS Card
//

import SwiftUI
import StoreKit

/// Premium paywall: Annual or Monthly auto-renewable subscription, or a one-time Lifetime unlock.
struct PaywallView: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.dismiss) private var dismiss

    /// Plan the user has picked; Annual is preselected as the best value.
    @State private var selectedID = PurchaseManager.annualID

    private var selectedProduct: Product? {
        purchases.products.first { $0.id == selectedID } ?? purchases.products.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    Image(systemName: "infinity.circle.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(.tint)
                        .symbolEffect(.bounce, options: .nonRepeating)
                        .padding(.top, 24)

                    VStack(spacing: 8) {
                        Text("Unlimited Cards")
                            .font(.title.bold())
                            .multilineTextAlignment(.center)
                        Text("You've used all \(PurchaseManager.freeLimit) free cards. Go Premium to keep collecting.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        benefit("rectangle.stack.fill", "Unlimited cards", "Scan every card you've ever been handed.")
                        benefit("lock.shield.fill", "Still 100% private", "Scanning, text recognition and search never leave this device.")
//                        benefit("person.2.fill", "Family Sharing", "One purchase covers your family.")
                        benefit("heart.fill", "Support an indie app", "No ads, no tracking, no accounts.")
                    }
                    .padding(20)
                    .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))

                    planPicker
                        .animation(.default, value: purchases.loadState)

                    footer
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .onChange(of: purchases.isUnlocked) {
                if purchases.isUnlocked { dismiss() }
            }
            .task {
                if purchases.products.isEmpty { await purchases.loadProducts() }
            }
            .alert("Purchase Failed", isPresented: Binding(
                get: { purchases.errorMessage != nil },
                set: { if !$0 { purchases.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(purchases.errorMessage ?? "")
            }
        }
    }

    // MARK: - Plans

    @ViewBuilder
    private var planPicker: some View {
        if !purchases.products.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Select a Plan")
                    .font(.title3.bold())
                    .accessibilityAddTraits(.isHeader)

                ForEach(purchases.products) { product in
                    planRow(product)
                }

                continueButton
                    .padding(.top, 8)
            }
        } else if purchases.loadState == .failed {
            plansUnavailableCard
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    /// Shown when the App Store couldn't return any plans (offline, timeout, or misconfigured products).
    private var plansUnavailableCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 36))
                .foregroundStyle(.tint)
                .symbolEffect(.wiggle, options: .nonRepeating)

            VStack(spacing: 4) {
                Text("Couldn't Load Plans")
                    .font(.headline)
                Text("We couldn't reach the App Store. Check your internet connection and try again.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                Task { await purchases.loadProducts() }
            } label: {
                Label("Try Again", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .adaptiveGlassButtonStyle(prominent: true)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
        .transition(.opacity)
    }

    /// Selectable plan row; the Annual plan also carries a savings badge.
    private func planRow(_ product: Product) -> some View {
        let isSelected = product.id == selectedProduct?.id
        return Button {
            withAnimation(.snappy) { selectedID = product.id }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(product.displayName).font(.headline)
                        if product.id == PurchaseManager.annualID, let percent = purchases.annualSavingsPercent {
                            Text("Save \(percent)%")
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.tint, in: .capsule)
                                .foregroundStyle(.white)
                        }
                    }
                    Text(planDetail(product))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(product.displayPrice)
                    .font(.headline)
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2)
            }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .disabled(purchases.isPurchasing)
        .sensoryFeedback(.selection, trigger: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Starts the purchase for the selected plan.
    private var continueButton: some View {
        Button {
            guard let product = selectedProduct else { return }
            Task { await purchases.purchase(product) }
        } label: {
            Group {
                if purchases.isPurchasing {
                    ProgressView()
                } else {
                    Text("Continue")
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .adaptiveGlassButtonStyle(prominent: true)
        .disabled(selectedProduct == nil || purchases.isPurchasing)
        .accessibilityHint(continueHint)
    }

    private var continueHint: String {
        guard let product = selectedProduct else { return "" }
        return product.subscription == nil
            ? String(localized: "Purchases \(product.displayName) for \(product.displayPrice)")
            : String(localized: "Subscribes to \(product.displayName) for \(product.displayPrice)")
    }

    private func planDetail(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else {
            return String(localized: "One-time purchase")
        }
        switch period.unit {
        case .year:
            if let monthly = monthlyEquivalent(product) {
                return String(localized: "Billed yearly · \(monthly)/month")
            }
            return String(localized: "Billed yearly")
        case .month:
            return String(localized: "Billed monthly")
        default:
            return String(localized: "Auto-renewing")
        }
    }

    /// Annual price expressed per month, formatted in the product's currency.
    private func monthlyEquivalent(_ product: Product) -> String? {
        let perMonth = product.price / 12
        return perMonth.formatted(product.priceFormatStyle)
    }

    // MARK: - Footer

    /// Subscription disclosure, restore and legal links required by App Review.
    private var footer: some View {
        VStack(spacing: 16) {
            Text(subscriptionTerms)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 16) {
                Button("Restore Purchases") {
                    Task { await purchases.restore() }
                }
                Text("·").foregroundStyle(.tertiary)
                Link("Terms of Use", destination: Self.termsURL)
            }
            .font(.footnote)
        }
        .padding(.top, 4)
    }

    private var subscriptionTerms: String {
        var lines: [String] = []
        if let annual = purchases.annualProduct {
            lines.append(String(localized: "\(annual.displayName): \(annual.displayPrice) per year."))
        }
        if let monthly = purchases.monthlyProduct {
            lines.append(String(localized: "\(monthly.displayName): \(monthly.displayPrice) per month."))
        }
        if let lifetime = purchases.lifetimeProduct {
            lines.append(String(localized: "\(lifetime.displayName): \(lifetime.displayPrice) one-time purchase."))
        }
        lines.append(String(localized: "Payment is charged to your Apple Account at confirmation of purchase. Subscriptions renew automatically at the same price unless cancelled at least 24 hours before the end of the current period. Manage or cancel anytime in Settings › Apple Account › Subscriptions."))
        return lines.joined(separator: " ")
    }

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    private func benefit(_ systemImage: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
