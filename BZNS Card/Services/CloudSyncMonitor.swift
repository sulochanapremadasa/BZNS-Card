//
//  CloudSyncMonitor.swift
//  BZNS Card
//

import CloudKit
import CoreData
import Observation
import SwiftData
import os

/// Watches SwiftData's CloudKit mirroring events so the UI can show restore
/// progress and sync failures are logged instead of failing silently.
@Observable
final class CloudSyncMonitor {
    enum AccountState: Equatable {
        case unknown, available, unavailable(String)
    }

    private(set) var accountState: AccountState = .unknown
    /// True while CloudKit is setting up or importing records.
    private(set) var isImporting = false
    /// True while CloudKit is uploading local changes.
    private(set) var isExporting = false
    private(set) var lastError: String?
    /// When the last import or export finished without an error.
    private(set) var lastSyncDate: Date?

    var isSyncing: Bool { isImporting || isExporting }

    /// Called after every successful import so synced cards can be post-processed.
    var onImportFinished: (() -> Void)?

    private let containerIdentifier: String
    private let logger = Logger(subsystem: "com.sulo.BZNS-Card", category: "CloudSync")

    init(containerIdentifier: String) {
        self.containerIdentifier = containerIdentifier
    }

    func start() async {
        await refreshAccountStatus()
        let events = NotificationCenter.default.notifications(named: NSPersistentCloudKitContainer.eventChangedNotification)
        for await notification in events {
            guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { continue }
            handle(event)
        }
    }

    func refreshAccountStatus() async {
        do {
            let status = try await CKContainer(identifier: containerIdentifier).accountStatus()
            accountState = switch status {
            case .available: .available
            case .noAccount: .unavailable("Sign in to iCloud in Settings to sync your cards.")
            case .restricted: .unavailable("iCloud is restricted on this device.")
            case .temporarilyUnavailable: .unavailable("iCloud is temporarily unavailable. Check Settings › iCloud.")
            default: .unavailable("iCloud status could not be determined.")
            }
        } catch {
            accountState = .unavailable(error.localizedDescription)
        }
        logger.info("iCloud account state: \(String(describing: self.accountState))")
    }

    private func handle(_ event: NSPersistentCloudKitContainer.Event) {
        let kind = switch event.type {
        case .setup: "setup"
        case .import: "import"
        case .export: "export"
        @unknown default: "unknown"
        }
        let finished = event.endDate != nil

        if event.type == .setup || event.type == .import {
            isImporting = !finished
        } else if event.type == .export {
            isExporting = !finished
        }

        guard finished else {
            logger.info("CloudKit \(kind) started")
            return
        }
        if let error = event.error {
            lastError = error.localizedDescription
            logger.error("CloudKit \(kind) failed: \(error, privacy: .public)")
        } else {
            logger.info("CloudKit \(kind) finished")
            lastError = nil
            if event.type != .setup { lastSyncDate = event.endDate }
            if event.type == .import { onImportFinished?() }
        }
    }

    // MARK: - Manual sync

    /// The zone and record type SwiftData's CloudKit mirroring writes cards into.
    private static let zoneID = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone", ownerName: CKCurrentUserDefaultName)
    private static let cardRecordType = "CD_BusinessCard"

    /// Re-uploads every card and tag. Returns how many cards were queued.
    func uploadAll(in context: ModelContext) async throws -> Int {
        try await requireAccount()
        let count = try SyncMaintenance.markAllForUpload(in: context)
        logger.info("Queued \(count) cards for upload")
        return count
    }

    /// Asks iCloud directly how many cards it holds, without downloading images.
    func cardCountInICloud() async throws -> Int {
        try await requireAccount()
        let database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
        var token: CKServerChangeToken?
        var count = 0
        while true {
            let changes: (modificationResultsByID: [CKRecord.ID: Result<CKDatabase.RecordZoneChange.Modification, any Error>],
                          deletions: [CKDatabase.RecordZoneChange.Deletion],
                          changeToken: CKServerChangeToken,
                          moreComing: Bool)
            do {
                changes = try await database.recordZoneChanges(
                    inZoneWith: Self.zoneID, since: token, desiredKeys: ["CD_displayName"]
                )
            } catch let error as CKError where error.code == .zoneNotFound {
                return 0 // Nothing has ever been uploaded from any device.
            }
            count += changes.modificationResultsByID.values.count { result in
                (try? result.get())?.record.recordType == Self.cardRecordType
            }
            guard changes.moreComing else { return count }
            token = changes.changeToken
        }
    }

    private func requireAccount() async throws {
        await refreshAccountStatus()
        if case .unavailable(let message) = accountState {
            throw SyncError.accountUnavailable(message)
        }
    }

    enum SyncError: LocalizedError {
        case accountUnavailable(String)
        var errorDescription: String? {
            switch self {
            case .accountUnavailable(let message): message
            }
        }
    }
}
