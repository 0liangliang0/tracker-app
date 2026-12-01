import Foundation
import SwiftUI

// MARK: - 更新模式

enum UpdateMode: String, Codable, CaseIterable, Identifiable {
    case manual
    case auto

    var id: String { rawValue }

    var label: String {
        self == .manual ? "提醒确认" : "自动滚动"
    }

    var icon: String {
        self == .manual ? "bell.badge" : "arrow.triangle.2.circlepath"
    }

    var hint: String {
        self == .manual ? "到期后通知你，由你确认更新" : "到期后自动生成记录并顺延到下一周期"
    }
}

// MARK: - 优先级

enum Priority: String, Codable, CaseIterable, Identifiable {
    case low, medium, high, urgent

    var id: String { rawValue }

    var label: String {
        switch self {
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        case .urgent: return "紧急"
        }
    }

    var icon: String {
        switch self {
        case .low: return "arrow.down.circle"
        case .medium: return "equal.circle"
        case .high: return "arrow.up.circle"
        case .urgent: return "exclamationmark.triangle.fill"
        }
    }

    var color: String {
        switch self {
        case .low: return "#8E8E93"
        case .medium: return "#007AFF"
        case .high: return "#FF9500"
        case .urgent: return "#FF3B30"
        }
    }

    var sortValue: Int {
        switch self {
        case .urgent: return 3
        case .high: return 2
        case .medium: return 1
        case .low: return 0
        }
    }
}

// MARK: - 频次单位

enum FrequencyUnit: String, Codable, CaseIterable, Identifiable {
    case minute, hour, day, week, month

    var id: String { rawValue }

    var label: String {
        switch self {
        case .minute: return "分钟"
        case .hour: return "小时"
        case .day: return "天"
        case .week: return "周"
        case .month: return "月"
        }
    }
}

struct Frequency: Codable, Hashable {
    var value: Int = 1
    var unit: FrequencyUnit = .day
    /// 每周固定星期几（0=周日 ... 6=周六）。仅当 unit == .week 且非空时生效。
    var weekdays: [Int] = []

    var displayText: String {
        if unit == .week && !weekdays.isEmpty {
            let symbols = ["日", "一", "二", "三", "四", "五", "六"]
            return "每周 " + weekdays.sorted().map { symbols[$0] }.joined(separator: "、")
        }
        return "每 \(value) \(unit.label)"
    }

    func nextDate(from date: Date = Date(), calendar: Calendar = .current) -> Date {
        switch unit {
        case .minute:
            return calendar.date(byAdding: .minute, value: value, to: date) ?? date.addingTimeInterval(86400)
        case .hour:
            return calendar.date(byAdding: .hour, value: value, to: date) ?? date.addingTimeInterval(86400)
        case .day:
            return calendar.date(byAdding: .day, value: value, to: date) ?? date.addingTimeInterval(86400)
        case .month:
            return calendar.date(byAdding: .month, value: value, to: date) ?? date.addingTimeInterval(86400 * 30)
        case .week:
            if weekdays.isEmpty {
                return calendar.date(byAdding: .weekOfYear, value: value, to: date) ?? date.addingTimeInterval(86400 * 7)
            }
            // 找到严格晚于 date 的下一个指定星期几
            let target = weekdays.sorted()
            let currentWeekday = calendar.component(.weekday, from: date) - 1 // 0=周日
            var dayOffset = 1
            while dayOffset <= 7 {
                let candidate = (currentWeekday + dayOffset) % 7
                if target.contains(candidate) {
                    return calendar.date(byAdding: .day, value: dayOffset, to: date) ?? date.addingTimeInterval(86400)
                }
                dayOffset += 1
            }
            return calendar.date(byAdding: .weekOfYear, value: 1, to: date) ?? date.addingTimeInterval(86400 * 7)
        }
    }
}

// MARK: - 更新记录

enum UpdateKind: String, Codable {
    case manual
    case auto
    case skipped
}

struct UpdateRecord: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var at: Date = Date()
    var kind: UpdateKind = .manual

    var kindLabel: String {
        switch kind {
        case .manual: return "手动确认"
        case .auto: return "自动滚动"
        case .skipped: return "已跳过"
        }
    }
}

// MARK: - 事项

struct TrackerItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String = ""
    var note: String = ""
    var categoryID: UUID?
    var priority: Priority = .medium
    var tags: [String] = []
    var symbol: String = "checkmark.circle"
    var colorHex: String = "#007AFF"
    var frequency: Frequency = Frequency()
    var updateMode: UpdateMode = .manual
    var reminderEnabled: Bool = true
    var reminderTime: String = "09:00"
    var nextUpdateAt: Date = Date()
    var createdAt: Date = Date()
    var paused: Bool = false
    var history: [UpdateRecord] = []

    var isOverdue: Bool {
        !paused && nextUpdateAt <= Date()
    }

    var daysUntilDue: Int {
        let cal = Calendar.current
        let from = cal.startOfDay(for: Date())
        let to = cal.startOfDay(for: nextUpdateAt)
        return cal.dateComponents([.day], from: from, to: to).day ?? 0
    }

    var dueText: String {
        if paused { return "已暂停" }
        let d = daysUntilDue
        if d < 0 { return "逾期 \(abs(d)) 天" }
        if d == 0 { return "今天到期" }
        if d == 1 { return "明天到期" }
        return "\(d) 天后到期"
    }

    /// 连续按期更新次数（从最近一次记录倒推）
    var streak: Int {
        guard !history.isEmpty else { return 0 }
        var count = 0
        for record in history.sorted(by: { $0.at > $1.at }) {
            if record.kind == .skipped { break }
            count += 1
        }
        return count
    }

    /// 通知触发时间：到期当天（或之后）第一个 reminderTime 时刻
    func notificationDate(calendar: Calendar = .current) -> Date {
        let parts = reminderTime.split(separator: ":").compactMap { Int($0) }
        let hour = parts.first ?? 9
        let minute = parts.count > 1 ? parts[1] : 0
        var comps = calendar.dateComponents([.year, .month, .day], from: nextUpdateAt)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        let candidate = calendar.date(from: comps) ?? nextUpdateAt
        return candidate > Date() ? candidate : Date().addingTimeInterval(60)
    }
}

// MARK: - 分类

struct Category: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String = ""
    var symbol: String = "folder"
    var colorHex: String = "#007AFF"

    static var defaults: [Category] {
        [
            Category(name: "工作", symbol: "briefcase.fill", colorHex: "#007AFF"),
            Category(name: "健康", symbol: "heart.fill", colorHex: "#FF2D55"),
            Category(name: "学习", symbol: "book.fill", colorHex: "#5856D6"),
            Category(name: "生活", symbol: "house.fill", colorHex: "#34C759"),
            Category(name: "财务", symbol: "dollarsign.circle.fill", colorHex: "#FF9500")
        ]
    }
}

// MARK: - 设置

struct AppSettings: Codable {
    var notificationsEnabled: Bool = true
    var defaultReminderTime: String = "09:00"
    var autoCheckOnLaunch: Bool = true
    var showOverdueFirst: Bool = true
}

// MARK: - 排序方式

enum SortOption: String, CaseIterable, Identifiable {
    case dueDate, priority, title, created

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dueDate: return "到期时间"
        case .priority: return "优先级"
        case .title: return "标题"
        case .created: return "创建时间"
        }
    }
}

// MARK: - 颜色工具

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        default:
            r = 0; g = 0.5; b = 1
        }
        self.init(red: r, green: g, blue: b)
    }
}
