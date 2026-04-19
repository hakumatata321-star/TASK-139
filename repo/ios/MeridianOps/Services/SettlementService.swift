import Foundation
import RealmSwift

// MARK: - SettlementError

enum SettlementError: Error, LocalizedError {
    case settlementNotFound
    case alreadyPaid
    case invalidAmount

    var errorDescription: String? {
        switch self {
        case .settlementNotFound: return "Settlement record not found."
        case .alreadyPaid:        return "This settlement has already been marked as paid."
        case .invalidAmount:      return "Paid amount must be greater than zero."
        }
    }
}

// MARK: - SettlementService

final class SettlementService {

    static let shared = SettlementService()
    private init() {}

    // MARK: - Due Date Calculation

    /// Returns the due date based on a receipt date and payment terms.
    func calculateDueDate(receiptDate: Date, terms: PaymentTerms) -> Date {
        let days: Int
        switch terms {
        case .net15: days = 15
        case .net30: days = 30
        case .net45: days = 45
        }
        return Calendar.current.date(byAdding: .day, value: days, to: receiptDate) ?? receiptDate
    }

    // MARK: - Create Settlement

    /// Creates a `SettlementRecord` for a received purchase order.
    func createSettlement(for purchaseOrder: PurchaseOrder,
                          receiptDate: Date) throws -> SettlementRecord {

        // Derive payment terms from the supplier.
        let realm    = RealmManager.shared.realm
        let supplier = realm.objects(Supplier.self)
            .filter("id == %@", purchaseOrder.supplierId).first
        let terms    = supplier?.paymentTerms ?? .net30

        let record                 = SettlementRecord()
        record.supplierId          = purchaseOrder.supplierId
        record.purchaseOrderId     = purchaseOrder.id
        record.receiptDate         = receiptDate
        record.paymentTerms        = terms
        record.dueDate             = calculateDueDate(receiptDate: receiptDate, terms: terms)
        record.amount              = purchaseOrder.totalAmount
        record.isPaid              = false
        record.isOverdue           = false
        record.createdAt           = Date()
        record.tagSite             = purchaseOrder.tagSite
        record.tagDepartment       = purchaseOrder.tagDepartment
        record.tagConfidentiality  = "Confidential"
        record.tagRetentionClass   = "Regulated"

        try RealmManager.shared.write { realm in
            realm.add(record)
        }

        try AuditLogService.shared.log(
            eventType:  "settlement_created",
            actorId:    AuthService.shared.currentUserId,
            targetId:   record.id,
            targetType: "SettlementRecord",
            metadata:   ["purchaseOrderId": purchaseOrder.id,
                         "amount": String(purchaseOrder.totalAmount),
                         "dueDate": ISO8601DateFormatter().string(from: record.dueDate)]
        )

        return record
    }

    // MARK: - Mark Paid

    /// Records payment for a settlement.
    func markPaid(settlementId: String, paidAmount: Double) throws {
        guard paidAmount > 0 else { throw SettlementError.invalidAmount }

        let realm = RealmManager.shared.realm
        guard let record = realm.objects(SettlementRecord.self)
            .filter("id == %@", settlementId).first else {
            throw SettlementError.settlementNotFound
        }
        if record.isPaid { throw SettlementError.alreadyPaid }

        try RealmManager.shared.write { _ in
            record.isPaid      = true
            record.paidAmount  = paidAmount
            record.paidAt      = Date()
            record.isOverdue   = false
        }

        try AuditLogService.shared.log(
            eventType:  "settlement_paid",
            actorId:    AuthService.shared.currentUserId,
            targetId:   settlementId,
            targetType: "SettlementRecord",
            metadata:   ["paidAmount": String(paidAmount)]
        )
    }

    // MARK: - Update Overdue Flags

    /// Sets `isOverdue = true` on all unpaid settlements whose due date has passed.
    /// - Returns: The number of records updated.
    @discardableResult
    func updateOverdueFlags() throws -> Int {
        let realm = RealmManager.shared.realm
        let now   = Date()
        let due   = realm.objects(SettlementRecord.self)
            .filter("isPaid == false AND dueDate < %@ AND isOverdue == false", now)
        let count = due.count
        try RealmManager.shared.write { _ in
            for record in due {
                record.isOverdue = true
            }
        }
        return count
    }

    // MARK: - Queries

    func getSettlements(supplierId: String) -> [SettlementRecord] {
        return Array(
            RealmManager.shared.realm
                .objects(SettlementRecord.self)
                .filter("supplierId == %@", supplierId)
                .sorted(byKeyPath: "dueDate", ascending: true)
        )
    }

    func getOverdueSettlements() -> [SettlementRecord] {
        return Array(
            RealmManager.shared.realm
                .objects(SettlementRecord.self)
                .filter("isOverdue == true AND isPaid == false")
                .sorted(byKeyPath: "dueDate", ascending: true)
        )
    }

    // MARK: - AP Reconciliation Report

    /// Generates a CSV-formatted AP reconciliation report for the given date range.
    func generateAPReport(from fromDate: Date?, to toDate: Date?) -> Data {
        let realm  = RealmManager.shared.realm
        var query  = realm.objects(SettlementRecord.self)

        if let start = fromDate {
            query = query.filter("createdAt >= %@", start)
        }
        if let end = toDate {
            query = query.filter("createdAt <= %@", end)
        }

        let records = Array(query.sorted(byKeyPath: "dueDate", ascending: true))
        let fmt     = ISO8601DateFormatter()

        let headers = [
            "settlementId", "purchaseOrderId", "supplierId", "receiptDate",
            "dueDate", "paymentTerms", "amount", "isPaid", "paidAmount", "paidAt", "isOverdue"
        ]
        var lines: [String] = [headers.joined(separator: ",")]

        for r in records {
            let cols: [String] = [
                r.id,
                r.purchaseOrderId,
                r.supplierId,
                fmt.string(from: r.receiptDate),
                fmt.string(from: r.dueDate),
                r.paymentTerms.rawValue,
                String(format: "%.2f", r.amount),
                r.isPaid ? "YES" : "NO",
                String(format: "%.2f", r.paidAmount),
                r.paidAt.map { fmt.string(from: $0) } ?? "",
                r.isOverdue ? "YES" : "NO"
            ]
            lines.append(cols.joined(separator: ","))
        }

        return lines.joined(separator: "\n").data(using: .utf8) ?? Data()
    }
}
