import Foundation
import RealmSwift

// MARK: - Receiving Errors

enum ReceivingRepositoryError: Error, LocalizedError {
    case purchaseOrderNotFound(String)
    case invalidPOStatus(POStatus)
    case lineItemNotFound(String)

    var errorDescription: String? {
        switch self {
        case .purchaseOrderNotFound(let id):
            return "Purchase order not found: \(id)"
        case .invalidPOStatus(let status):
            return "Cannot record receiving for a PO in '\(status.rawValue)' status. Expected: approved."
        case .lineItemNotFound(let id):
            return "PO line item not found: \(id)"
        }
    }
}

// MARK: - ReceivingLineInput

struct ReceivingLineInput {
    let lineItemId: String
    let orderedQuantity: Int
    let receivedQuantity: Int
    let discrepancyReason: DiscrepancyReason
    let notes: String
}

// MARK: - ReceivingRepository

final class ReceivingRepository {

    static let shared = ReceivingRepository()

    private let realmManager      = RealmManager.shared
    private let poRepo            = PurchaseOrderRepository.shared
    private let settlementService = SettlementService.shared
    private let auditLog          = AuditLogService.shared

    private init() {}

    // MARK: - Record Receiving Inspection

    /// Records the inspection results for a purchase order and transitions
    /// the PO from approved → received.
    ///
    /// Any line item where `receivedQuantity != orderedQuantity` is treated as
    /// a discrepancy and the record's `hasDiscrepancies` flag is set to true.
    func recordReceiving(purchaseOrderId: String,
                         inspectorId: String,
                         lineResults: [ReceivingLineInput],
                         overallNotes: String) throws -> ReceivingRecord {

        // Fetch and validate PO
        guard let po = poRepo.getById(purchaseOrderId) else {
            throw ReceivingRepositoryError.purchaseOrderNotFound(purchaseOrderId)
        }
        guard po.status == .approved else {
            throw ReceivingRepositoryError.invalidPOStatus(po.status)
        }

        // Build embedded line result objects
        let lineResultObjects: [ReceivingLineResult] = try lineResults.map { input in
            // Verify the referenced line item exists in the PO
            guard po.lineItems.contains(where: { $0.id == input.lineItemId }) else {
                throw ReceivingRepositoryError.lineItemNotFound(input.lineItemId)
            }
            let result = ReceivingLineResult()
            result.lineItemId        = input.lineItemId
            result.orderedQuantity   = input.orderedQuantity
            result.receivedQuantity  = input.receivedQuantity
            result.discrepancyReason = input.discrepancyReason
            result.notes             = input.notes
            return result
        }

        let hasDiscrepancies = lineResults.contains {
            $0.receivedQuantity != $0.orderedQuantity ||
            $0.discrepancyReason != .none
        }

        // Inherit tags from PO
        let record = ReceivingRecord()
        record.id               = UUID().uuidString
        record.purchaseOrderId  = purchaseOrderId
        record.inspectorId      = inspectorId
        record.receivedDate     = Date()
        record.overallNotes     = overallNotes
        record.hasDiscrepancies = hasDiscrepancies
        record.createdAt        = Date()
        record.tagSite          = po.tagSite
        record.tagDepartment    = po.tagDepartment
        record.tagConfidentiality = po.tagConfidentiality
        record.tagRetentionClass  = po.tagRetentionClass

        for result in lineResultObjects { record.lineResults.append(result) }

        try realmManager.write { realm in
            // Persist receiving record
            realm.add(record)

            // Update PO line items with received quantities and transition PO to received
            for input in lineResults {
                if let lineItem = po.lineItems.first(where: { $0.id == input.lineItemId }) {
                    lineItem.receivedQuantity  = input.receivedQuantity
                    lineItem.discrepancyReason = input.discrepancyReason
                    lineItem.discrepancyNotes  = input.notes
                }
            }
            po.status    = .received
            po.updatedAt = Date()
        }

        // Create settlement record for accounts payable
        try settlementService.createSettlement(for: po, receiptDate: Date())

        try auditLog.log(
            eventType:  "receiving_recorded",
            actorId:    inspectorId,
            targetId:   record.id,
            targetType: "ReceivingRecord",
            metadata:   ["purchaseOrderId": purchaseOrderId,
                         "hasDiscrepancies": String(hasDiscrepancies)]
        )

        return record
    }

    // MARK: - Queries

    /// Returns all receiving records for a given purchase order.
    func getForPO(_ poId: String) -> [ReceivingRecord] {
        return Array(
            realmManager.objects(ReceivingRecord.self)
                .filter("purchaseOrderId == %@", poId)
                .sorted(byKeyPath: "receivedDate", ascending: false)
        )
    }

    /// Returns all receiving records, optionally filtered by date range.
    func getAll(from: Date?, to: Date?) -> [ReceivingRecord] {
        var results = realmManager.objects(ReceivingRecord.self)

        if let start = from {
            results = results.filter("receivedDate >= %@", start)
        }
        if let end = to {
            results = results.filter("receivedDate <= %@", end)
        }

        return Array(results.sorted(byKeyPath: "receivedDate", ascending: false))
    }

    /// Returns all receiving records that contain at least one discrepancy.
    func getWithDiscrepancies() -> [ReceivingRecord] {
        return Array(
            realmManager.objects(ReceivingRecord.self)
                .filter("hasDiscrepancies == true")
                .sorted(byKeyPath: "receivedDate", ascending: false)
        )
    }
}
