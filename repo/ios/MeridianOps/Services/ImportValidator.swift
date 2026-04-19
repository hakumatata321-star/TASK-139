import Foundation
import PDFKit

// MARK: - ImportFormat

enum ImportFormat {
    case csv
    case xlsx
    case pdf
}

// MARK: - ImportError

enum ImportError: Error, LocalizedError {
    case invalidFormat(String)
    case missingRequiredColumn(String)
    case rowCountExceeded(Int)          // > 50 000
    case fileSizeTooLarge
    case typeValidationFailed(row: Int, column: String, expected: String)
    case duplicateFingerprint(row: Int, fingerprint: String)

    var errorDescription: String? {
        switch self {
        case .invalidFormat(let r):
            return "Invalid format: \(r)"
        case .missingRequiredColumn(let col):
            return "Missing required column: \(col)"
        case .rowCountExceeded(let limit):
            return "Row count exceeds limit of \(limit)."
        case .fileSizeTooLarge:
            return "File size exceeds the maximum allowed limit."
        case .typeValidationFailed(let row, let col, let expected):
            return "Row \(row), column '\(col)': expected \(expected)."
        case .duplicateFingerprint(let row, let fp):
            return "Row \(row): duplicate fingerprint \(fp)."
        }
    }
}

// MARK: - ImportValidationResult

struct ImportValidationResult {
    let format: ImportFormat
    let rowCount: Int
    let validRows: Int
    let invalidRows: [(row: Int, error: String)]
    let duplicateRows: [(row: Int, fingerprint: String)]
}

// MARK: - ImportValidator

final class ImportValidator {

    static let shared = ImportValidator()
    let maxRows = 50_000
    let maxFileSize: Int64 = 50 * 1024 * 1024  // 50 MB

    private init() {}

    // MARK: - Validate

    /// Validates a CSV or XLSX file for required columns, row count, file size,
    /// type rules, and duplicate fingerprints.
    func validate(fileURL: URL,
                  requiredColumns: [String],
                  typeRules: [String: String]) throws -> ImportValidationResult {

        // 1. Check file size.
        let fileSz = FileManagerService.shared.fileSize(at: fileURL)
        guard fileSz <= maxFileSize else {
            throw ImportError.fileSizeTooLarge
        }

        // 2. Detect format.
        let ext    = fileURL.pathExtension.lowercased()
        let format: ImportFormat
        switch ext {
        case "csv":  format = .csv
        case "xlsx": format = .xlsx
        case "pdf":  format = .pdf
        default:     throw ImportError.invalidFormat("Unsupported extension '\(ext)'. Use .csv, .xlsx, or .pdf.")
        }

        // 3. Parse rows.
        let rows: [[String: String]]
        switch format {
        case .csv:
            rows = try CSVImporter.shared.parseCSV(url: fileURL)
        case .xlsx:
            rows = try XLSXParser.shared.parse(url: fileURL)
        case .pdf:
            guard let document = PDFDocument(url: fileURL) else {
                throw ImportError.invalidFormat("Could not open PDF file.")
            }
            var text = ""
            for i in 0 ..< document.pageCount {
                text += document.page(at: i)?.string ?? ""
                text += "\n"
            }
            rows = try CSVImporter.shared.parseCSVString(text)
        }

        // 4. Row count check.
        guard rows.count <= maxRows else {
            throw ImportError.rowCountExceeded(maxRows)
        }

        // 5. Required column check (against first row's keys).
        if let firstRow = rows.first {
            for col in requiredColumns {
                guard firstRow.keys.contains(col) else {
                    throw ImportError.missingRequiredColumn(col)
                }
            }
        }

        // 6. Per-row validation.
        var invalidRows: [(row: Int, error: String)] = []
        var duplicateRows: [(row: Int, fingerprint: String)] = []
        var seenFingerprints: [String: Int] = [:]
        var validCount = 0

        for (index, row) in rows.enumerated() {
            let rowNumber = index + 2  // 1-based, +1 for header
            var rowError: String? = nil

            // Type validation.
            for (column, expectedType) in typeRules {
                guard let value = row[column] else { continue }
                if !typeCheck(value: value, expectedType: expectedType) {
                    rowError = "Column '\(column)': expected \(expectedType), got '\(value)'"
                    break
                }
            }

            if let err = rowError {
                invalidRows.append((row: rowNumber, error: err))
                continue
            }

            // Fingerprint deduplication.
            let fp = fingerprint(for: row)
            if let priorRow = seenFingerprints[fp] {
                duplicateRows.append((row: rowNumber, fingerprint: fp))
                // Also mark the first occurrence as duplicate if not already.
                if !duplicateRows.contains(where: { $0.row == priorRow }) {
                    duplicateRows.append((row: priorRow, fingerprint: fp))
                }
            } else {
                seenFingerprints[fp] = rowNumber
                validCount += 1
            }
        }

        // Subtract duplicates from valid count.
        let uniqueValidCount = max(0, validCount - duplicateRows.filter { $0.row >= 2 }.count / 2)

        return ImportValidationResult(
            format: format,
            rowCount: rows.count,
            validRows: uniqueValidCount,
            invalidRows: invalidRows,
            duplicateRows: duplicateRows
        )
    }

    // MARK: - Fingerprint

    /// Computes a SHA-256 fingerprint over the sorted key=value pairs of a row,
    /// used for deduplication detection.
    func fingerprint(for row: [String: String]) -> String {
        let sorted    = row.sorted { $0.key < $1.key }
        let canonical = sorted
            .map { "\($0.key)=\($0.value.trimmingCharacters(in: .whitespacesAndNewlines))" }
            .joined(separator: "|")
        return CryptoService.sha256(canonical)
    }

    // MARK: - Error File Generator

    /// Generates a CSV file listing all invalid rows with their error messages.
    func generateErrorFile(invalidRows: [(row: Int, values: [String], error: String)],
                           originalHeaders: [String]) throws -> URL {
        var headers = originalHeaders
        headers.append("_error")

        var lines: [String] = [csvRow(values: headers)]

        for entry in invalidRows {
            var vals = entry.values
            vals.append(entry.error)
            lines.append(csvRow(values: vals))
        }

        let csvData = lines.joined(separator: "\n").data(using: .utf8) ?? Data()
        let filename = "import_errors_\(Int(Date().timeIntervalSince1970)).csv"
        return try FileManagerService.shared.saveToDocuments(data: csvData, filename: filename)
    }

    // MARK: - Private Helpers

    private func typeCheck(value: String, expectedType: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch expectedType.lowercased() {
        case "int", "integer":
            return Int(trimmed) != nil
        case "double", "float", "number":
            return Double(trimmed) != nil
        case "bool", "boolean":
            let lower = trimmed.lowercased()
            return ["true", "false", "1", "0", "yes", "no"].contains(lower)
        case "date":
            let fmts = [
                "yyyy-MM-dd", "MM/dd/yyyy", "dd/MM/yyyy",
                "yyyy-MM-dd'T'HH:mm:ssZ"
            ]
            for fmt in fmts {
                let df = DateFormatter()
                df.dateFormat = fmt
                df.locale = Locale(identifier: "en_US_POSIX")
                if df.date(from: trimmed) != nil { return true }
            }
            return false
        case "email":
            let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#
            return trimmed.range(of: pattern, options: .regularExpression) != nil
        case "string", "text", "":
            return true  // any value is valid for string
        default:
            return true  // unknown type rule — permissive
        }
    }

    private func csvRow(values: [String]) -> String {
        values.map { val in
            let escaped = val.replacingOccurrences(of: "\"", with: "\"\"")
            return val.contains(",") || val.contains("\"") || val.contains("\n")
                ? "\"\(escaped)\"" : escaped
        }.joined(separator: ",")
    }
}
