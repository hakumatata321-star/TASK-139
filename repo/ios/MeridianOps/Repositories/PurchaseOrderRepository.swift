import Foundation
import RealmSwift
import RxSwift

// MARK: - PurchaseOrder Errors

enum PurchaseOrderRepositoryError: Error, LocalizedError {
    case notFound(String)
    case invalidStatusTransition(from: POStatus, to: POStatus)
    case supplierNotFound(String)
    case emptyLineItems

    var errorDescription: String? {
        switch self {
        case .notFound(let id):
            return "Purchase order not found: \(id)"
        case .invalidStatusTransition(let from, let to):
            return "Cannot transition PO from '\(from.rawValue)' to '\(to.rawValue)'."
        case .supplierNotFound(let id):
            return "Supplier not found: \(id)"
        case .emptyLineItems:
            return "A purchase order must contain at least one line item."
        }
    }
}

// MARK: - PurchaseOrderRepository

final class PurchaseOrderRepository {

    static let shared = PurchaseOrderRepository()

    private let realmManager  = RealmManager.shared
    private let supplierRepo  = SupplierRepository.shared
    private let auditLog      = AuditLogService.shared

    private init() {}

    // MARK: - Nested Types

    /// Input model for a single line item when creating or updating a purchase order.
    struct POLineItemInput {
        let productDescription: String
        let sku: String
        let quantity: Int
        let unitPrice: Double
    }

    // MARK: - CRUD

    /// Creates a new purchase order in draft status.
    ///
    /// Credit availability is verified against the supplier's limit before persisting.
    func create(supplierId: String,
                planId: String?,
                supplierRef: String,
                lineItems: [POLineItemInput],
                notes: String,
                expectedDelivery: Date?,
                createdById: String,
                tags: TagSet) throws -> PurchaseOrder {

        guard !lineItems.isEmpty else {
            throw PurchaseOrderRepositoryError.emptyLineItems
        }

        // Verify supplier exists
        guard realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first != nil else {
            throw PurchaseOrderRepositoryError.supplierNotFound(supplierId)
        }

        // Calculate totals
        let poLineItems: [POLineItem] = lineItems.map { input in
            let item = POLineItem()
            item.id                 = UUID().uuidString
            item.productDescription = input.productDescription
            item.sku                = input.sku
            item.quantity           = input.quantity
            item.unitPrice          = input.unitPrice
            item.lineTotal          = Double(input.quantity) * input.unitPrice
            item.receivedQuantity   = 0
            item.discrepancyReason  = .none
            return item
        }
        let totalAmount = poLineItems.reduce(0.0) { $0 + $1.lineTotal }

        // Credit check
        try supplierRepo.checkCreditAvailable(supplierId: supplierId, orderTotal: totalAmount)

        let po = PurchaseOrder()
        po.id               = UUID().uuidString
        po.poNumber         = generatePONumber()
        po.supplierId       = supplierId
        po.supplierRef      = supplierRef
        po.planId           = planId ?? ""
        po.status           = .draft
        po.totalAmount      = totalAmount
        po.createdById      = createdById
        po.createdAt        = Date()
        po.updatedAt        = Date()
        po.expectedDelivery = expectedDelivery
        po.notes            = notes
        po.tagSite          = tags.site
        po.tagDepartment    = tags.department
        po.tagConfidentiality = tags.confidentiality
        po.tagRetentionClass  = tags.retentionClass

        for item in poLineItems { po.lineItems.append(item) }

        // Initial status history entry
        let historyEntry = POStatusHistory()
        historyEntry.status      = .draft
        historyEntry.changedById = createdById
        historyEntry.changedAt   = Date()
        historyEntry.notes       = "PO created"
        po.statusHistory.append(historyEntry)

        try realmManager.write { realm in
            realm.add(po)
        }

        // Reserve credit against outstanding balance
        try supplierRepo.updateOutstandingBalance(supplierId: supplierId, delta: totalAmount)

        try auditLog.log(
            eventType:  "po_created",
            actorId:    createdById,
            targetId:   po.id,
            targetType: "PurchaseOrder",
            metadata:   ["poNumber":     po.poNumber,
                         "supplierId":   supplierId,
                         "totalAmount":  String(format: "%.2f", totalAmount)]
        )

        return po
    }

    /// Returns purchase orders with optional filters.
    func getAll(status: POStatus?,
                supplierId: String?,
                from: Date?,
                to: Date?) -> [PurchaseOrder] {

        var results = realmManager.objects(PurchaseOrder.self)

        if let s = status {
            results = results.filter("status == %@", s.rawValue)
        }
        if let sid = supplierId {
            results = results.filter("supplierId == %@", sid)
        }
        if let start = from {
            results = results.filter("createdAt >= %@", start)
        }
        if let end = to {
            results = results.filter("createdAt <= %@", end)
        }

        return Array(results.sorted(byKeyPath: "createdAt", ascending: false))
    }

    /// Returns the purchase order with the given primary key, or nil.
    func getById(_ id: String) -> PurchaseOrder? {
        return realmManager.realm.objects(PurchaseOrder.self).filter("id == %@", id).first
    }

    /// Updates mutable fields of an existing purchase order.
    func update(_ poId: String,
                notes: String?,
                expectedDelivery: Date?,
                updatedById: String) throws {

        guard let po = getById(poId) else {
            throw PurchaseOrderRepositoryError.notFound(poId)
        }

        try realmManager.write { _ in
            if let n = notes             { po.notes            = n }
            if let d = expectedDelivery  { po.expectedDelivery = d }
            po.updatedAt = Date()
        }

        try auditLog.log(
            eventType:  "po_updated",
            actorId:    updatedById,
            targetId:   poId,
            targetType: "PurchaseOrder",
            metadata:   [:]
        )
    }

    // MARK: - Status Transitions

    /// Transitions a draft PO to submitted status.
    func submit(_ poId: String, byUserId: String) throws {
        try transition(poId: poId,
                       expectedFrom: .draft,
                       to: .submitted,
                       byUserId: byUserId,
                       note: "PO submitted for approval",
                       auditEvent: "po_submitted")
    }

    /// Transitions a submitted PO to approved status.
    func approve(_ poId: String, byUserId: String) throws {
        try transition(poId: poId,
                       expectedFrom: .submitted,
                       to: .approved,
                       byUserId: byUserId,
                       note: "PO approved",
                       auditEvent: "po_approved")
    }

    /// Transitions a received PO to closed status and creates a settlement record.
    func close(_ poId: String, byUserId: String) throws {
        guard let po = getById(poId) else {
            throw PurchaseOrderRepositoryError.notFound(poId)
        }
        guard po.status == .received else {
            throw PurchaseOrderRepositoryError.invalidStatusTransition(from: po.status, to: .closed)
        }

        try realmManager.write { _ in
            po.status    = .closed
            po.updatedAt = Date()
            let entry = POStatusHistory()
            entry.status      = .closed
            entry.changedById = byUserId
            entry.changedAt   = Date()
            entry.notes       = "PO closed"
            po.statusHistory.append(entry)
        }

        // Create settlement record
        try SettlementService.shared.createSettlement(for: po, receiptDate: Date())

        try auditLog.log(
            eventType:  "po_closed",
            actorId:    byUserId,
            targetId:   poId,
            targetType: "PurchaseOrder",
            metadata:   [:]
        )
    }

    /// Cancels a PO that has not yet been received, releasing reserved credit.
    func cancel(_ poId: String, byUserId: String, reason: String) throws {
        guard let po = getById(poId) else {
            throw PurchaseOrderRepositoryError.notFound(poId)
        }
        guard po.status == .draft || po.status == .submitted || po.status == .approved else {
            throw PurchaseOrderRepositoryError.invalidStatusTransition(from: po.status, to: .cancelled)
        }

        let totalAmount = po.totalAmount

        try realmManager.write { _ in
            po.status    = .cancelled
            po.updatedAt = Date()
            let entry = POStatusHistory()
            entry.status      = .cancelled
            entry.changedById = byUserId
            entry.changedAt   = Date()
            entry.notes       = reason
            po.statusHistory.append(entry)
        }

        // Release reserved credit
        try supplierRepo.updateOutstandingBalance(supplierId: po.supplierId, delta: -totalAmount)

        try auditLog.log(
            eventType:  "po_cancelled",
            actorId:    byUserId,
            targetId:   poId,
            targetType: "PurchaseOrder",
            metadata:   ["reason": reason]
        )
    }

    // MARK: - Reactive

    /// Emits filtered PO lists and updates on every Realm change.
    func observeAll(status: POStatus?) -> Observable<[PurchaseOrder]> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }

            var results = self.realmManager.objects(PurchaseOrder.self)
                .sorted(byKeyPath: "createdAt", ascending: false)

            if let s = status {
                results = self.realmManager.objects(PurchaseOrder.self)
                    .filter("status == %@", s.rawValue)
                    .sorted(byKeyPath: "createdAt", ascending: false)
            }

            let token = results.observe { change in
                switch change {
                case .initial(let collection):
                    observer.onNext(Array(collection))
                case .update(let collection, _, _, _):
                    observer.onNext(Array(collection))
                case .error(let error):
                    observer.onError(error)
                }
            }

            return Disposables.create { token.invalidate() }
        }
    }

    // MARK: - Auto-Numbering

    /// Generates the next sequential PO number in the format PO-YYYY-NNNN.
    private func generatePONumber() -> String {
        let year = Calendar.current.component(.year, from: Date())
        let yearPrefix = "PO-\(year)-"
        let existing = realmManager.objects(PurchaseOrder.self)
            .filter("poNumber BEGINSWITH %@", yearPrefix)
            .sorted(byKeyPath: "poNumber", ascending: false)

        var nextSequence = 1
        if let latest = existing.first {
            let suffix = String(latest.poNumber.dropFirst(yearPrefix.count))
            if let n = Int(suffix) {
                nextSequence = n + 1
            }
        }
        return String(format: "%@%04d", yearPrefix, nextSequence)
    }

    // MARK: - Private Helpers

    /// Shared logic for simple status transitions that follow an expected-from guard.
    private func transition(poId: String,
                            expectedFrom: POStatus,
                            to: POStatus,
                            byUserId: String,
                            note: String,
                            auditEvent: String) throws {

        guard let po = getById(poId) else {
            throw PurchaseOrderRepositoryError.notFound(poId)
        }
        guard po.status == expectedFrom else {
            throw PurchaseOrderRepositoryError.invalidStatusTransition(from: po.status, to: to)
        }

        try realmManager.write { _ in
            po.status    = to
            po.updatedAt = Date()
            let entry = POStatusHistory()
            entry.status      = to
            entry.changedById = byUserId
            entry.changedAt   = Date()
            entry.notes       = note
            po.statusHistory.append(entry)
        }

        try auditLog.log(
            eventType:  auditEvent,
            actorId:    byUserId,
            targetId:   poId,
            targetType: "PurchaseOrder",
            metadata:   ["fromStatus": expectedFrom.rawValue, "toStatus": to.rawValue]
        )
    }
}
