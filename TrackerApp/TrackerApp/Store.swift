import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class Store: ObservableObject {
    @Published var items: [TrackerItem] = []
    @Published var categories: [Category] = []
    @Published var settings: AppSettings = AppSettings()
    @Published var searchText: String = ""
    @Published var selectedCategoryID: UUID? = nil
    @Published var sortOption: SortOption = .dueDate
    @Published var onlyOverdue: Bool = false
    @Published var lastAutoUpdateSummary: String? = nil

    @Published var lotteryWatches: [LotteryWatch] = []
    @Published var lotterySettings: LotterySettings = LotterySettings()
    @Published var lotteryStatus: String = ""

    private let defaults = UserDefaults.standard
    private let itemsKey = "tracker.items.v1"
    private let categoriesKey = "tracker.categories.v1"
    private let settingsKey = "tracker.settings.v1"
    private let lotteryWatchesKey = "tracker.lottery.watches.v1"
    private let lotterySettingsKey = "tracker.lottery.settings.v1"

    init() {
        load()
        if categories.isEmpty { categories = Category.defaults }
        if settings.autoCheckOnLaunch { processAutoUpdates() }
        refreshNotifications()
    }

    // MARK: - 持久化

    func load() {
        if let data = defaults.data(forKey: itemsKey),
           let decoded = try? JSONDecoder().decode([TrackerItem].self, from: data) {
            items = decoded
        }
        if let data = defaults.data(forKey: categoriesKey),
           let decoded = try? JSONDecoder().decode([Category].self, from: data) {
            categories = decoded
        }
        if let data = defaults.data(forKey: settingsKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
        }
        if let data = defaults.data(forKey: lotteryWatchesKey),
           let decoded = try? JSONDecoder().decode([LotteryWatch].self, from: data) {
            lotteryWatches = decoded
        }
        if let data = defaults.data(forKey: lotterySettingsKey),
           let decoded = try? JSONDecoder().decode(LotterySettings.self, from: data) {
            lotterySettings = decoded
        }
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) { defaults.set(data, forKey: itemsKey) }
        if let data = try? JSONEncoder().encode(categories) { defaults.set(data, forKey: categoriesKey) }
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: settingsKey) }
        if let data = try? JSONEncoder().encode(lotteryWatches) { defaults.set(data, forKey: lotteryWatchesKey) }
        if let data = try? JSONEncoder().encode(lotterySettings) { defaults.set(data, forKey: lotterySettingsKey) }
    }

    // MARK: - 增删改

    func addItem(_ item: TrackerItem) {
        var newItem = item
        if newItem.title.trimmingCharacters(in: .whitespaces).isEmpty { return }
        if newItem.nextUpdateAt <= Date() {
            newItem.nextUpdateAt = newItem.frequency.nextDate(from: Date())
        }
        items.append(newItem)
        save()
        refreshNotifications()
    }

    func updateItem(_ item: TrackerItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx] = item
        save()
        refreshNotifications()
    }

    func deleteItem(_ item: TrackerItem) {
        items.removeAll { $0.id == item.id }
        NotificationManager.shared.cancel(id: item.id)
        save()
    }

    func togglePause(_ item: TrackerItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].paused.toggle()
        save()
        refreshNotifications()
    }

    /// 用户手动确认更新：推进到下一周期并写入记录
    func confirmUpdate(_ item: TrackerItem, skipped: Bool = false) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let base = max(item.nextUpdateAt, Date())
        items[idx].nextUpdateAt = item.frequency.nextDate(from: base)
        items[idx].history.append(UpdateRecord(at: Date(), kind: skipped ? .skipped : .manual))
        if items[idx].paused { items[idx].paused = false }
        save()
        refreshNotifications()
    }

    /// 启动时/进入前台时处理到期事项：auto 模式自动滚动，manual 模式仅保留通知
    func processAutoUpdates() {
        var changed = 0
        for idx in items.indices {
            let item = items[idx]
            guard !item.paused, item.nextUpdateAt <= Date() else { continue }
            if item.updateMode == .auto {
                var next = item.nextUpdateAt
                var guardCount = 0
                while next <= Date(), guardCount < 100 {
                    next = item.frequency.nextDate(from: next)
                    guardCount += 1
                }
                items[idx].nextUpdateAt = next
                items[idx].history.append(UpdateRecord(at: Date(), kind: .auto))
                changed += 1
            }
        }
        if changed > 0 {
            save()
            lastAutoUpdateSummary = "已自动滚动 \(changed) 个事项到下一周期"
        }
        refreshNotifications()
    }

    // MARK: - 通知

    func refreshNotifications() {
        NotificationManager.shared.rescheduleAll(items: items, enabled: settings.notificationsEnabled)
    }

    func requestNotificationPermission() async {
        await NotificationManager.shared.requestAuthorization()
    }

    // MARK: - 筛选与排序

    var filteredItems: [TrackerItem] {
        var result = items
        if let catID = selectedCategoryID {
            result = result.filter { $0.categoryID == catID }
        }
        if onlyOverdue {
            result = result.filter { $0.isOverdue }
        }
        let query = searchText.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(query)
                    || $0.note.localizedCaseInsensitiveContains(query)
                    || $0.tags.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }
        switch sortOption {
        case .dueDate:
            result.sort { a, b in
                if settings.showOverdueFirst, a.isOverdue != b.isOverdue { return a.isOverdue }
                return a.nextUpdateAt < b.nextUpdateAt
            }
        case .priority:
            result.sort { $0.priority.sortValue > $1.priority.sortValue }
        case .title:
            result.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .created:
            result.sort { $0.createdAt > $1.createdAt }
        }
        return result
    }

    var overdueCount: Int { items.filter { $0.isOverdue }.count }
    var activeCount: Int { items.filter { !$0.paused }.count }
    var manualCount: Int { items.filter { $0.updateMode == .manual && !$0.paused }.count }
    var autoCount: Int { items.filter { $0.updateMode == .auto && !$0.paused }.count }
    var totalUpdates: Int { items.reduce(0) { $0 + $1.history.count } }

    func category(for item: TrackerItem) -> Category? {
        guard let id = item.categoryID else { return nil }
        return categories.first { $0.id == id }
    }

    // MARK: - 彩票追踪

    func addLotteryWatch(_ type: LotteryType) {
        guard !lotteryWatches.contains(where: { $0.type == type }) else { return }
        lotteryWatches.append(LotteryWatch(type: type))
        save()
        Task { await checkLotteryResults() }
    }

    func removeLotteryWatch(_ id: UUID) {
        guard let watch = lotteryWatches.first(where: { $0.id == id }) else { return }
        NotificationManager.shared.cancelLotteryReminder(id: watch.id)
        lotteryWatches.removeAll { $0.id == id }
        save()
    }

    func updateLotteryWatch(_ watch: LotteryWatch) {
        guard let idx = lotteryWatches.firstIndex(where: { $0.id == watch.id }) else { return }
        lotteryWatches[idx] = watch
        save()
        NotificationManager.shared.scheduleLotteryReminder(watch: watch)
    }

    /// 拉取关注的彩种开奖结果；发现新期号时推送号码
    func checkLotteryResults() async {
        guard lotterySettings.enabled else { return }
        var succeeded = 0
        for idx in lotteryWatches.indices {
            let watch = lotteryWatches[idx]
            guard watch.enabled else { continue }
            do {
                let draws = try await LotteryService.shared.fetchLatest(type: watch.type, count: 6)
                guard let latest = draws.first else { continue }
                let isNewIssue = latest.issue != watch.lastIssue
                let isFirstCheck = watch.lastIssue == nil
                lotteryWatches[idx].draws = Array(draws.prefix(10))
                lotteryWatches[idx].lastChecked = Date()
                lotteryWatches[idx].lastIssue = latest.issue
                succeeded += 1

                if isNewIssue && !isFirstCheck && watch.notifyOnDraw {
                    NotificationManager.shared.notifyLotteryDraw(latest)
                }
                if watch.remindBeforeDraw {
                    NotificationManager.shared.scheduleLotteryReminder(watch: lotteryWatches[idx])
                } else {
                    NotificationManager.shared.cancelLotteryReminder(id: watch.id)
                }
            } catch {
                lotteryStatus = "获取「\(watch.type.name)」开奖结果失败：\(error.localizedDescription)"
            }
        }
        if succeeded > 0 {
            lotterySettings.lastAutoCheck = Date()
            lotteryStatus = "已更新 \(succeeded) 个彩种的开奖信息"
        }
        save()
    }

    // MARK: - 导入导出

    func exportJSON() -> String {
        let payload = ExportPayload(items: items, categories: categories, settings: settings,
                                    lotteryWatches: lotteryWatches, lotterySettings: lotterySettings)
        guard let data = try? JSONEncoder().encode(payload) else { return "[]" }
        return String(data: data, encoding: .utf8) ?? "[]"
    }

    func importJSON(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8),
              let payload = try? JSONDecoder().decode(ExportPayload.self, from: data) else { return false }
        items = payload.items
        categories = payload.categories
        settings = payload.settings
        lotteryWatches = payload.lotteryWatches ?? []
        lotterySettings = payload.lotterySettings ?? LotterySettings()
        save()
        refreshNotifications()
        return true
    }
}

struct ExportPayload: Codable {
    var items: [TrackerItem]
    var categories: [Category]
    var settings: AppSettings
    var lotteryWatches: [LotteryWatch]?
    var lotterySettings: LotterySettings?
}
