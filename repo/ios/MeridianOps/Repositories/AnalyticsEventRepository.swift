import Foundation
import RealmSwift

// MARK: - AnalyticsEventRepository

final class AnalyticsEventRepository {

    static let shared = AnalyticsEventRepository()
    private let realmManager = RealmManager.shared

    private init() {}

    // MARK: - Record Event

    /// Persists an analytics event with a JSON-encoded metadata payload.
    func record(type: String,
                userId: String,
                courseId: String,
                metadata: [String: Any]) throws {

        let metadataData = try JSONSerialization.data(withJSONObject: metadata)
        let metadataJSON = String(data: metadataData, encoding: .utf8) ?? "{}"

        let event = AnalyticsEvent()
        event.id           = UUID().uuidString
        event.eventType    = type
        event.userId       = userId
        event.courseId     = courseId
        event.metadataJSON = metadataJSON
        event.recordedAt   = Date()

        try realmManager.write { realm in
            realm.add(event)
        }
    }

    // MARK: - Query Events

    /// Returns events matching all provided filter criteria, each of which is optional.
    func getEvents(type: String?,
                   userId: String?,
                   courseId: String?,
                   from: Date?,
                   to: Date?) -> [AnalyticsEvent] {

        var results = realmManager.objects(AnalyticsEvent.self)

        if let t = type, !t.isEmpty {
            results = results.filter("eventType == %@", t)
        }
        if let uid = userId, !uid.isEmpty {
            results = results.filter("userId == %@", uid)
        }
        if let cid = courseId, !cid.isEmpty {
            results = results.filter("courseId == %@", cid)
        }
        if let start = from {
            results = results.filter("recordedAt >= %@", start)
        }
        if let end = to {
            results = results.filter("recordedAt <= %@", end)
        }

        return Array(results.sorted(byKeyPath: "recordedAt", ascending: false))
    }

    // MARK: - Aggregations

    /// Groups events by the specified calendar component (e.g. .day, .month) and
    /// returns the count of distinct `userId` values per bucket.
    ///
    /// The returned tuples are sorted by date ascending.
    func userCountByDate(from: Date,
                         to: Date,
                         granularity: Calendar.Component) -> [(Date, Int)] {

        let events = Array(
            realmManager.objects(AnalyticsEvent.self)
                .filter("recordedAt >= %@ AND recordedAt <= %@", from, to)
                .sorted(byKeyPath: "recordedAt", ascending: true)
        )

        let calendar = Calendar.current
        var buckets: [Date: Set<String>] = [:]

        for event in events {
            guard let bucketDate = calendar.dateInterval(of: granularity,
                                                         for: event.recordedAt)?.start else {
                continue
            }
            buckets[bucketDate, default: []].insert(event.userId)
        }

        return buckets
            .sorted { $0.key < $1.key }
            .map { ($0.key, $0.value.count) }
    }

    /// Returns a dictionary mapping each event type to its occurrence count within
    /// the optional date range.
    func eventCountByType(from: Date?, to: Date?) -> [String: Int] {
        var results = realmManager.objects(AnalyticsEvent.self)

        if let start = from {
            results = results.filter("recordedAt >= %@", start)
        }
        if let end = to {
            results = results.filter("recordedAt <= %@", end)
        }

        var counts: [String: Int] = [:]
        for event in results {
            counts[event.eventType, default: 0] += 1
        }
        return counts
    }

    /// Returns the top `limit` courses sorted by view-count descending.
    ///
    /// "View" events are identified by the event type `"course_view"`.
    func topCourses(limit: Int) -> [(courseId: String, count: Int)] {
        let viewEvents = realmManager.objects(AnalyticsEvent.self)
            .filter("eventType == %@ AND courseId != %@", "course_view", "")

        var counts: [String: Int] = [:]
        for event in viewEvents {
            counts[event.courseId, default: 0] += 1
        }

        return counts
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .map { (courseId: $0.key, count: $0.value) }
    }

    /// Returns the fraction of users who started the course and also completed it,
    /// expressed as a value in [0.0, 1.0].
    ///
    /// - "course_view" events define the set of users who started.
    /// - "course_complete" events define the set of users who completed.
    func completionRate(courseId: String) -> Double {
        let courseFilter = "courseId == %@"

        let startedUserIds = Set(
            realmManager.objects(AnalyticsEvent.self)
                .filter("\(courseFilter) AND eventType == %@", courseId, "course_view")
                .map { $0.userId }
        )
        guard !startedUserIds.isEmpty else { return 0.0 }

        let completedUserIds = Set(
            realmManager.objects(AnalyticsEvent.self)
                .filter("\(courseFilter) AND eventType == %@", courseId, "course_complete")
                .map { $0.userId }
        )

        let completedAndStarted = startedUserIds.intersection(completedUserIds).count
        return Double(completedAndStarted) / Double(startedUserIds.count)
    }
}
