import Foundation
import Compression

// MARK: - XLSXParser
// Parses Office Open XML (.xlsx) files using pure Foundation + Compression framework.
// XLSX files are ZIP archives; we scan the local file headers directly.
final class XLSXParser: NSObject {

    static let shared = XLSXParser()
    private override init() {}

    func parse(url: URL) throws -> [[String: String]] {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let bytes = [UInt8](data)

        // Extract entries from the ZIP
        var entries: [String: Data] = [:]
        var offset = 0
        while offset + 30 < bytes.count {
            // Local file header signature: PK\x03\x04
            if bytes[offset] == 0x50 && bytes[offset+1] == 0x4B &&
               bytes[offset+2] == 0x03 && bytes[offset+3] == 0x04 {

                let compressionMethod = Int(bytes[offset+8]) | (Int(bytes[offset+9]) << 8)
                let compressedSize = Int(bytes[offset+18]) | (Int(bytes[offset+19]) << 8) |
                                     (Int(bytes[offset+20]) << 16) | (Int(bytes[offset+21]) << 24)
                let uncompressedSize = Int(bytes[offset+22]) | (Int(bytes[offset+23]) << 8) |
                                       (Int(bytes[offset+24]) << 16) | (Int(bytes[offset+25]) << 24)
                let fileNameLength = Int(bytes[offset+26]) | (Int(bytes[offset+27]) << 8)
                let extraFieldLength = Int(bytes[offset+28]) | (Int(bytes[offset+29]) << 8)

                let fileNameStart = offset + 30
                let fileNameEnd = fileNameStart + fileNameLength
                guard fileNameEnd <= bytes.count else { break }

                let fileNameBytes = Array(bytes[fileNameStart..<fileNameEnd])
                let fileName = String(bytes: fileNameBytes, encoding: .utf8) ?? ""

                let dataStart = fileNameEnd + extraFieldLength
                let dataEnd = dataStart + compressedSize
                guard dataEnd <= bytes.count, compressedSize >= 0, uncompressedSize >= 0 else {
                    offset += 1
                    continue
                }

                let compressedData = Data(bytes[dataStart..<dataEnd])

                if fileName == "xl/sharedStrings.xml" || fileName == "xl/worksheets/sheet1.xml" {
                    if compressionMethod == 0 {
                        // Stored (no compression)
                        entries[fileName] = compressedData
                    } else if compressionMethod == 8 {
                        // Deflated — use Compression framework
                        if let decompressed = decompress(data: compressedData, uncompressedSize: uncompressedSize) {
                            entries[fileName] = decompressed
                        }
                    }
                }

                offset = dataEnd
            } else {
                offset += 1
            }
        }

        // Parse shared strings
        var sharedStrings: [String] = []
        if let ssData = entries["xl/sharedStrings.xml"] {
            sharedStrings = parseSharedStrings(data: ssData)
        }

        // Parse worksheet
        guard let wsData = entries["xl/worksheets/sheet1.xml"] else {
            return []
        }
        return parseWorksheet(data: wsData, sharedStrings: sharedStrings)
    }

    // MARK: - Decompression

    private func decompress(data: Data, uncompressedSize: Int) -> Data? {
        guard uncompressedSize > 0 else { return Data() }
        var result = Data(count: uncompressedSize)
        let written = result.withUnsafeMutableBytes { destPtr -> Int in
            data.withUnsafeBytes { srcPtr -> Int in
                guard let src = srcPtr.baseAddress, let dst = destPtr.baseAddress else { return 0 }
                return compression_decode_buffer(
                    dst.assumingMemoryBound(to: UInt8.self), uncompressedSize,
                    src.assumingMemoryBound(to: UInt8.self), data.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written > 0 else { return nil }
        return result.prefix(written)
    }

    // MARK: - Shared Strings Parser

    private func parseSharedStrings(data: Data) -> [String] {
        let parser = SharedStringsXMLParser()
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = parser
        xmlParser.parse()
        return parser.strings
    }

    // MARK: - Worksheet Parser

    private func parseWorksheet(data: Data, sharedStrings: [String]) -> [[String: String]] {
        let parser = WorksheetXMLParser(sharedStrings: sharedStrings)
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = parser
        xmlParser.parse()

        guard !parser.rows.isEmpty else { return [] }

        let headers = parser.rows[0]
        var result: [[String: String]] = []

        for rowIndex in 1..<parser.rows.count {
            let row = parser.rows[rowIndex]
            var dict: [String: String] = [:]
            for (colIndex, header) in headers.enumerated() {
                dict[header] = colIndex < row.count ? row[colIndex] : ""
            }
            result.append(dict)
        }

        return result
    }
}

// MARK: - SharedStringsXMLParser

private class SharedStringsXMLParser: NSObject, XMLParserDelegate {
    var strings: [String] = []
    private var currentText = ""
    private var inT = false

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        if elementName == "t" { inT = true; currentText = "" }
        else if elementName == "si" { currentText = "" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inT { currentText += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "t" { inT = false }
        else if elementName == "si" { strings.append(currentText) }
    }
}

// MARK: - WorksheetXMLParser

private class WorksheetXMLParser: NSObject, XMLParserDelegate {
    var rows: [[String]] = []
    private var currentRow: [String] = []
    private var currentValue = ""
    private var currentCellType = ""
    private var inV = false
    private var inIS = false
    private var inT = false
    private var inlineStringValue = ""
    let sharedStrings: [String]

    init(sharedStrings: [String]) {
        self.sharedStrings = sharedStrings
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "row":
            currentRow = []
        case "c":
            currentCellType = attributeDict["t"] ?? ""
            currentValue = ""
            inlineStringValue = ""
        case "v":
            inV = true; currentValue = ""
        case "is":
            inIS = true
        case "t" where inIS:
            inT = true; inlineStringValue = ""
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inV { currentValue += string }
        else if inT { inlineStringValue += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "v":
            inV = false
        case "t" where inIS:
            inT = false
        case "is":
            inIS = false
        case "c":
            let cellValue: String
            if currentCellType == "s" {
                // Shared string reference
                if let idx = Int(currentValue), idx < sharedStrings.count {
                    cellValue = sharedStrings[idx]
                } else {
                    cellValue = currentValue
                }
            } else if currentCellType == "inlineStr" {
                cellValue = inlineStringValue
            } else {
                cellValue = currentValue
            }
            currentRow.append(cellValue)
        case "row":
            if !currentRow.isEmpty { rows.append(currentRow) }
        default: break
        }
    }
}
