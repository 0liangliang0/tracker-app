import Foundation
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
        center.delegate = self
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func rescheduleAll(items: [TrackerItem], enabled: Bool) {
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }
        for item in items where item.reminderEnabled && !item.paused {
            schedule(item)
        }
    }

    func schedule(_ item: TrackerItem) {
        let content = UNMutableNotificationContent()
        if item.updateMode == .auto {
            content.title = "事项已自动滚动"
            content.body = "「\(item.title)」已完成本周期，下次更新：\(item.frequency.displayText)"
        } else {
            content.title = "事项追踪提醒"
            content.body = "「\(item.title)」到期了，打开 App 确认更新吧"
        }
        content.sound = .default
        content.badge = 1
        content.userInfo = ["itemID": item.id.uuidString]

        let date = item.notificationDate()
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }

    func cancel(id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    func clearBadge() {
        center.setBadgeNumber(0)
    }

    // MARK: - 彩票通知

    /// 开奖结果推送
    func notifyLotteryDraw(_ draw: LotteryDraw) {
        let content = UNMutableNotificationContent()
        content.title = "彩票开奖 · \(draw.type.name)"
        content.body = "第 \(draw.issue) 期　\(draw.formattedNumbers)"
        content.sound = .default
        content.userInfo = ["lotteryType": draw.type.rawValue]
        let request = UNNotificationRequest(identifier: "lottery-\(draw.id)", content: content, trigger: nil)
        center.add(request, withCompletionHandler: nil)
    }

    /// 开奖前提醒
    func scheduleLotteryReminder(watch: LotteryWatch) {
        cancelLotteryReminder(id: watch.id)
        guard watch.enabled && watch.remindBeforeDraw else { return }
        let fireDate = watch.nextDrawDate.addingTimeInterval(-Double(watch.remindMinutes * 60))
        guard fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "彩票开奖提醒"
        content.body = "「\(watch.type.name)」预计 \(String(format: "%02d", watch.type.drawHour)):\(String(format: "%02d", watch.type.drawMinute)) 开奖，记得查看"
        content.sound = .default
        content.userInfo = ["lotteryType": watch.type.rawValue]

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(
            identifier: "lottery-reminder-\(watch.id.uuidString)",
            content: content,
            trigger: trigger
        )
        center.add(request, withCompletionHandler: nil)
    }

    func cancelLotteryReminder(id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: ["lottery-reminder-\(id.uuidString)"])
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let userInfo = response.notification.request.content.userInfo
        if let idString = userInfo["itemID"] as? String,
           let uuid = UUID(uuidString: idString) {
            NotificationCenter.default.post(name: .openItem, object: uuid)
        }
        completionHandler()
    }
}

extension Notification.Name {
    static let openItem = Notification.Name("tracker.openItem")
}
