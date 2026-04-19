import Foundation
import RealmSwift

// MARK: - CSVExporter

final class CSVExporter {

    static let shared = CSVExporter()
    private init() {}

    private let iso8601 = ISO8601DateFormatter()

    // MARK: - Courses

    /// Exports all `Course` objects (optionally filtered) as CSV.
    /// Supported filter keys: status, authorId, tagSite, tagDepartment
    func exportCourses(filters: [String: String]?) throws -> Data {
        var query = RealmManager.shared.realm.objects(Course.self)

        if let status = filters?["status"] {
            query = query.filter("status == %@", status)
        }
        if let authorId = filters?["authorId"] {
            query = query.filter("authorId == %@", authorId)
        }
        if let site = filters?["tagSite"] {
            query = query.filter("tagSite == %@", site)
        }
        if let dept = filters?["tagDepartment"] {
            query = query.filter("tagDepartment == %@", dept)
        }

        let headers = [
            "id", "title", "description", "authorId", "status",
            "currentVersion", "createdAt", "publishedAt", "archivedAt",
            "tagSite", "tagDepartment", "tagConfidentiality", "tagRetentionClass"
        ]

        let rows: [[String: String]] = Array(query).map { c in
            [
                "id":                  c.id,
                "title":               c.title,
                "description":         c.courseDescription,
                "authorId":            c.authorId,
                "status":              c.status.rawValue,
                "currentVersion":      String(c.currentVersion),
                "createdAt":           iso8601.string(from: c.createdAt),
                "publishedAt":         c.publishedAt.map { iso8601.string(from: $0) } ?? "",
                "archivedAt":          c.archivedAt.map { iso8601.string(from: $0) } ?? "",
                "tagSite":             c.tagSite,
                "tagDepartment":       c.tagDepartment,
                "tagConfidentiality":  c.tagConfidentiality,
                "tagRetentionClass":   c.tagRetentionClass
            ]
        }

        return toCSV(rows: rows, headers: headers)
    }

    // MARK: - Clock-Ins

    /// Exports `ClockIn` records within an optional date range and filter set as CSV.
    /// Supported filter keys: status, userId, siteId, riskLevel
    func exportClockIns(from fromDate: Date?,
                        to toDate: Date?,
                        filters: [String: String]?) throws -> Data {

        var query = RealmManager.shared.realm.objects(ClockIn.self)

        if let start = fromDate { query = query.filter("submittedAt >= %@", start) }
        if let end   = toDate   { query = query.filter("submittedAt <= %@", end)   }
        if let status    = filters?["status"]    { query = query.filter("status == %@", status) }
        if let userId    = filters?["userId"]    { query = query.filter("userId == %@", userId) }
        if let siteId    = filters?["siteId"]    { query = query.filter("siteId == %@", siteId) }
        if let riskLevel = filters?["riskLevel"] { query = query.filter("riskLevel == %@", riskLevel) }

        let headers = [
            "id", "userId", "submittedAt", "latitude", "longitude",
            "geofenceResult", "ipAllowlistResult", "fingerprintMatch",
            "timeDriftSeconds", "timeDriftFlagged", "violationCount",
            "riskLevel", "status", "reviewerId", "reviewedAt",
            "siteId", "tagSite", "tagDepartment"
        ]

        let rows: [[String: String]] = Array(query).map { ci in
            [
                "id":                  ci.id,
                "userId":              ci.userId,
                "submittedAt":         iso8601.string(from: ci.submittedAt),
                "latitude":            String(ci.latitude),
                "longitude":           String(ci.longitude),
                "geofenceResult":      ci.geofenceResult ? "true" : "false",
                "ipAllowlistResult":   ci.ipAllowlistResult ? "true" : "false",
                "fingerprintMatch":    ci.fingerprintMatch ? "true" : "false",
                "timeDriftSeconds":    String(format: "%.2f", ci.timeDriftSeconds),
                "timeDriftFlagged":    ci.timeDriftFlagged ? "true" : "false",
                "violationCount":      String(ci.violationCount),
                "riskLevel":           ci.riskLevel.rawValue,
                "status":              ci.status.rawValue,
                "reviewerId":          ci.reviewerId ?? "",
                "reviewedAt":          ci.reviewedAt.map { iso8601.string(from: $0) } ?? "",
                "siteId":              ci.siteId,
                "tagSite":             ci.tagSite,
                "tagDepartment":       ci.tagDepartment
            ]
        }

        return toCSV(rows: rows, headers: headers)
    }

    // MARK: - Purchase Orders

    /// Exports `PurchaseOrder` records as CSV, optionally filtered by date range and supplier.
    func exportPurchaseOrders(from fromDate: Date?,
                              to toDate: Date?,
                              supplierId: String?) throws -> Data {

        var query = RealmManager.shared.realm.objects(PurchaseOrder.self)

        if let start = fromDate    { query = query.filter("createdAt >= %@", start) }
        if let end   = toDate      { query = query.filter("createdAt <= %@", end) }
        if let sid   = supplierId  { query = query.filter("supplierId == %@", sid) }

        let headers = [
            "id", "poNumber", "supplierId", "status", "totalAmount",
            "createdById", "createdAt", "updatedAt", "expectedDelivery", "notes",
            "tagSite", "tagDepartment", "tagConfidentiality", "tagRetentionClass"
        ]

        let rows: [[String: String]] = Array(query).map { po in
            [
                "id":                 po.id,
                "poNumber":           po.poNumber,
                "supplierId":         po.supplierId,
                "status":             po.status.rawValue,
                "totalAmount":        String(format: "%.2f", po.totalAmount),
                "createdById":        po.createdById,
                "createdAt":          iso8601.string(from: po.createdAt),
                "updatedAt":          iso8601.string(from: po.updatedAt),
                "expectedDelivery":   po.expectedDelivery.map { iso8601.string(from: $0) } ?? "",
                "notes":              po.notes,
                "tagSite":            po.tagSite,
                "tagDepartment":      po.tagDepartment,
                "tagConfidentiality": po.tagConfidentiality,
                "tagRetentionClass":  po.tagRetentionClass
            ]
        }

        return toCSV(rows: rows, headers: headers)
    }

    // MARK: - Suppliers

    /// Exports all `Supplier` records as CSV.
    /// PII (email, phone, bankInfo) is NOT included in the export.
    func exportSuppliers() throws -> Data {
        let suppliers = Array(
            RealmManager.shared.realm
                .objects(Supplier.self)
                .sorted(byKeyPath: "name", ascending: true)
        )

        let headers = [
            "id", "name", "contactName", "address",
            "paymentTerms", "creditLimit", "outstandingBalance", "status",
            "createdAt", "updatedAt",
            "tagSite", "tagDepartment", "tagConfidentiality", "tagRetentionClass"
        ]

        let rows: [[String: String]] = suppliers.map { s in
            [
                "id":                 s.id,
                "name":               s.name,
                "contactName":        s.contactName,
                "address":            s.address,
                "paymentTerms":       s.paymentTerms.rawValue,
                "creditLimit":        String(format: "%.2f", s.creditLimit),
                "outstandingBalance": String(format: "%.2f", s.outstandingBalance),
                "status":             s.status.rawValue,
                "createdAt":          iso8601.string(from: s.createdAt),
                "updatedAt":          iso8601.string(from: s.updatedAt),
                "tagSite":            s.tagSite,
                "tagDepartment":      s.tagDepartment,
                "tagConfidentiality": s.tagConfidentiality,
                "tagRetentionClass":  s.tagRetentionClass
            ]
        }

        return toCSV(rows: rows, headers: headers)
    }

    // MARK: - AP Reconciliation Report

    /// Exports the AP reconciliation report (delegates to SettlementService).
    func exportAPReport(from fromDate: Date?, to toDate: Date?) throws -> Data {
        return SettlementService.shared.generateAPReport(from: fromDate, to: toDate)
    }

    // MARK: - Generic Serialiser

    /// Converts an array of row dictionaries to a UTF-8 encoded CSV `Data` blob.
    private func toCSV(rows: [[String: String]], headers: [String]) -> Data {
        var lines: [String] = [escapeRow(values: headers)]
        for row in rows {
            let values = headers.map { row[$0] ?? "" }
            lines.append(escapeRow(values: values))
        }
        return lines.joined(separator: "\n").data(using: .utf8) ?? Data()
    }

    private func escapeRow(values: [String]) -> String {
        values.map { val in
            let needsQuoting = val.contains(",") || val.contains("\"") || val.contains("\n") || val.contains("\r")
            let escaped      = val.replacingOccurrences(of: "\"", with: "\"\"")
            return needsQuoting ? "\"\(escaped)\"" : escaped
        }.joined(separator: ",")
    }
}
