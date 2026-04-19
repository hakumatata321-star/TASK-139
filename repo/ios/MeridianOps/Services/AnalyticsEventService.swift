import Foundation
import RealmSwift

// MARK: - DashboardMetrics

struct DashboardMetrics {
    var totalUsers: Int
    var activeUsersLast30Days: Int
    var totalCourses: Int
    var publishedCourses: Int
    var totalCourseViews: Int
    var totalCourseCompletions: Int
    var totalClockIns: Int
    var pendingReviews: Int
    var userGrowthData: [(date: Date, count: Int)]
    var topCourses: [(courseId: String, title: String, views: Int)]
    var engagementFunnel: (started: Int, inProgress: Int, completed: Int)
}

// MARK: - AnalyticsEventService

final class AnalyticsEventService {

    static let shared = AnalyticsEventService()
    private init() {}

    // MARK: - Record Event

    /// Persists a new `AnalyticsEvent` to Realm.
    func recordEvent(type: String,
                     userId: String,
                     courseId: String,
                     metadata: [String: Any]) throws {

        let metaData = try JSONSerialization.data(
            withJSONObject: metadata,
            options: [.sortedKeys]
        )
        let metaString = String(data: metaData, encoding: .utf8) ?? "{}"

        let event          = AnalyticsEvent()
        event.eventType    = type
        event.userId       = userId
        event.courseId     = courseId
        event.metadataJSON = metaString
        event.recordedAt   = Date()

        // Copy tags from the current user if available.
        if let user = RealmManager.shared.realm
            .objects(User.self).filter("id == %@", userId).first {
            event.tagSite            = user.tagSite
            event.tagDepartment      = user.tagDepartment
            event.tagConfidentiality = user.tagConfidentiality
            event.tagRetentionClass  = user.tagRetentionClass
        }

        try RealmManager.shared.write { realm in
            realm.add(event)
        }
    }

    // MARK: - Dashboard Metrics

    func getDashboardMetrics() -> DashboardMetrics {
        let realm   = RealmManager.shared.realm
        let now     = Date()
        let thirtyDaysAgo = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now

        let totalUsers    = realm.objects(User.self).count
        let recentLogins  = realm.objects(AnalyticsEvent.self)
            .filter("eventType == 'user_login' AND recordedAt >= %@", thirtyDaysAgo)
        let activeUserIds = Set(recentLogins.map { $0.userId })
        let activeUsersLast30Days = activeUserIds.count

        let courses          = realm.objects(Course.self)
        let totalCourses     = courses.count
        let publishedCourses = courses.filter("status == 'published'").count

        let events            = realm.objects(AnalyticsEvent.self)
        let totalCourseViews  = events.filter("eventType == 'course_view'").count
        let totalCompletions  = events.filter("eventType == 'course_complete'").count
        let totalClockIns     = realm.objects(ClockIn.self).count
        let pendingReviews    = realm.objects(ClockIn.self)
            .filter("status == 'pending'").count

        let growthData  = userGrowthDataLast30Days()
        let top         = topCoursesData(limit: 5)
        let funnel      = getEngagementFunnel()

        return DashboardMetrics(
            totalUsers: totalUsers,
            activeUsersLast30Days: activeUsersLast30Days,
            totalCourses: totalCourses,
            publishedCourses: publishedCourses,
            totalCourseViews: totalCourseViews,
            totalCourseCompletions: totalCompletions,
            totalClockIns: totalClockIns,
            pendingReviews: pendingReviews,
            userGrowthData: growthData,
            topCourses: top,
            engagementFunnel: funnel
        )
    }

    // MARK: - Course Metrics

    func getCourseMetrics(courseId: String) -> (views: Int, completions: Int, shares: Int, avgProgress: Double) {
        let realm = RealmManager.shared.realm
        let events = realm.objects(AnalyticsEvent.self)
            .filter("courseId == %@", courseId)

        let views       = events.filter("eventType == 'course_view'").count
        let completions = events.filter("eventType == 'course_complete'").count
        let shares      = events.filter("eventType == 'course_share'").count

        // Average progress: completed resources / total resources per user
        let progresses = realm.objects(ResourceProgress.self).filter("courseId == %@", courseId)
        let avgProgress: Double
        if progresses.isEmpty {
            avgProgress = 0.0
        } else {
            let completed = progresses.filter("isCompleted == true").count
            avgProgress = Double(completed) / Double(progresses.count)
        }

        return (views, completions, shares, avgProgress)
    }

    // MARK: - Engagement Funnel

    func getEngagementFunnel() -> (started: Int, inProgress: Int, completed: Int) {
        let realm  = RealmManager.shared.realm
        let events = realm.objects(AnalyticsEvent.self)

        let startedUsers = Set(
            events.filter("eventType == 'course_view'").map { $0.userId }
        ).count

        // In-progress: has at least one ResourceProgress that is not completed
        let inProgressUsers = Set(
            realm.objects(ResourceProgress.self)
                .filter("isCompleted == false")
                .map { $0.userId }
        ).count

        let completedUsers = Set(
            events.filter("eventType == 'course_complete'").map { $0.userId }
        ).count

        return (startedUsers, inProgressUsers, completedUsers)
    }

    // MARK: - CSV Export

    /// Exports `AnalyticsEvent` records as CSV, with optional date range, role
    /// filter and OU filter.
    func exportCSV(from fromDate: Date?,
                   to toDate: Date?,
                   roleFilter: String?,
                   ouFilter: String?) throws -> Data {

        let realm  = RealmManager.shared.realm
        var events = realm.objects(AnalyticsEvent.self)

        if let start = fromDate {
            events = events.filter("recordedAt >= %@", start)
        }
        if let end = toDate {
            events = events.filter("recordedAt <= %@", end)
        }

        // Materialise before user-level filtering.
        var filtered: [AnalyticsEvent] = Array(events)

        if roleFilter != nil || ouFilter != nil {
            let users = realm.objects(User.self)
            let matchingUserIds: Set<String> = Set(users.filter { user in
                let roleMatch = roleFilter == nil || user.role.rawValue == roleFilter
                let ouMatch   = ouFilter   == nil || user.organizationalUnit == ouFilter
                return roleMatch && ouMatch
            }.map { $0.id })
            filtered = filtered.filter { matchingUserIds.contains($0.userId) }
        }

        let headers = ["id", "eventType", "userId", "courseId", "recordedAt", "metadata"]
        let fmt = ISO8601DateFormatter()
        var lines: [String] = [headers.joined(separator: ",")]

        for e in filtered {
            let cols = [
                e.id,
                e.eventType,
                e.userId,
                e.courseId,
                fmt.string(from: e.recordedAt),
                "\"\(e.metadataJSON.replacingOccurrences(of: "\"", with: "\"\""))\""
            ]
            lines.append(cols.joined(separator: ","))
        }

        return lines.joined(separator: "\n").data(using: .utf8) ?? Data()
    }

    // MARK: - Private Helpers

    private func userGrowthDataLast30Days() -> [(date: Date, count: Int)] {
        let realm    = RealmManager.shared.realm
        let calendar = Calendar.current
        let now      = Date()
        var result: [(date: Date, count: Int)] = []

        for dayOffset in (0..<30).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: now) else { continue }
            let start = calendar.startOfDay(for: day)
            guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
            let count = realm.objects(User.self)
                .filter("createdAt >= %@ AND createdAt < %@", start, end)
                .count
            result.append((date: start, count: count))
        }
        return result
    }

    private func topCoursesData(limit: Int) -> [(courseId: String, title: String, views: Int)] {
        let realm   = RealmManager.shared.realm
        let events  = realm.objects(AnalyticsEvent.self)
            .filter("eventType == 'course_view'")

        // Tally views per course.
        var viewCounts: [String: Int] = [:]
        for e in events {
            viewCounts[e.courseId, default: 0] += 1
        }

        // Sort by descending view count.
        let sorted = viewCounts.sorted { $0.value > $1.value }.prefix(limit)

        return sorted.map { courseId, count -> (courseId: String, title: String, views: Int) in
            let title = realm.objects(Course.self)
                .filter("id == %@", courseId)
                .first?.title ?? courseId
            return (courseId: courseId, title: title, views: count)
        }
    }
}
