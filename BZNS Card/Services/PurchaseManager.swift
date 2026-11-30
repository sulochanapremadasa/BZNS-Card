//
//  PurchaseManager.swift
//  BZNS Card
//

import Foundation
import StoreKit
import Observation

/// StoreKit 2 premium access that lifts the free card limit.
/// Premium is granted by either the one-time Lifetime unlock or an active
/// Monthly / Annual auto-renewable subscription (subscription group "Premium").
@Observable
final class PurchaseManager {
    static let lifetimeID = "com.sulo.BZNSCard.lifetime"
    static let monthlyID = "com.sulo.BZNSCard.monthly"
    static let annualID = "com.sulo.BZNZCard.annual"
    static let productIDs = [annualID, monthlyID, lifetimeID]
    static let freeLimit = 10

    enum LoadState: Equatable {
        case idle, loading, loaded
        /// Fetch threw, timed out, or the App Store returned none of our products.
        case failed
    }

    /// Loaded products, ordered as in `productIDs` (Annual, Monthly, Lifetime).
    private(set) var products: [Product] = []
    private(set) var loadState: LoadState = .idle
    /// Product ID of the purchase currently granting premium, if any.
    private(set) var activeProductID: String?
    private(set) var isPurchasing = false
    var errorMessage: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    var isUnlocked: Bool { activeProductID != nil }
    var hasLifetime: Bool { activeProductID == Self.lifetimeID }
    var hasActiveSubscription: Bool { isUnlocked && !hasLifetime }

    var lifetimeProduct: Product? { products.first { $0.id == Self.lifetimeID } }
    var monthlyProduct: Product? { products.first { $0.id == Self.monthlyID } }
    var annualProduct: Product? { products.first { $0.id == Self.annualID } }

    /// Percentage saved by paying annually instead of 12 × monthly, e.g. 58.
    var annualSavingsPercent: Int? {
        guard let monthly = monthlyProduct, let annual = annualProduct, monthly.price > 0 else { return nil }
        let yearOfMonthly = monthly.price * 12
        let savings = (yearOfMonthly - annual.price) / yearOfMonthly * 100
        let percent = Int(NSDecimalNumber(decimal: savings).doubleValue.rounded(.down))
        return percent > 0 ? percent : nil
    }

    init() {
        // Picks up purchases made on other devices, renewals, expirations, Ask to Buy approvals and refunds.
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    func load() async {
        await loadProducts()
        await refreshEntitlements()
    }

    /// Fetches the plans. Failures set `loadState = .failed` rather than `errorMessage`,
    /// so the paywall shows a retry card instead of a "Purchase Failed" alert.
    func loadProducts() async {
        guard loadState != .loading else { return }
        loadState = .loading
        do {
            let fetched = try await Self.withTimeout(seconds: 15) {
                try await Product.products(for: Self.productIDs)
            }
            products = Self.productIDs.compactMap { id in fetched.first { $0.id == id } }
            // An empty result isn't an error from StoreKit (e.g. offline cache miss, unknown IDs).
            loadState = products.isEmpty ? .failed : .loaded
        } catch {
            loadState = products.isEmpty ? .failed : .loaded
        }
    }

    private struct TimeoutError: Error {}

    /// Runs `operation`, throwing `TimeoutError` if it takes longer than `seconds`.
    private static func withTimeout<T: Sendable>(
        seconds: Double,
        _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw TimeoutError()
            }
            defer { group.cancelAll() }
            guard let result = try await group.next() else { throw TimeoutError() }
            return result
        }
    }

    /// Recomputes premium access from current entitlements.
    /// `currentEntitlements` only includes non-expired subscriptions, so lapsed plans re-lock automatically.
    func refreshEntitlements() async {
        var lifetime = false
        var subscriptionID: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil else { continue }
            switch transaction.productID {
            case Self.lifetimeID:
                lifetime = true
            case Self.monthlyID, Self.annualID:
                if let expiration = transaction.expirationDate, expiration < .now { continue }
                subscriptionID = transaction.productID
            default:
                break
            }
        }
        // Lifetime takes precedence so the UI doesn't nag about a subscription the user no longer needs.
        activeProductID = lifetime ? Self.lifetimeID : subscriptionID
    }

    func purchase(_ product: Product) async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                }
            case .pending, .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            errorMessage = error.localizedDescription
        }
        await refreshEntitlements()
    }

    func canAddCard(userCardCount: Int) -> Bool {
        isUnlocked || userCardCount < Self.freeLimit
    }
}
