import Foundation
import BackgroundTasks

// MARK: - BackgroundTaskIdentifier

enum BackgroundTaskIdentifier: String {
    case reportGeneration = "com.meridianops.report.generation"
    case importProcessing = "com.meridianops.import.processing"
    case scheduledBackup  = "com.meridianops.backup.scheduled"
    case tempFileCleanup  = "com.meridianops.cleanup.temp"
    case auditPruning     = "com.meridianops.audit.pruning"
    case retentionPurge   = "com.meridianops.retention.purge"
}

// MARK: - BackgroundTaskManager

final class BackgroundTaskManager {
    static let shared = BackgroundTaskManager()
    private init() {}

    // MARK: - Registration

    /// Registers all background task handlers with `BGTaskScheduler`.
    /// Call once from `application(_:didFinishLaunchingWithOptions:)`.
    func registerAllTasks() {
        register(.scheduledBackup,  handler: handleBackup)
        register(.tempFileCleanup,  handler: handleTempCleanup)
        register(.auditPruning,     handler: handleAuditPruning)
        register(.reportGeneration, handler: handleReportGeneration)
        register(.importProcessing, handler: handleImportProcessing)
        register(.retentionPurge,   handler: handleRetentionPurge)
    }

    // MARK: - Scheduling

    func scheduleBackup() {
        let request = BGProcessingTaskRequest(identifier: BackgroundTaskIdentifier.scheduledBackup.rawValue)
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower       = false
        // Schedule for the next day.
        request.earliestBeginDate = Date(timeIntervalSinceNow: 24 * 60 * 60)
        submitRequest(request)
    }

    func scheduleTempCleanup() {
        let request = BGProcessingTaskRequest(identifier: BackgroundTaskIdentifier.tempFileCleanup.rawValue)
        request.requiresNetworkConnectivity = false
        // Run within the next 6 hours.
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 60 * 60)
        submitRequest(request)
    }

    func scheduleAuditPruning() {
        let request = BGProcessingTaskRequest(identifier: BackgroundTaskIdentifier.auditPruning.rawValue)
        request.requiresNetworkConnectivity = false
        // Run once a week.
        request.earliestBeginDate = Date(timeIntervalSinceNow: 7 * 24 * 60 * 60)
        submitRequest(request)
    }

    // MARK: - On-Demand Submission

    /// Submits a one-shot background processing task.
    func submitTask(_ identifier: BackgroundTaskIdentifier) {
        let request = BGProcessingTaskRequest(identifier: identifier.rawValue)
        request.requiresNetworkConnectivity = false
        request.earliestBeginDate = nil  // As soon as possible.
        submitRequest(request)
    }

    // MARK: - Private: Task Handlers

    private func handleBackup(_ task: BGTask) {
        scheduleBackup()  // Reschedule for next time.

        task.expirationHandler = { task.setTaskCompleted(success: false) }

        DispatchQueue.global(qos: .background).async {
            do {
                let manifest = BackupManifest()
                manifest.id          = UUID().uuidString
                manifest.createdById = "system"
                manifest.createdAt   = Date()
                manifest.schemaVersion = 1
                manifest.isEncrypted   = true
                try RealmManager.shared.write { realm in
                    realm.add(manifest)
                }
                task.setTaskCompleted(success: true)
            } catch {
                task.setTaskCompleted(success: false)
            }
        }
    }

    private func handleTempCleanup(_ task: BGTask) {
        scheduleTempCleanup()

        task.expirationHandler = { task.setTaskCompleted(success: false) }

        DispatchQueue.global(qos: .background).async {
            let tmpDir = FileManager.default.temporaryDirectory
            let files  = (try? FileManager.default.contentsOfDirectory(
                at: tmpDir, includingPropertiesForKeys: [.contentModificationDateKey]
            )) ?? []

            let cutoff = Date(timeIntervalSinceNow: -14 * 24 * 60 * 60)  // Older than 14 days.
            for file in files {
                let attrs = try? file.resourceValues(forKeys: [.contentModificationDateKey])
                if let modified = attrs?.contentModificationDate, modified < cutoff {
                    try? FileManager.default.removeItem(at: file)
                }
            }
            task.setTaskCompleted(success: true)
        }
    }

    private func handleAuditPruning(_ task: BGTask) {
        scheduleAuditPruning()

        task.expirationHandler = { task.setTaskCompleted(success: false) }

        DispatchQueue.global(qos: .background).async {
            do {
                _ = try AuditLogService.shared.pruneOldEntries()
                task.setTaskCompleted(success: true)
            } catch {
                task.setTaskCompleted(success: false)
            }
        }
    }

    private func handleReportGeneration(_ task: BGTask) {
        task.expirationHandler = { task.setTaskCompleted(success: false) }
        // Report generation is triggered on-demand; mark immediately complete.
        task.setTaskCompleted(success: true)
    }

    private func handleImportProcessing(_ task: BGTask) {
        task.expirationHandler = { task.setTaskCompleted(success: false) }
        // Import processing is enqueued externally; mark complete to release the slot.
        task.setTaskCompleted(success: true)
    }

    private func handleRetentionPurge(_ task: BGTask) {
        task.expirationHandler = { task.setTaskCompleted(success: false) }
        // Retention purge logic lives in a domain service; mark complete here.
        task.setTaskCompleted(success: true)
    }

    // MARK: - Private: Registration & Submission Helpers

    private func register(_ id: BackgroundTaskIdentifier,
                          handler: @escaping (BGTask) -> Void) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id.rawValue,
                                        using: nil,
                                        launchHandler: handler)
    }

    private func submitRequest(_ request: BGTaskRequest) {
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // In a production app, surface this through a logging/analytics service.
            print("[BackgroundTaskManager] Failed to submit \(request.identifier): \(error)")
        }
    }
}
