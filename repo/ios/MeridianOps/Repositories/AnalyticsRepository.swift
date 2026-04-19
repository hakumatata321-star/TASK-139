import Foundation
import RxSwift
import RealmSwift

// MARK: - AnalyticsRepository

final class AnalyticsRepository {

    static let shared = AnalyticsRepository()
    private let eventRepo = AnalyticsEventRepository.shared
    private let realmManager = RealmManager.shared
    private init() {}

    // MARK: - Metrics

    func fetchMetrics(start: Date, end: Date) -> Observable<DashboardMetrics> {
        return Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }
            do {
                let realm = self.realmManager.realm
                let totalUsers = realm.objects(User.self).filter("isActive == true").count
                let thirtyDaysAgo = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? start
                let activeUsers = Set(
                    realm.objects(AnalyticsEvent.self)
                        .filter("recordedAt >= %@", thirtyDaysAgo)
                        .map { $0.userId }
                ).count

                let totalCourses = realm.objects(Course.self).count
                let publishedCourses = realm.objects(Course.self)
                    .filter("status == %@", CourseStatus.published.rawValue).count

                let viewEvents = realm.objects(AnalyticsEvent.self)
                    .filter("eventType == %@ AND recordedAt >= %@ AND recordedAt <= %@",
                            "course_view", start, end)
                let totalViews = viewEvents.count

                let completeEvents = realm.objects(AnalyticsEvent.self)
                    .filter("eventType == %@ AND recordedAt >= %@ AND recordedAt <= %@",
                            "course_complete", start, end)
                let totalCompletions = completeEvents.count

                let totalClockIns = realm.objects(ClockIn.self)
                    .filter("submittedAt >= %@ AND submittedAt <= %@", start, end).count
                let pendingReviews = realm.objects(ClockIn.self)
                    .filter("status == %@", ClockInStatus.pending.rawValue).count

                let growthData = self.eventRepo.userCountByDate(from: start, to: end, granularity: .day)

                let topCourseIds = self.eventRepo.topCourses(limit: 5)
                let topCourses: [(courseId: String, title: String, views: Int)] = topCourseIds.map { item in
                    let title = realm.objects(Course.self)
                        .filter("id == %@", item.courseId).first?.title ?? item.courseId
                    return (courseId: item.courseId, title: title, views: item.count)
                }

                let startedIds = Set(
                    realm.objects(AnalyticsEvent.self)
                        .filter("eventType == %@ AND recordedAt >= %@ AND recordedAt <= %@",
                                "course_view", start, end)
                        .map { $0.userId }
                )
                let inProgressIds = Set(
                    realm.objects(AnalyticsEvent.self)
                        .filter("eventType == %@ AND recordedAt >= %@ AND recordedAt <= %@",
                                "course_progress", start, end)
                        .map { $0.userId }
                )
                let completedIds = Set(
                    realm.objects(AnalyticsEvent.self)
                        .filter("eventType == %@ AND recordedAt >= %@ AND recordedAt <= %@",
                                "course_complete", start, end)
                        .map { $0.userId }
                )

                let metrics = DashboardMetrics(
                    totalUsers: totalUsers,
                    activeUsersLast30Days: activeUsers,
                    totalCourses: totalCourses,
                    publishedCourses: publishedCourses,
                    totalCourseViews: totalViews,
                    totalCourseCompletions: totalCompletions,
                    totalClockIns: totalClockIns,
                    pendingReviews: pendingReviews,
                    userGrowthData: growthData,
                    topCourses: topCourses,
                    engagementFunnel: (started: startedIds.count,
                                       inProgress: inProgressIds.count,
                                       completed: completedIds.count)
                )
                observer.onNext(metrics)
                observer.onCompleted()
            } catch {
                observer.onError(error)
            }
            return Disposables.create()
        }
    }

    // MARK: - Export

    func exportReport(metrics: DashboardMetrics, start: Date, end: Date) -> Observable<Data> {
        return Observable.create { observer in
            let fmt = ISO8601DateFormatter()
            var lines = [
                "MeridianOps Analytics Report",
                "Period: \(fmt.string(from: start)) – \(fmt.string(from: end))",
                "",
                "Summary",
                "Total Users,\(metrics.totalUsers)",
                "Active Users (30d),\(metrics.activeUsersLast30Days)",
                "Total Courses,\(metrics.totalCourses)",
                "Published Courses,\(metrics.publishedCourses)",
                "Course Views,\(metrics.totalCourseViews)",
                "Course Completions,\(metrics.totalCourseCompletions)",
                "Clock-Ins,\(metrics.totalClockIns)",
                "Pending Reviews,\(metrics.pendingReviews)",
                "",
                "Top Courses",
                "Course ID,Title,Views"
            ]
            for c in metrics.topCourses {
                lines.append("\(c.courseId),\(c.title.replacingOccurrences(of: ",", with: " ")),\(c.views)")
            }
            lines.append("")
            lines.append("Engagement Funnel")
            lines.append("Started,\(metrics.engagementFunnel.started)")
            lines.append("In Progress,\(metrics.engagementFunnel.inProgress)")
            lines.append("Completed,\(metrics.engagementFunnel.completed)")
            lines.append("")
            lines.append("Daily Active Users")
            lines.append("Date,Count")
            let dateFmt = DateFormatter()
            dateFmt.dateFormat = "yyyy-MM-dd"
            for (date, count) in metrics.userGrowthData {
                lines.append("\(dateFmt.string(from: date)),\(count)")
            }

            let csv = lines.joined(separator: "\n")
            if let data = csv.data(using: .utf8) {
                observer.onNext(data)
                observer.onCompleted()
            } else {
                observer.onError(NSError(domain: "AnalyticsRepository", code: -1,
                                         userInfo: [NSLocalizedDescriptionKey: "CSV encoding failed"]))
            }
            return Disposables.create()
        }
    }
}
