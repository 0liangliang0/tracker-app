import SwiftUI
import UIKit
import BackgroundTasks

@main
struct TrackerAppApp: App {
    @StateObject private var store: Store
    @UIApplicationDelegateAdaptor(LotteryAppDelegate.self) private var appDelegate
    @AppStorage("tracker.darkMode") private var darkMode = false
    @Environment(\.scenePhase) private var scenePhase

    @MainActor
    init() {
        let initialStore = Store()
        _store = StateObject(wrappedValue: initialStore)
        LotteryAppDelegate.store = initialStore
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(darkMode ? .dark : nil)
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        store.processAutoUpdates()
                        NotificationManager.shared.clearBadge()
                        if store.lotterySettings.autoCheckOnLaunch {
                            Task { await store.checkLotteryResults() }
                        }
                    } else if phase == .background {
                        LotteryAppDelegate.scheduleLotteryRefresh()
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .openItem)) { output in
                    if let uuid = output.object as? UUID {
                        NotificationCenter.default.post(name: .selectItem, object: uuid)
                    }
                }
        }
    }
}

extension Notification.Name {
    static let selectItem = Notification.Name("tracker.selectItem")
}

// MARK: - 后台刷新（彩票开奖检查）

final class LotteryAppDelegate: NSObject, UIApplicationDelegate {
    static var store: Store?
    static let refreshTaskID = "com.example.tracker.lottery"

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTaskID, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handleLotteryRefresh(refreshTask)
        }
        return true
    }

    static func scheduleLotteryRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func handleLotteryRefresh(_ task: BGAppRefreshTask) {
        Self.scheduleLotteryRefresh()
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }
        Task { @MainActor in
            await Self.store?.checkLotteryResults()
            task.setTaskCompleted(success: true)
        }
    }
}
