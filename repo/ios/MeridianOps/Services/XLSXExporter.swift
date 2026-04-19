import Foundation
import RealmSwift

// MARK: - XLSXExporter
// Writes Office Open XML (.xlsx) files using pure Foundation (no third-party libraries).
// Produces a valid ZIP archive with stored (uncompressed) entries for maximum compatibility.
final class XLSXExporter {

    static let shared = XLSXExporter()
    private let iso8601 = ISO8601DateFormatter()
    private init() {}

    // MARK: - Public Export Methods

    func exportCourses(filters: [String: String]?) throws -> Data {
        var query = RealmManager.shared.realm.objects(Course.self)
        if let status = filters?["status"]       { query = query.filter("status == %@", status) }
        if let authorId = filters?["authorId"]   { query = query.filter("authorId == %@", authorId) }
        if let site = filters?["tagSite"]        { query = query.filter("tagSite == %@", site) }
        if let dept = filters?["tagDepartment"]  { query = query.filter("tagDepartment == %@", dept) }

        let headers = ["id", "title", "description", "authorId", "status",
                       "currentVersion", "createdAt", "publishedAt", "archivedAt",
                       "tagSite", "tagDepartment", "tagConfidentiality", "tagRetentionClass"]
        let rows: [[String: String]] = Array(query).map { c in [
            "id": c.id, "title": c.title, "description": c.courseDescription,
            "authorId": c.authorId, "status": c.status.rawValue,
            "currentVersion": String(c.currentVersion),
            "createdAt": iso8601.string(from: c.createdAt),
            "publishedAt": c.publishedAt.map { iso8601.string(from: $0) } ?? "",
            "archivedAt": c.archivedAt.map { iso8601.string(from: $0) } ?? "",
            "tagSite": c.tagSite, "tagDepartment": c.tagDepartment,
            "tagConfidentiality": c.tagConfidentiality, "tagRetentionClass": c.tagRetentionClass
        ] }
        return toXLSX(rows: rows, headers: headers)
    }

    func exportClockIns(from fromDate: Date?, to toDate: Date?, filters: [String: String]?) throws -> Data {
        var query = RealmManager.shared.realm.objects(ClockIn.self)
        if let start = fromDate      { query = query.filter("submittedAt >= %@", start) }
        if let end   = toDate        { query = query.filter("submittedAt <= %@", end) }
        if let status = filters?["status"]       { query = query.filter("status == %@", status) }
        if let userId = filters?["userId"]       { query = query.filter("userId == %@", userId) }
        if let siteId = filters?["siteId"]       { query = query.filter("siteId == %@", siteId) }
        if let risk = filters?["riskLevel"]      { query = query.filter("riskLevel == %@", risk) }

        let headers = ["id", "userId", "submittedAt", "latitude", "longitude",
                       "geofenceResult", "ipAllowlistResult", "fingerprintMatch",
                       "timeDriftSeconds", "timeDriftFlagged", "violationCount",
                       "riskLevel", "status", "reviewerId", "reviewedAt",
                       "siteId", "tagSite", "tagDepartment"]
        let rows: [[String: String]] = Array(query).map { ci in [
            "id": ci.id, "userId": ci.userId,
            "submittedAt": iso8601.string(from: ci.submittedAt),
            "latitude": String(ci.latitude), "longitude": String(ci.longitude),
            "geofenceResult": ci.geofenceResult ? "true" : "false",
            "ipAllowlistResult": ci.ipAllowlistResult ? "true" : "false",
            "fingerprintMatch": ci.fingerprintMatch ? "true" : "false",
            "timeDriftSeconds": String(format: "%.2f", ci.timeDriftSeconds),
            "timeDriftFlagged": ci.timeDriftFlagged ? "true" : "false",
            "violationCount": String(ci.violationCount),
            "riskLevel": ci.riskLevel.rawValue, "status": ci.status.rawValue,
            "reviewerId": ci.reviewerId ?? "",
            "reviewedAt": ci.reviewedAt.map { iso8601.string(from: $0) } ?? "",
            "siteId": ci.siteId, "tagSite": ci.tagSite, "tagDepartment": ci.tagDepartment
        ] }
        return toXLSX(rows: rows, headers: headers)
    }

    func exportPurchaseOrders(from fromDate: Date?, to toDate: Date?, supplierId: String?) throws -> Data {
        var query = RealmManager.shared.realm.objects(PurchaseOrder.self)
        if let start = fromDate    { query = query.filter("createdAt >= %@", start) }
        if let end   = toDate      { query = query.filter("createdAt <= %@", end) }
        if let sid   = supplierId  { query = query.filter("supplierId == %@", sid) }

        let headers = ["id", "poNumber", "supplierId", "status", "totalAmount",
                       "createdById", "createdAt", "updatedAt", "expectedDelivery", "notes",
                       "tagSite", "tagDepartment", "tagConfidentiality", "tagRetentionClass"]
        let rows: [[String: String]] = Array(query).map { po in [
            "id": po.id, "poNumber": po.poNumber, "supplierId": po.supplierId,
            "status": po.status.rawValue, "totalAmount": String(format: "%.2f", po.totalAmount),
            "createdById": po.createdById, "createdAt": iso8601.string(from: po.createdAt),
            "updatedAt": iso8601.string(from: po.updatedAt),
            "expectedDelivery": po.expectedDelivery.map { iso8601.string(from: $0) } ?? "",
            "notes": po.notes, "tagSite": po.tagSite, "tagDepartment": po.tagDepartment,
            "tagConfidentiality": po.tagConfidentiality, "tagRetentionClass": po.tagRetentionClass
        ] }
        return toXLSX(rows: rows, headers: headers)
    }

    func exportSuppliers() throws -> Data {
        let suppliers = Array(RealmManager.shared.realm.objects(Supplier.self).sorted(byKeyPath: "name", ascending: true))
        let headers = ["id", "name", "contactName", "address",
                       "paymentTerms", "creditLimit", "outstandingBalance", "status",
                       "createdAt", "updatedAt",
                       "tagSite", "tagDepartment", "tagConfidentiality", "tagRetentionClass"]
        let rows: [[String: String]] = suppliers.map { s in [
            "id": s.id, "name": s.name, "contactName": s.contactName, "address": s.address,
            "paymentTerms": s.paymentTerms.rawValue,
            "creditLimit": String(format: "%.2f", s.creditLimit),
            "outstandingBalance": String(format: "%.2f", s.outstandingBalance),
            "status": s.status.rawValue, "createdAt": iso8601.string(from: s.createdAt),
            "updatedAt": iso8601.string(from: s.updatedAt),
            "tagSite": s.tagSite, "tagDepartment": s.tagDepartment,
            "tagConfidentiality": s.tagConfidentiality, "tagRetentionClass": s.tagRetentionClass
        ] }
        return toXLSX(rows: rows, headers: headers)
    }

    func exportAPReport(from fromDate: Date?, to toDate: Date?) throws -> Data {
        // SettlementService returns CSV data; re-parse to rows then write as XLSX.
        let csvData = SettlementService.shared.generateAPReport(from: fromDate, to: toDate)
        guard let csvString = String(data: csvData, encoding: .utf8) else { return toXLSX(rows: [], headers: []) }
        let lines = csvString.components(separatedBy: "\n").filter { !$0.isEmpty }
        guard !lines.isEmpty else { return toXLSX(rows: [], headers: []) }
        let headers = parseCSVLine(lines[0])
        let rows: [[String: String]] = lines.dropFirst().map { line in
            let values = parseCSVLine(line)
            var dict: [String: String] = [:]
            for (i, h) in headers.enumerated() { dict[h] = i < values.count ? values[i] : "" }
            return dict
        }
        return toXLSX(rows: rows, headers: headers)
    }

    // MARK: - Core XLSX Builder

    private func toXLSX(rows: [[String: String]], headers: [String]) -> Data {
        let entries: [(name: String, xml: String)] = [
            ("[Content_Types].xml",         contentTypesXML()),
            ("_rels/.rels",                 relsXML()),
            ("xl/workbook.xml",             workbookXML()),
            ("xl/_rels/workbook.xml.rels",  workbookRelsXML()),
            ("xl/styles.xml",               stylesXML()),
            ("xl/worksheets/sheet1.xml",    sheetXML(rows: rows, headers: headers)),
        ]
        return buildZIP(entries: entries.map { ($0.name, $0.xml.data(using: .utf8) ?? Data()) })
    }

    // MARK: - XML Generators

    private func contentTypesXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
          <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        </Types>
        """
    }

    private func relsXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """
    }

    private func workbookXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
                  xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            <sheet name="Sheet1" sheetId="1" r:id="rId1"/>
          </sheets>
        </workbook>
        """
    }

    private func workbookRelsXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
          <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
        </Relationships>
        """
    }

    private func stylesXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <fonts><font><sz val="11"/><name val="Calibri"/></font></fonts>
          <fills><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
          <borders><border><left/><right/><top/><bottom/><diagonal/></border></borders>
          <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
          <cellXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs>
        </styleSheet>
        """
    }

    private func sheetXML(rows: [[String: String]], headers: [String]) -> String {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
          <sheetData>
        """
        // Header row (row 1)
        xml += "\n    <row r=\"1\">"
        for (col, header) in headers.enumerated() {
            let ref = cellRef(col: col, row: 0)
            xml += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(xmlEscape(header))</t></is></c>"
        }
        xml += "</row>"
        // Data rows
        for (rowIdx, row) in rows.enumerated() {
            let rowNum = rowIdx + 2
            xml += "\n    <row r=\"\(rowNum)\">"
            for (col, header) in headers.enumerated() {
                let ref = cellRef(col: col, row: rowIdx + 1)
                let value = xmlEscape(row[header] ?? "")
                xml += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(value)</t></is></c>"
            }
            xml += "</row>"
        }
        xml += "\n  </sheetData>\n</worksheet>"
        return xml
    }

    // MARK: - ZIP Builder (stored, no compression)

    private func buildZIP(entries: [(name: String, data: Data)]) -> Data {
        var zip = Data()
        var centralDirectory = Data()
        var offsets: [UInt32] = []

        for entry in entries {
            guard let nameData = entry.name.data(using: .utf8) else { continue }
            let offset = UInt32(zip.count)
            offsets.append(offset)

            let crc = crc32(data: entry.data)
            let size = UInt32(entry.data.count)
            let nameLen = UInt16(nameData.count)

            // Local file header
            var local = Data()
            local.append(contentsOf: [0x50, 0x4B, 0x03, 0x04]) // signature
            local.append(contentsOf: uint16LE(20))              // version needed
            local.append(contentsOf: uint16LE(0))               // flags
            local.append(contentsOf: uint16LE(0))               // compression: stored
            local.append(contentsOf: uint16LE(0))               // mod time
            local.append(contentsOf: uint16LE(0))               // mod date
            local.append(contentsOf: uint32LE(crc))             // crc-32
            local.append(contentsOf: uint32LE(size))            // compressed size
            local.append(contentsOf: uint32LE(size))            // uncompressed size
            local.append(contentsOf: uint16LE(UInt16(nameLen))) // filename length
            local.append(contentsOf: uint16LE(0))               // extra field length
            local.append(nameData)
            local.append(entry.data)
            zip.append(local)

            // Central directory entry
            var cd = Data()
            cd.append(contentsOf: [0x50, 0x4B, 0x01, 0x02]) // signature
            cd.append(contentsOf: uint16LE(20))              // version made by
            cd.append(contentsOf: uint16LE(20))              // version needed
            cd.append(contentsOf: uint16LE(0))               // flags
            cd.append(contentsOf: uint16LE(0))               // compression: stored
            cd.append(contentsOf: uint16LE(0))               // mod time
            cd.append(contentsOf: uint16LE(0))               // mod date
            cd.append(contentsOf: uint32LE(crc))             // crc-32
            cd.append(contentsOf: uint32LE(size))            // compressed size
            cd.append(contentsOf: uint32LE(size))            // uncompressed size
            cd.append(contentsOf: uint16LE(UInt16(nameLen))) // filename length
            cd.append(contentsOf: uint16LE(0))               // extra field length
            cd.append(contentsOf: uint16LE(0))               // comment length
            cd.append(contentsOf: uint16LE(0))               // disk number start
            cd.append(contentsOf: uint16LE(0))               // internal attributes
            cd.append(contentsOf: uint32LE(0))               // external attributes
            cd.append(contentsOf: uint32LE(offset))          // local header offset
            cd.append(nameData)
            centralDirectory.append(cd)
        }

        let cdOffset = UInt32(zip.count)
        let cdSize   = UInt32(centralDirectory.count)
        let entryCount = UInt16(entries.count)
        zip.append(centralDirectory)

        // End of central directory record
        var eocd = Data()
        eocd.append(contentsOf: [0x50, 0x4B, 0x05, 0x06]) // signature
        eocd.append(contentsOf: uint16LE(0))               // disk number
        eocd.append(contentsOf: uint16LE(0))               // disk with CD start
        eocd.append(contentsOf: uint16LE(entryCount))      // entries on disk
        eocd.append(contentsOf: uint16LE(entryCount))      // total entries
        eocd.append(contentsOf: uint32LE(cdSize))          // central directory size
        eocd.append(contentsOf: uint32LE(cdOffset))        // central directory offset
        eocd.append(contentsOf: uint16LE(0))               // comment length
        zip.append(eocd)

        return zip
    }

    // MARK: - Helpers

    private func cellRef(col: Int, row: Int) -> String {
        var colStr = ""
        var c = col
        repeat {
            colStr = String(UnicodeScalar(UInt32(65 + (c % 26)))!) + colStr
            c = c / 26 - 1
        } while c >= 0
        return "\(colStr)\(row + 1)"
    }

    private func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private func uint16LE(_ v: UInt16) -> [UInt8] {
        [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)]
    }

    private func uint32LE(_ v: UInt32) -> [UInt8] {
        [UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)]
    }

    private func crc32(data: Data) -> UInt32 {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
            table[i] = c
        }
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }

    private func parseCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        var i = line.startIndex
        while i < line.endIndex {
            let ch = line[i]
            if ch == "\"" {
                let next = line.index(after: i)
                if inQuotes && next < line.endIndex && line[next] == "\"" {
                    current.append("\""); i = line.index(after: next); continue
                }
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                result.append(current); current = ""
            } else {
                current.append(ch)
            }
            i = line.index(after: i)
        }
        result.append(current)
        return result
    }
}
