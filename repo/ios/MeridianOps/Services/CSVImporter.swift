import Foundation

// MARK: - CSVImporterError

enum CSVImporterError: Error, LocalizedError {
    case fileNotReadable(String)
    case invalidEncoding
    case missingHeaders([String])
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .fileNotReadable(let r):  return "Cannot read CSV file: \(r)"
        case .invalidEncoding:         return "File encoding is not UTF-8."
        case .missingHeaders(let h):   return "Missing required headers: \(h.joined(separator: ", "))"
        case .saveFailed(let r):       return "Failed to save record: \(r)"
        }
    }
}

// MARK: - CSVImporter

final class CSVImporter {

    static let shared = CSVImporter()
    private init() {}

    // MARK: - Domain Importers

    /// Imports courses from a CSV file.
    /// Required columns: title, description, authorUsername, status
    func importCourses(from url: URL) throws -> (imported: Int, skipped: Int, errorFile: URL?) {
        let rows = try parseCSV(url: url)
        let required = ["title", "description", "authorUsername", "status"]
        try checkHeaders(rows: rows, required: required)

        var imported = 0
        var skipped  = 0
        var errorEntries: [(row: Int, values: [String], error: String)] = []
        let realm    = RealmManager.shared.realm
        let headers  = rows.first.map { Array($0.keys).sorted() } ?? required

        for (idx, row) in rows.enumerated() {
            let rowNum = idx + 2
            let title  = row["title"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty else {
                errorEntries.append((row: rowNum, values: rowValues(row, headers: headers), error: "title is empty"))
                skipped += 1
                continue
            }

            // Avoid duplicates by title.
            if realm.objects(Course.self).filter("title == %@", title).first != nil {
                skipped += 1
                continue
            }

            // Resolve author.
            let authorUsername = row["authorUsername"] ?? ""
            let author = realm.objects(User.self)
                .filter("username == %@", authorUsername).first

            let course           = Course()
            course.title         = title
            course.courseDescription = row["description"] ?? ""
            course.authorId      = author?.id ?? ""
            course.status        = CourseStatus(rawValue: row["status"] ?? "") ?? .draft
            course.createdAt     = Date()
            course.updatedAt     = Date()

            do {
                try RealmManager.shared.write { r in
                    r.add(course)
                }
                imported += 1
            } catch {
                errorEntries.append((row: rowNum, values: rowValues(row, headers: headers),
                                     error: error.localizedDescription))
                skipped += 1
            }
        }

        let errorFile = errorEntries.isEmpty
            ? nil
            : try? ImportValidator.shared.generateErrorFile(invalidRows: errorEntries,
                                                            originalHeaders: headers)
        return (imported, skipped, errorFile)
    }

    /// Imports suppliers from a CSV file.
    /// Required columns: name, contactName, email, paymentTerms, creditLimit
    func importSuppliers(from url: URL) throws -> (imported: Int, skipped: Int, errorFile: URL?) {
        let rows     = try parseCSV(url: url)
        let required = ["name", "contactName", "email", "paymentTerms", "creditLimit"]
        try checkHeaders(rows: rows, required: required)

        var imported = 0
        var skipped  = 0
        var errorEntries: [(row: Int, values: [String], error: String)] = []
        let realm    = RealmManager.shared.realm
        let headers  = rows.first.map { Array($0.keys).sorted() } ?? required
        let crypto   = CryptoService.shared

        for (idx, row) in rows.enumerated() {
            let rowNum = idx + 2
            let name   = row["name"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else {
                errorEntries.append((row: rowNum, values: rowValues(row, headers: headers), error: "name is empty"))
                skipped += 1
                continue
            }

            if realm.objects(Supplier.self).filter("name == %@", name).first != nil {
                skipped += 1
                continue
            }

            let creditLimit = Double(row["creditLimit"] ?? "25000") ?? 25000

            let supplier           = Supplier()
            supplier.name          = name
            supplier.contactName   = row["contactName"] ?? ""
            supplier.address       = row["address"] ?? ""
            supplier.paymentTerms  = PaymentTerms(rawValue: row["paymentTerms"] ?? "net30") ?? .net30
            supplier.creditLimit   = creditLimit
            supplier.status        = .active
            supplier.createdAt     = Date()
            supplier.updatedAt     = Date()

            // Encrypt PII fields.
            if let email = row["email"], !email.isEmpty {
                supplier.encryptedEmail = (try? crypto.encrypt(email)) ?? ""
            }
            if let phone = row["phone"], !phone.isEmpty {
                supplier.encryptedPhone = (try? crypto.encrypt(phone)) ?? ""
            }
            if let bank = row["bankInfo"], !bank.isEmpty {
                supplier.encryptedBankInfo = (try? crypto.encrypt(bank)) ?? ""
            }

            do {
                try RealmManager.shared.write { r in
                    r.add(supplier)
                }
                imported += 1
            } catch {
                errorEntries.append((row: rowNum, values: rowValues(row, headers: headers),
                                     error: error.localizedDescription))
                skipped += 1
            }
        }

        let errorFile = errorEntries.isEmpty
            ? nil
            : try? ImportValidator.shared.generateErrorFile(invalidRows: errorEntries,
                                                            originalHeaders: headers)
        return (imported, skipped, errorFile)
    }

    /// Imports users from a CSV file.
    /// Required columns: username, password, role, organizationalUnit
    func importUsers(from url: URL) throws -> (imported: Int, skipped: Int, errorFile: URL?) {
        let rows     = try parseCSV(url: url)
        let required = ["username", "password", "role", "organizationalUnit"]
        try checkHeaders(rows: rows, required: required)

        var imported = 0
        var skipped  = 0
        var errorEntries: [(row: Int, values: [String], error: String)] = []
        let headers  = rows.first.map { Array($0.keys).sorted() } ?? required

        for (idx, row) in rows.enumerated() {
            let rowNum   = idx + 2
            let username = row["username"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let password = row["password"] ?? ""
            let roleStr  = row["role"] ?? ""
            let ou       = row["organizationalUnit"] ?? ""

            guard !username.isEmpty, !password.isEmpty else {
                errorEntries.append((row: rowNum, values: rowValues(row, headers: headers),
                                     error: "username or password is empty"))
                skipped += 1
                continue
            }

            let role = UserRole(rawValue: roleStr) ?? .standardUser

            do {
                _ = try AuthService.shared.register(
                    username: username,
                    password: password,
                    role: role,
                    securityQuestions: [],
                    organizationalUnit: ou
                )
                imported += 1
            } catch AuthError.usernameAlreadyTaken {
                skipped += 1
            } catch {
                errorEntries.append((row: rowNum, values: rowValues(row, headers: headers),
                                     error: error.localizedDescription))
                skipped += 1
            }
        }

        let errorFile = errorEntries.isEmpty
            ? nil
            : try? ImportValidator.shared.generateErrorFile(invalidRows: errorEntries,
                                                            originalHeaders: headers)
        return (imported, skipped, errorFile)
    }

    // MARK: - CSV Parsing

    /// Parses a UTF-8 CSV file into an array of dictionaries keyed by header names.
    func parseCSV(url: URL) throws -> [[String: String]] {
        let raw: String
        do {
            raw = try String(contentsOf: url, encoding: .utf8)
        } catch {
            // Fallback to latin-1.
            guard let fallback = try? String(contentsOf: url, encoding: .isoLatin1) else {
                throw CSVImporterError.fileNotReadable(error.localizedDescription)
            }
            raw = fallback
        }

        let lines = splitLines(raw)
        guard !lines.isEmpty else { return [] }

        let headers = parseRow(lines[0])
        guard !headers.isEmpty else { return [] }

        var result: [[String: String]] = []
        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let values = parseRow(line)
            var dict: [String: String] = [:]
            for (i, header) in headers.enumerated() {
                dict[header] = i < values.count ? values[i] : ""
            }
            result.append(dict)
        }
        return result
    }

    // MARK: - CSV Writing

    /// Serialises an array of row dictionaries to CSV data.
    func writeCSV(rows: [[String: String]], headers: [String]) throws -> Data {
        var lines: [String] = [csvEscape(values: headers)]
        for row in rows {
            let values = headers.map { row[$0] ?? "" }
            lines.append(csvEscape(values: values))
        }
        return lines.joined(separator: "\n").data(using: .utf8) ?? Data()
    }

    // MARK: - Private Helpers

    private func checkHeaders(rows: [[String: String]], required: [String]) throws {
        guard let firstRow = rows.first else { return }
        let missing = required.filter { !firstRow.keys.contains($0) }
        guard missing.isEmpty else {
            throw CSVImporterError.missingHeaders(missing)
        }
    }

    private func rowValues(_ row: [String: String], headers: [String]) -> [String] {
        headers.map { row[$0] ?? "" }
    }

    private func splitLines(_ text: String) -> [String] {
        // Handle \r\n, \r, \n
        text.components(separatedBy: CharacterSet.newlines).filter { !$0.isEmpty }
    }

    /// RFC 4180-compliant CSV row parser supporting quoted fields.
    private func parseRow(_ line: String) -> [String] {
        var fields: [String] = []
        var current          = ""
        var inQuotes         = false
        var i                = line.startIndex

        while i < line.endIndex {
            let ch = line[i]
            if ch == "\"" {
                let next = line.index(after: i)
                if inQuotes && next < line.endIndex && line[next] == "\"" {
                    // Escaped double-quote.
                    current.append("\"")
                    i = line.index(after: next)
                    continue
                }
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                fields.append(current)
                current = ""
            } else {
                current.append(ch)
            }
            i = line.index(after: i)
        }
        fields.append(current)
        return fields
    }

    private func csvEscape(values: [String]) -> String {
        values.map { val in
            let needsQuoting = val.contains(",") || val.contains("\"") || val.contains("\n")
            let escaped      = val.replacingOccurrences(of: "\"", with: "\"\"")
            return needsQuoting ? "\"\(escaped)\"" : escaped
        }.joined(separator: ",")
    }
}
