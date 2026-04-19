import Foundation
import RealmSwift

// MARK: - Return Errors

enum ReturnRepositoryError: Error, LocalizedError {
    case notFound(String)
    case creditMemoNotFound(String)
    case purchaseOrderNotFound(String)
    case receivingRecordNotFound(String)
    case supplierNotFound(String)
    case invalidStatusTransition(from: ReturnStatus, to: ReturnStatus)
    case creditMemoAlreadyApplied(String)
    case emptyLineItems

    var errorDescription: String? {
        switch self {
        case .notFound(let id):
            return "Return not found: \(id)"
        case .creditMemoNotFound(let id):
            return "Credit memo not found: \(id)"
        case .purchaseOrderNotFound(let id):
            return "Purchase order not found: \(id)"
        case .receivingRecordNotFound(let id):
            return "Receiving record not found: \(id)"
        case .supplierNotFound(let id):
            return "Supplier not found: \(id)"
        case .invalidStatusTransition(let from, let to):
            return "Cannot transition return from '\(from.rawValue)' to '\(to.rawValue)'."
        case .creditMemoAlreadyApplied(let id):
            return "Credit memo \(id) has already been applied."
        case .emptyLineItems:
            return "A return must contain at least one line item."
        }
    }
}

// MARK: - ReturnLineInput

struct ReturnLineInput {
    let poLineItemId: String
    let returnQuantity: Int
    let returnAmount: Double
    let reason: DiscrepancyReason
    let notes: String
}

// MARK: - ReturnRepository

final class ReturnRepository {

    static let shared = ReturnRepository()

    private let realmManager = RealmManager.shared
    private let supplierRepo = SupplierRepository.shared
    private let auditLog     = AuditLogService.shared

    private init() {}

    // MARK: - Create Return Request

    /// Creates a new return request in pending status.
    func createReturn(receivingRecordId: String,
                      purchaseOrderId: String,
                      supplierId: String,
                      lineItems: [ReturnLineInput],
                      requestedById: String) throws -> PurchaseReturn {

        guard !lineItems.isEmpty else {
            throw ReturnRepositoryError.emptyLineItems
        }

        // Validate foreign keys
        guard realmManager.realm.objects(ReceivingRecord.self)
            .filter("id == %@", receivingRecordId).first != nil else {
            throw ReturnRepositoryError.receivingRecordNotFound(receivingRecordId)
        }
        guard realmManager.realm.objects(PurchaseOrder.self)
            .filter("id == %@", purchaseOrderId).first != nil else {
            throw ReturnRepositoryError.purchaseOrderNotFound(purchaseOrderId)
        }
        guard realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first != nil else {
            throw ReturnRepositoryError.supplierNotFound(supplierId)
        }

        let returnLineItems: [ReturnLineItem] = lineItems.map { input in
            let item = ReturnLineItem()
            item.poLineItemId   = input.poLineItemId
            item.returnQuantity = input.returnQuantity
            item.returnAmount   = input.returnAmount
            item.reason         = input.reason
            item.notes          = input.notes
            return item
        }

        let totalReturnAmount = lineItems.reduce(0.0) { $0 + $1.returnAmount }

        let purchaseReturn = PurchaseReturn()
        purchaseReturn.id                = UUID().uuidString
        purchaseReturn.returnNumber      = generateReturnNumber()
        purchaseReturn.receivingRecordId = receivingRecordId
        purchaseReturn.purchaseOrderId   = purchaseOrderId
        purchaseReturn.supplierId        = supplierId
        purchaseReturn.status            = .pending
        purchaseReturn.totalReturnAmount = totalReturnAmount
        purchaseReturn.requestedById     = requestedById
        purchaseReturn.createdAt         = Date()
        purchaseReturn.updatedAt         = Date()

        for item in returnLineItems { purchaseReturn.lineItems.append(item) }

        try realmManager.write { realm in
            realm.add(purchaseReturn)
        }

        try auditLog.log(
            eventType:  "return_created",
            actorId:    requestedById,
            targetId:   purchaseReturn.id,
            targetType: "PurchaseReturn",
            metadata:   ["returnNumber":      purchaseReturn.returnNumber,
                         "purchaseOrderId":   purchaseOrderId,
                         "supplierId":        supplierId,
                         "totalReturnAmount": String(format: "%.2f", totalReturnAmount)]
        )

        return purchaseReturn
    }

    // MARK: - Approve / Reject

    /// Approves a pending return. Callers must complete step-up validation before invoking.
    func approveReturn(_ returnId: String, approvedById: String, notes: String) throws {
        guard let purchaseReturn = realmManager.realm.objects(PurchaseReturn.self)
            .filter("id == %@", returnId).first else {
            throw ReturnRepositoryError.notFound(returnId)
        }
        guard purchaseReturn.status == .pending else {
            throw ReturnRepositoryError.invalidStatusTransition(from: purchaseReturn.status,
                                                                 to: .approved)
        }

        try realmManager.write { _ in
            purchaseReturn.status        = .approved
            purchaseReturn.approvedById  = approvedById
            purchaseReturn.approvedAt    = Date()
            purchaseReturn.approvalNotes = notes
            purchaseReturn.updatedAt     = Date()
        }

        try auditLog.log(
            eventType:  "return_approved",
            actorId:    approvedById,
            targetId:   returnId,
            targetType: "PurchaseReturn",
            metadata:   ["notes": notes]
        )
    }

    /// Rejects a pending return.
    func rejectReturn(_ returnId: String, rejectedById: String, notes: String) throws {
        guard let purchaseReturn = realmManager.realm.objects(PurchaseReturn.self)
            .filter("id == %@", returnId).first else {
            throw ReturnRepositoryError.notFound(returnId)
        }
        guard purchaseReturn.status == .pending else {
            throw ReturnRepositoryError.invalidStatusTransition(from: purchaseReturn.status,
                                                                 to: .rejected)
        }

        try realmManager.write { _ in
            purchaseReturn.status        = .rejected
            purchaseReturn.approvalNotes = notes
            purchaseReturn.updatedAt     = Date()
        }

        try auditLog.log(
            eventType:  "return_rejected",
            actorId:    rejectedById,
            targetId:   returnId,
            targetType: "PurchaseReturn",
            metadata:   ["notes": notes]
        )
    }

    // MARK: - Credit Memo

    /// Generates a credit memo for an approved return and marks the return as processed.
    func generateCreditMemo(for returnId: String) throws -> CreditMemo {
        guard let purchaseReturn = realmManager.realm.objects(PurchaseReturn.self)
            .filter("id == %@", returnId).first else {
            throw ReturnRepositoryError.notFound(returnId)
        }
        guard purchaseReturn.status == .approved else {
            throw ReturnRepositoryError.invalidStatusTransition(from: purchaseReturn.status,
                                                                 to: .processed)
        }

        let memo = CreditMemo()
        memo.id                = UUID().uuidString
        memo.memoNumber        = generateCreditMemoNumber()
        memo.supplierId        = purchaseReturn.supplierId
        memo.purchaseReturnId  = returnId
        memo.amount            = purchaseReturn.totalReturnAmount
        memo.isApplied         = false
        memo.createdAt         = Date()

        try realmManager.write { realm in
            realm.add(memo)
            purchaseReturn.status    = .processed
            purchaseReturn.updatedAt = Date()
        }

        // Reduce the supplier's outstanding balance by the return amount
        try supplierRepo.updateOutstandingBalance(supplierId: purchaseReturn.supplierId,
                                                   delta: -purchaseReturn.totalReturnAmount)

        try auditLog.log(
            eventType:  "credit_memo_generated",
            actorId:    AuthService.shared.currentUserId,
            targetId:   memo.id,
            targetType: "CreditMemo",
            metadata:   ["returnId":   returnId,
                         "memoNumber": memo.memoNumber,
                         "amount":     String(format: "%.2f", memo.amount)]
        )

        return memo
    }

    /// Applies a credit memo to a specific purchase order.
    func applyCreditMemo(_ creditMemoId: String, toPOId: String) throws {
        guard let memo = realmManager.realm.objects(CreditMemo.self)
            .filter("id == %@", creditMemoId).first else {
            throw ReturnRepositoryError.creditMemoNotFound(creditMemoId)
        }
        guard !memo.isApplied else {
            throw ReturnRepositoryError.creditMemoAlreadyApplied(creditMemoId)
        }
        guard realmManager.realm.objects(PurchaseOrder.self)
            .filter("id == %@", toPOId).first != nil else {
            throw ReturnRepositoryError.purchaseOrderNotFound(toPOId)
        }

        try realmManager.write { _ in
            memo.isApplied    = true
            memo.appliedAt    = Date()
            memo.appliedToPOId = toPOId
        }

        try auditLog.log(
            eventType:  "credit_memo_applied",
            actorId:    AuthService.shared.currentUserId,
            targetId:   creditMemoId,
            targetType: "CreditMemo",
            metadata:   ["appliedToPOId": toPOId,
                         "amount":        String(format: "%.2f", memo.amount)]
        )
    }

    // MARK: - Queries

    /// Returns all returns, optionally filtered by status and/or supplier.
    func getAll(status: ReturnStatus?, supplierId: String?) -> [PurchaseReturn] {
        var results = realmManager.objects(PurchaseReturn.self)

        if let s = status {
            results = results.filter("status == %@", s.rawValue)
        }
        if let sid = supplierId {
            results = results.filter("supplierId == %@", sid)
        }

        return Array(results.sorted(byKeyPath: "createdAt", ascending: false))
    }

    /// Returns the return with the given primary key, or nil.
    func getById(_ id: String) -> PurchaseReturn? {
        return realmManager.realm.objects(PurchaseReturn.self).filter("id == %@", id).first
    }

    // MARK: - Auto-Numbering

    /// Generates the next sequential return number in the format RET-YYYY-NNNN.
    private func generateReturnNumber() -> String {
        let year = Calendar.current.component(.year, from: Date())
        let yearPrefix = "RET-\(year)-"
        let existing = realmManager.objects(PurchaseReturn.self)
            .filter("returnNumber BEGINSWITH %@", yearPrefix)
            .sorted(byKeyPath: "returnNumber", ascending: false)

        var nextSequence = 1
        if let latest = existing.first {
            let suffix = String(latest.returnNumber.dropFirst(yearPrefix.count))
            if let n = Int(suffix) { nextSequence = n + 1 }
        }
        return String(format: "%@%04d", yearPrefix, nextSequence)
    }

    /// Generates the next sequential credit memo number in the format CM-YYYY-NNNN.
    private func generateCreditMemoNumber() -> String {
        let year = Calendar.current.component(.year, from: Date())
        let yearPrefix = "CM-\(year)-"
        let existing = realmManager.objects(CreditMemo.self)
            .filter("memoNumber BEGINSWITH %@", yearPrefix)
            .sorted(byKeyPath: "memoNumber", ascending: false)

        var nextSequence = 1
        if let latest = existing.first {
            let suffix = String(latest.memoNumber.dropFirst(yearPrefix.count))
            if let n = Int(suffix) { nextSequence = n + 1 }
        }
        return String(format: "%@%04d", yearPrefix, nextSequence)
    }
}
