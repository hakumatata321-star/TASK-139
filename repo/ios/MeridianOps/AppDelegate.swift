import UIKit
import RealmSwift
import BackgroundTasks

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // 1. Register background task identifiers (MUST be done here)
        BackgroundTaskManager.shared.registerAllTasks()
        // 2. Seed default tags
        try? TaggingService.shared.seedDefaultTags()
        // 3. Seed default admin account if no users exist
        seedDefaultAdminIfNeeded()
        // 4. Schedule maintenance tasks
        BackgroundTaskManager.shared.scheduleTempCleanup()
        BackgroundTaskManager.shared.scheduleAuditPruning()
        BackgroundTaskManager.shared.scheduleBackup()
        return true
    }

    private func seedDefaultAdminIfNeeded() {
        let realm = RealmManager.shared.realm
        guard realm.objects(User.self).isEmpty else { return }
        // Generate a device-random initial password; the admin must change it on first login.
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let randomPassword = "Adm1n@" + Data(bytes).base64EncodedString().prefix(12)
        try? AuthService.shared.register(
            username: "admin",
            password: String(randomPassword),
            role: .administrator,
            securityQuestions: [
                (questionId: 1, questionText: "What was the name of your first pet?", answer: "admin"),
                (questionId: 2, questionText: "What city were you born in?", answer: "admin"),
                (questionId: 3, questionText: "What is your mother's maiden name?", answer: "admin")
            ],
            organizationalUnit: "HQ"
        )
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }
}
