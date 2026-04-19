import Foundation
import RealmSwift
import RxSwift

// MARK: - Supplier Errors

enum SupplierRepositoryError: Error, LocalizedError {
    case notFound(String)
    case creditLimitExceeded(available: Double, requested: Double)
    case encryptionFailed(String)
    case decryptionFailed(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let id):
            return "Supplier not found: \(id)"
        case .creditLimitExceeded(let available, let requested):
            return String(format: "Credit limit exceeded. Available: %.2f, Requested: %.2f",
                          available, requested)
        case .encryptionFailed(let detail):
            return "Encryption failed: \(detail)"
        case .decryptionFailed(let detail):
            return "Decryption failed: \(detail)"
        }
    }
}

// MARK: - SupplierRepository

final class SupplierRepository {

    static let shared = SupplierRepository()

    private let realmManager = RealmManager.shared
    private let crypto       = CryptoService.shared
    private let auditLog     = AuditLogService.shared

    private init() {}

    // MARK: - Nested Types

    /// Plain-text input for creating or updating a supplier.
    struct SupplierInput {
        let name: String
        let contactName: String
        let email: String       // plaintext — will be encrypted at rest
        let phone: String       // plaintext — will be encrypted at rest
        let bankInfo: String    // plaintext — will be encrypted at rest
        let address: String
        let paymentTerms: PaymentTerms
        let creditLimit: Double
        let organizationalUnit: String
        let tags: TagSet
    }

    /// Decrypted view of a supplier, returned to callers that need PII fields.
    struct SupplierView {
        let supplier: Supplier
        let email: String
        let phone: String
        let bankInfo: String
    }

    // MARK: - CRUD

    /// Creates a new supplier, encrypting PII fields before persistence.
    func create(_ input: SupplierInput) throws -> Supplier {
        let encryptedEmail: String
        let encryptedPhone: String
        let encryptedBank: String

        do {
            encryptedEmail = try crypto.encrypt(input.email)
            encryptedPhone = try crypto.encrypt(input.phone)
            encryptedBank  = try crypto.encrypt(input.bankInfo)
        } catch {
            throw SupplierRepositoryError.encryptionFailed(error.localizedDescription)
        }

        let supplier = Supplier()
        supplier.id                = UUID().uuidString
        supplier.name              = input.name
        supplier.contactName       = input.contactName
        supplier.encryptedEmail    = encryptedEmail
        supplier.encryptedPhone    = encryptedPhone
        supplier.encryptedBankInfo = encryptedBank
        supplier.address           = input.address
        supplier.paymentTerms      = input.paymentTerms
        supplier.creditLimit       = input.creditLimit
        supplier.outstandingBalance = 0.0
        supplier.status            = .active
        supplier.createdAt         = Date()
        supplier.updatedAt         = Date()
        supplier.tagSite           = input.tags.site
        supplier.tagDepartment     = input.tags.department
        supplier.tagConfidentiality  = input.tags.confidentiality
        supplier.tagRetentionClass   = input.tags.retentionClass

        try realmManager.write { realm in
            realm.add(supplier)
        }

        try auditLog.log(
            eventType:  "supplier_created",
            actorId:    AuthService.shared.currentUserId,
            targetId:   supplier.id,
            targetType: "Supplier",
            metadata:   ["name": input.name,
                         "ou":   input.organizationalUnit]
        )

        return supplier
    }

    /// Returns all suppliers, optionally filtered by status.
    func getAll(statusFilter: SupplierStatus?) -> [Supplier] {
        var results = realmManager.objects(Supplier.self)

        if let status = statusFilter {
            results = results.filter("status == %@", status.rawValue)
        }

        return Array(results.sorted(byKeyPath: "name", ascending: true))
    }

    /// Returns a decrypted SupplierView for the given supplier id.
    func getView(supplierId: String) throws -> SupplierView {
        guard let supplier = realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first else {
            throw SupplierRepositoryError.notFound(supplierId)
        }

        do {
            let email    = try crypto.decrypt(supplier.encryptedEmail)
            let phone    = try crypto.decrypt(supplier.encryptedPhone)
            let bankInfo = try crypto.decrypt(supplier.encryptedBankInfo)
            return SupplierView(supplier: supplier,
                                email: email,
                                phone: phone,
                                bankInfo: bankInfo)
        } catch {
            throw SupplierRepositoryError.decryptionFailed(error.localizedDescription)
        }
    }

    /// Updates a supplier's mutable fields, re-encrypting PII.
    func update(supplierId: String,
                input: SupplierInput,
                changeNote: String,
                updatedById: String) throws {

        guard let supplier = realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first else {
            throw SupplierRepositoryError.notFound(supplierId)
        }

        let encryptedEmail: String
        let encryptedPhone: String
        let encryptedBank: String

        do {
            encryptedEmail = try crypto.encrypt(input.email)
            encryptedPhone = try crypto.encrypt(input.phone)
            encryptedBank  = try crypto.encrypt(input.bankInfo)
        } catch {
            throw SupplierRepositoryError.encryptionFailed(error.localizedDescription)
        }

        try realmManager.write { _ in
            supplier.name              = input.name
            supplier.contactName       = input.contactName
            supplier.encryptedEmail    = encryptedEmail
            supplier.encryptedPhone    = encryptedPhone
            supplier.encryptedBankInfo = encryptedBank
            supplier.address           = input.address
            supplier.paymentTerms      = input.paymentTerms
            supplier.creditLimit       = input.creditLimit
            supplier.tagSite           = input.tags.site
            supplier.tagDepartment     = input.tags.department
            supplier.tagConfidentiality  = input.tags.confidentiality
            supplier.tagRetentionClass   = input.tags.retentionClass
            supplier.updatedAt         = Date()
        }

        try auditLog.log(
            eventType:  "supplier_updated",
            actorId:    updatedById,
            targetId:   supplierId,
            targetType: "Supplier",
            metadata:   ["changeNote": changeNote]
        )
    }

    /// Updates the credit limit for a supplier, logging the change.
    func updateCreditLimit(supplierId: String, newLimit: Double, changedById: String) throws {
        guard let supplier = realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first else {
            throw SupplierRepositoryError.notFound(supplierId)
        }

        let oldLimit = supplier.creditLimit

        try realmManager.write { _ in
            supplier.creditLimit = newLimit
            supplier.updatedAt   = Date()
        }

        try auditLog.log(
            eventType:  "supplier_credit_limit_changed",
            actorId:    changedById,
            targetId:   supplierId,
            targetType: "Supplier",
            metadata:   ["oldLimit": String(format: "%.2f", oldLimit),
                         "newLimit": String(format: "%.2f", newLimit)]
        )
    }

    /// Adjusts the outstanding balance by `delta` (positive = increase, negative = decrease).
    func updateOutstandingBalance(supplierId: String, delta: Double) throws {
        guard let supplier = realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first else {
            throw SupplierRepositoryError.notFound(supplierId)
        }

        try realmManager.write { _ in
            supplier.outstandingBalance += delta
            supplier.updatedAt = Date()
        }
    }

    /// Throws `SupplierRepositoryError.creditLimitExceeded` when the order total would
    /// push the outstanding balance past the credit limit.
    func checkCreditAvailable(supplierId: String, orderTotal: Double) throws {
        guard let supplier = realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first else {
            throw SupplierRepositoryError.notFound(supplierId)
        }

        let available = supplier.creditLimit - supplier.outstandingBalance
        if orderTotal > available {
            throw SupplierRepositoryError.creditLimitExceeded(available: available,
                                                               requested: orderTotal)
        }
    }

    /// Sets the supplier status to inactive.
    func deactivate(supplierId: String) throws {
        guard let supplier = realmManager.realm.objects(Supplier.self)
            .filter("id == %@", supplierId).first else {
            throw SupplierRepositoryError.notFound(supplierId)
        }

        try realmManager.write { _ in
            supplier.status    = .inactive
            supplier.updatedAt = Date()
        }

        try auditLog.log(
            eventType:  "supplier_deactivated",
            actorId:    AuthService.shared.currentUserId,
            targetId:   supplierId,
            targetType: "Supplier",
            metadata:   [:]
        )
    }

    // MARK: - Reactive

    /// Emits the full supplier list and updates on every Realm change.
    func observeAll() -> Observable<[Supplier]> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }

            let results = self.realmManager.objects(Supplier.self)
                .sorted(byKeyPath: "name", ascending: true)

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
}
