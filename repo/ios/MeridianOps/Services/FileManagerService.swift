import Foundation

// MARK: - FileManagerError

enum FileManagerServiceError: Error, LocalizedError {
    case fileNotFound
    case cannotWrite(String)
    case cannotDelete(String)
    case insufficientSpace
    case cannotImport(String)

    var errorDescription: String? {
        switch self {
        case .fileNotFound:          return "File not found."
        case .cannotWrite(let r):    return "Cannot write file: \(r)"
        case .cannotDelete(let r):   return "Cannot delete file: \(r)"
        case .insufficientSpace:     return "Insufficient storage space."
        case .cannotImport(let r):   return "Cannot import file: \(r)"
        }
    }
}

// MARK: - FileManagerService

final class FileManagerService {

    static let shared = FileManagerService()
    private init() {}

    // MARK: - Directories

    var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var tempURL: URL {
        let url = documentsURL.appendingPathComponent("Temp", isDirectory: true)
        try? FileManager.default.createDirectory(at: url,
                                                  withIntermediateDirectories: true)
        return url
    }

    // MARK: - Save

    /// Saves `data` to `Documents/<filename>` and returns the file URL.
    func saveToDocuments(data: Data, filename: String) throws -> URL {
        let dest = documentsURL.appendingPathComponent(filename)
        do {
            try data.write(to: dest, options: [.atomic])
        } catch {
            throw FileManagerServiceError.cannotWrite(error.localizedDescription)
        }
        return dest
    }

    // MARK: - Secure Delete (3-pass overwrite)

    /// Overwrites the file three times with random data before deleting it,
    /// providing a basic defence against forensic recovery on NAND storage.
    ///
    /// Note: On modern iOS with hardware-encrypted SSDs, an instant delete of the
    /// AES key would be equally strong. The 3-pass approach is kept here to
    /// satisfy compliance requirements that mandate overwriting.
    func secureDelete(url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw FileManagerServiceError.fileNotFound
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize   = (attributes[.size] as? Int) ?? 0

        if fileSize > 0 {
            let bufferSize = min(fileSize, 4096)
            for _ in 0..<3 {
                var randomBytes = [UInt8](repeating: 0, count: bufferSize)
                _ = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
                var written = 0
                guard let handle = try? FileHandle(forWritingTo: url) else { continue }
                handle.seek(toFileOffset: 0)
                while written < fileSize {
                    let chunk = min(bufferSize, fileSize - written)
                    handle.write(Data(randomBytes.prefix(chunk)))
                    written += chunk
                }
                handle.synchronizeFile()
                try? handle.close()
            }
        }

        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw FileManagerServiceError.cannotDelete(error.localizedDescription)
        }
    }

    // MARK: - Import

    /// Copies a file from a security-scoped URL (Files app) into the app sandbox Temp directory.
    func importFile(from sourceURL: URL) throws -> URL {
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer { if didAccess { sourceURL.stopAccessingSecurityScopedResource() } }

        let destURL = tempURL.appendingPathComponent(sourceURL.lastPathComponent)

        // Remove any existing file at destination.
        if FileManager.default.fileExists(atPath: destURL.path) {
            try? FileManager.default.removeItem(at: destURL)
        }

        do {
            try FileManager.default.copyItem(at: sourceURL, to: destURL)
        } catch {
            throw FileManagerServiceError.cannotImport(error.localizedDescription)
        }

        return destURL
    }

    // MARK: - Clean Temp Files

    /// Deletes files in the Temp directory that are older than 14 days.
    /// - Returns: The number of files deleted.
    @discardableResult
    func cleanTempFiles() throws -> Int {
        let fm        = FileManager.default
        let cutoff    = Date().addingTimeInterval(-14 * 24 * 60 * 60)
        var deleted   = 0

        guard let contents = try? fm.contentsOfDirectory(
            at: tempURL,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        for url in contents {
            let vals        = try? url.resourceValues(forKeys: [.creationDateKey])
            let createdAt   = vals?.creationDate ?? Date()
            if createdAt < cutoff {
                try fm.removeItem(at: url)
                deleted += 1
            }
        }
        return deleted
    }

    // MARK: - File Size

    func fileSize(at url: URL) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs?[.size] as? Int64) ?? 0
    }

    // MARK: - Available Space

    func availableSpace() -> Int64 {
        let vals = try? FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return (vals?.volumeAvailableCapacityForImportantUsage).flatMap { Int64($0) } ?? 0
    }
}
