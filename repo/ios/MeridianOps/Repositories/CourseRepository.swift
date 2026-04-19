import Foundation
import RealmSwift
import RxSwift

// MARK: - Repository Errors

enum CourseRepositoryError: Error, LocalizedError {
    case notFound(String)
    case invalidStatusTransition(from: CourseStatus, to: CourseStatus)
    case unauthorized(String)
    case chapterNotFound(String)
    case resourceNotFound(String)
    case serializationFailed

    var errorDescription: String? {
        switch self {
        case .notFound(let id):
            return "Course not found: \(id)"
        case .invalidStatusTransition(let from, let to):
            return "Cannot transition course from '\(from.rawValue)' to '\(to.rawValue)'."
        case .unauthorized(let reason):
            return "Unauthorized: \(reason)"
        case .chapterNotFound(let id):
            return "Chapter not found: \(id)"
        case .resourceNotFound(let id):
            return "Resource not found: \(id)"
        case .serializationFailed:
            return "Failed to serialize course snapshot."
        }
    }
}

// MARK: - CourseRepository

final class CourseRepository {

    static let shared = CourseRepository()
    private let realmManager = RealmManager.shared
    private let auditLog = AuditLogService.shared
    private init() {}

    // MARK: - CRUD

    /// Creates a new course in draft status and persists it.
    func create(title: String,
                description: String,
                authorId: String,
                releaseRoles: [String],
                releaseOUs: [String],
                tags: TagSet) throws -> Course {

        let course = Course()
        course.id                  = UUID().uuidString
        course.title               = title
        course.courseDescription   = description
        course.authorId            = authorId
        course.status              = .draft
        course.currentVersion      = 1
        course.createdAt           = Date()
        course.updatedAt           = Date()
        course.tagSite             = tags.site
        course.tagDepartment       = tags.department
        course.tagConfidentiality  = tags.confidentiality
        course.tagRetentionClass   = tags.retentionClass

        for role in releaseRoles { course.releaseRoles.append(role) }
        for ou in releaseOUs     { course.releaseOUs.append(ou)     }

        try realmManager.write { realm in
            realm.add(course)
        }

        try auditLog.log(
            eventType:  "course_created",
            actorId:    authorId,
            targetId:   course.id,
            targetType: "Course",
            metadata:   ["title": title, "status": CourseStatus.draft.rawValue]
        )

        return course
    }

    /// Returns the course with the given primary key, or nil if not found.
    func getById(_ id: String) -> Course? {
        return realmManager.realm.objects(Course.self).filter("id == %@", id).first
    }

    /// Returns all courses visible to the requesting user based on role and OU.
    ///
    /// Administrators see every course regardless of status.
    /// Content editors see every course in their OU.
    /// Standard users see only published courses whose releaseRoles and releaseOUs
    /// include their own role/OU.
    func getAll(forUserId: String,
                role: UserRole,
                ou: String,
                status: CourseStatus?) -> [Course] {

        var results = realmManager.objects(Course.self)

        if let s = status {
            results = results.filter("status == %@", s.rawValue)
        }

        let all = Array(results.sorted(byKeyPath: "updatedAt", ascending: false))

        switch role {
        case .administrator:
            return all

        case .contentEditor:
            return all.filter { course in
                course.releaseOUs.contains(ou) || course.authorId == forUserId
            }

        case .standardUser:
            return all.filter { course in
                course.status == .published &&
                course.releaseRoles.contains(UserRole.standardUser.rawValue) &&
                course.releaseOUs.contains(ou)
            }
        }
    }

    /// Updates mutable fields of an existing course and bumps `updatedAt`.
    func update(_ courseId: String,
                title: String?,
                description: String?,
                releaseRoles: [String]?,
                releaseOUs: [String]?,
                changeNote: String,
                updatedById: String) throws {

        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }

        try realmManager.write { _ in
            if let t = title       { course.title             = t }
            if let d = description { course.courseDescription = d }

            if let roles = releaseRoles {
                course.releaseRoles.removeAll()
                for r in roles { course.releaseRoles.append(r) }
            }
            if let ous = releaseOUs {
                course.releaseOUs.removeAll()
                for ou in ous { course.releaseOUs.append(ou) }
            }
            course.updatedAt = Date()
        }

        try auditLog.log(
            eventType:  "course_updated",
            actorId:    updatedById,
            targetId:   courseId,
            targetType: "Course",
            metadata:   ["changeNote": changeNote]
        )
    }

    // MARK: - Status Transitions

    /// Transitions a draft course to published status.
    func publish(_ courseId: String, byUserId: String, userRole: UserRole) throws {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }
        guard canEdit(courseId: courseId, userId: byUserId, userRole: userRole) else {
            throw CourseRepositoryError.unauthorized("Only the course author or an administrator can publish.")
        }
        guard course.status == .draft else {
            throw CourseRepositoryError.invalidStatusTransition(from: course.status, to: .published)
        }

        try realmManager.write { _ in
            course.status      = .published
            course.publishedAt = Date()
            course.updatedAt   = Date()
        }

        try auditLog.log(
            eventType:  "course_published",
            actorId:    byUserId,
            targetId:   courseId,
            targetType: "Course",
            metadata:   [:]
        )
    }

    /// Transitions a published course to archived status.
    func archive(_ courseId: String, byUserId: String, userRole: UserRole) throws {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }
        guard canEdit(courseId: courseId, userId: byUserId, userRole: userRole) else {
            throw CourseRepositoryError.unauthorized("Only the course author or an administrator can archive.")
        }
        guard course.status == .published else {
            throw CourseRepositoryError.invalidStatusTransition(from: course.status, to: .archived)
        }

        try realmManager.write { _ in
            course.status     = .archived
            course.archivedAt = Date()
            course.updatedAt  = Date()
        }

        try auditLog.log(
            eventType:  "course_archived",
            actorId:    byUserId,
            targetId:   courseId,
            targetType: "Course",
            metadata:   [:]
        )
    }

    // MARK: - Authorization

    /// Returns true when the user is the course author or an administrator.
    func canEdit(courseId: String, userId: String, userRole: UserRole) -> Bool {
        if userRole == .administrator { return true }
        guard let course = getById(courseId) else { return false }
        return course.authorId == userId
    }

    // MARK: - Chapter Management

    /// Appends a new chapter to the course at the specified position.
    /// Returns the new chapter's id.
    func addChapter(to courseId: String, title: String, position: Int) throws -> String {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }

        let chapter = Chapter()
        chapter.id        = UUID().uuidString
        chapter.title     = title
        chapter.position  = position
        chapter.createdAt = Date()

        try realmManager.write { _ in
            course.chapters.append(chapter)
            course.updatedAt = Date()
        }

        return chapter.id
    }

    /// Updates the title of an existing chapter.
    func updateChapter(courseId: String, chapterId: String, title: String) throws {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }
        guard let chapter = course.chapters.first(where: { $0.id == chapterId }) else {
            throw CourseRepositoryError.chapterNotFound(chapterId)
        }

        try realmManager.write { _ in
            chapter.title    = title
            course.updatedAt = Date()
        }
    }

    /// Reorders chapters by reassigning `position` values according to the supplied id order.
    func reorderChapters(courseId: String, orderedChapterIds: [String]) throws {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }

        try realmManager.write { _ in
            for (index, chapterId) in orderedChapterIds.enumerated() {
                if let chapter = course.chapters.first(where: { $0.id == chapterId }) {
                    chapter.position = index
                }
            }
            course.updatedAt = Date()
        }
    }

    // MARK: - Resource Management

    /// Adds a resource to the specified chapter of a course.
    /// Returns the new resource's id.
    func addResource(toCourse courseId: String,
                     chapterId: String,
                     title: String,
                     type: ResourceType,
                     filePath: String?,
                     urlReference: String?) throws -> String {

        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }
        guard let chapter = course.chapters.first(where: { $0.id == chapterId }) else {
            throw CourseRepositoryError.chapterNotFound(chapterId)
        }

        let resource = Resource()
        resource.id           = UUID().uuidString
        resource.title        = title
        resource.type         = type
        resource.filePath     = filePath ?? ""
        resource.urlReference = urlReference ?? ""
        resource.position     = chapter.resources.count
        resource.createdAt    = Date()

        try realmManager.write { _ in
            chapter.resources.append(resource)
            course.updatedAt = Date()
        }

        return resource.id
    }

    /// Removes a resource from a chapter.
    func deleteResource(courseId: String, chapterId: String, resourceId: String) throws {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }
        guard let chapter = course.chapters.first(where: { $0.id == chapterId }) else {
            throw CourseRepositoryError.chapterNotFound(chapterId)
        }
        guard let resourceIndex = chapter.resources.firstIndex(where: { $0.id == resourceId }) else {
            throw CourseRepositoryError.resourceNotFound(resourceId)
        }

        try realmManager.write { _ in
            chapter.resources.remove(at: resourceIndex)
            course.updatedAt = Date()
        }
    }

    // MARK: - Version History

    /// Saves a full JSON snapshot of the course as a new CourseVersion record.
    func createVersionSnapshot(courseId: String, changeNote: String, authorId: String) throws {
        guard let course = getById(courseId) else {
            throw CourseRepositoryError.notFound(courseId)
        }

        let json = snapshotJSON(course: course)
        let nextVersion = course.currentVersion + 1

        let version = CourseVersion()
        version.id          = UUID().uuidString
        version.courseId    = courseId
        version.version     = nextVersion
        version.authorId    = authorId
        version.changeNote  = changeNote
        version.snapshotJSON = json
        version.createdAt   = Date()

        try realmManager.write { realm in
            realm.add(version)
            course.currentVersion = nextVersion
            course.updatedAt      = Date()
        }

        try auditLog.log(
            eventType:  "course_version_snapshot",
            actorId:    authorId,
            targetId:   courseId,
            targetType: "Course",
            metadata:   ["version": String(nextVersion), "changeNote": changeNote]
        )
    }

    /// Returns all version snapshots for the given course, ordered oldest-first.
    func getVersionHistory(courseId: String) -> [CourseVersion] {
        return Array(
            realmManager.objects(CourseVersion.self)
                .filter("courseId == %@", courseId)
                .sorted(byKeyPath: "version", ascending: true)
        )
    }

    // MARK: - Progress Tracking

    /// Creates or updates a ResourceProgress record for a user/course/resource combination.
    func updateProgress(userId: String,
                        courseId: String,
                        resourceId: String,
                        playbackPosition: Double,
                        isCompleted: Bool) throws {

        let realm = realmManager.realm
        let existing = realm.objects(ResourceProgress.self)
            .filter("userId == %@ AND courseId == %@ AND resourceId == %@",
                    userId, courseId, resourceId)
            .first

        if let progress = existing {
            try realmManager.write { _ in
                progress.playbackPosition = playbackPosition
                progress.isCompleted      = isCompleted
                if isCompleted && progress.completedAt == nil {
                    progress.completedAt = Date()
                }
                progress.updatedAt = Date()
            }
        } else {
            let progress = ResourceProgress()
            progress.id               = UUID().uuidString
            progress.userId           = userId
            progress.courseId         = courseId
            progress.resourceId       = resourceId
            progress.playbackPosition = playbackPosition
            progress.isCompleted      = isCompleted
            progress.completedAt      = isCompleted ? Date() : nil
            progress.updatedAt        = Date()

            try realmManager.write { realm in
                realm.add(progress)
            }
        }
    }

    /// Returns all ResourceProgress records for a user within a given course.
    func getProgress(userId: String, courseId: String) -> [ResourceProgress] {
        return Array(
            realmManager.objects(ResourceProgress.self)
                .filter("userId == %@ AND courseId == %@", userId, courseId)
        )
    }

    // MARK: - Reactive

    /// Emits the filtered course list immediately and on every Realm change notification.
    func observeCourses(forUserId: String, role: UserRole, ou: String) -> Observable<[Course]> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }

            let results = self.realmManager.objects(Course.self)
                .sorted(byKeyPath: "updatedAt", ascending: false)

            let token = results.observe { change in
                switch change {
                case .initial(let collection), .update(let collection, _, _, _):
                    let filtered = self.getAll(forUserId: forUserId,
                                               role: role,
                                               ou: ou,
                                               status: nil)
                    observer.onNext(filtered)
                    _ = collection  // suppress unused warning
                case .error(let error):
                    observer.onError(error)
                }
            }

            return Disposables.create { token.invalidate() }
        }
    }

    // MARK: - Private Helpers

    /// Produces a JSON string representing the full state of a course and its chapters/resources.
    private func snapshotJSON(course: Course) -> String {
        var dict: [String: Any] = [
            "id":               course.id,
            "title":            course.title,
            "description":      course.courseDescription,
            "authorId":         course.authorId,
            "status":           course.status.rawValue,
            "currentVersion":   course.currentVersion,
            "releaseRoles":     Array(course.releaseRoles),
            "releaseOUs":       Array(course.releaseOUs),
            "createdAt":        ISO8601DateFormatter().string(from: course.createdAt),
            "updatedAt":        ISO8601DateFormatter().string(from: course.updatedAt),
            "tagSite":          course.tagSite,
            "tagDepartment":    course.tagDepartment,
            "tagConfidentiality": course.tagConfidentiality,
            "tagRetentionClass":  course.tagRetentionClass
        ]

        let chaptersArray: [[String: Any]] = course.chapters.map { chapter in
            let resourcesArray: [[String: Any]] = chapter.resources.map { resource in
                [
                    "id":           resource.id,
                    "title":        resource.title,
                    "type":         resource.type.rawValue,
                    "filePath":     resource.filePath,
                    "urlReference": resource.urlReference,
                    "position":     resource.position
                ]
            }
            return [
                "id":        chapter.id,
                "title":     chapter.title,
                "position":  chapter.position,
                "resources": resourcesArray
            ]
        }
        dict["chapters"] = chaptersArray

        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }
}
