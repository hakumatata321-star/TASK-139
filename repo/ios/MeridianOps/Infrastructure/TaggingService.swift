import Foundation
import RealmSwift

// MARK: - TagSet

struct TagSet: Equatable {
    var site: String            = ""
    var department: String      = ""
    var confidentiality: String = "Internal"
    var retentionClass: String  = "Operational"

    var isEmpty: Bool {
        site.isEmpty && department.isEmpty
    }

    func isSubset(of course: Course) -> Bool {
        if !site.isEmpty && course.tagSite != site { return false }
        if !department.isEmpty && course.tagDepartment != department { return false }
        if !confidentiality.isEmpty && course.tagConfidentiality != confidentiality { return false }
        if !retentionClass.isEmpty && course.tagRetentionClass != retentionClass { return false }
        return true
    }
}

// MARK: - TaggingService

final class TaggingService {
    static let shared = TaggingService()
    private init() {}

    // MARK: - Default Values

    static let defaultConfidentialityValues = ["Public", "Internal", "Confidential", "Restricted"]
    static let defaultRetentionValues       = ["Operational", "Regulated", "Permanent"]

    // MARK: - Query

    /// Returns all active `value` strings for the given `TagCategory`.
    func values(for category: TagCategory) -> [String] {
        return RealmManager.shared
            .objects(TagDefinition.self)
            .filter("category == %@ AND isActive == true", category.rawValue)
            .sorted(byKeyPath: "displayName", ascending: true)
            .map { $0.value }
    }

    // MARK: - Mutation

    /// Adds a new tag definition. Silently ignores duplicates (same category + value).
    func addTag(category: TagCategory, value: String, displayName: String) throws {
        // Check for an existing entry to avoid duplicates.
        let existing = RealmManager.shared
            .objects(TagDefinition.self)
            .filter("category == %@ AND value == %@", category.rawValue, value)
            .first

        guard existing == nil else { return }

        let tag          = TagDefinition()
        tag.id           = UUID().uuidString
        tag.category     = category
        tag.value        = value
        tag.displayName  = displayName
        tag.isActive     = true
        tag.createdAt    = Date()

        try RealmManager.shared.write { realm in
            realm.add(tag)
        }
    }

    // MARK: - Seeding

    /// Inserts the built-in confidentiality and retention tags if they are not
    /// already present. Safe to call multiple times (idempotent).
    func seedDefaultTags() throws {
        for value in TaggingService.defaultConfidentialityValues {
            try addTag(category: .confidentiality,
                       value: value,
                       displayName: value)
        }

        for value in TaggingService.defaultRetentionValues {
            try addTag(category: .retentionClass,
                       value: value,
                       displayName: value)
        }
    }
}
