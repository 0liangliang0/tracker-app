import Foundation

// MARK: - 彩种

enum LotteryType: String, Codable, CaseIterable, Identifiable, Hashable {
    case ssq
    case dlt
    case fc3d
    case qlc
    case kl8
    case pl3

    var id: String { rawValue }

    var name: String {
        switch self {
        case .ssq: return "双色球"
        case .dlt: return "超级大乐透"
        case .fc3d: return "福彩3D"
        case .qlc: return "七乐彩"
        case .kl8: return "快乐8"
        case .pl3: return "排列3"
        }
    }

    var symbol: String {
        switch self {
        case .ssq: return "tickets.fill"
        case .dlt: return "sportscourt.fill"
        case .fc3d: return "dice.fill"
        case .qlc: return "7.circle.fill"
        case .kl8: return "ellipsis.circle.fill"
        case .pl3: return "number"
        }
    }

    var color: String {
        switch self {
        case .ssq: return "#FF3B30"
        case .dlt: return "#007AFF"
        case .fc3d: return "#FF9500"
        case .qlc: return "#5856D6"
        case .kl8: return "#34C759"
        case .pl3: return "#FF2D55"
        }
    }

    /// 开奖数据源
    var provider: String {
        (self == .dlt || self == .pl3) ? "sporttery" : "cwl"
    }

    /// 请求对应接口使用的参数
    var apiParam: String {
        switch self {
        case .ssq: return "ssq"
        case .dlt: return "85"
        case .fc3d: return "3d"
        case .qlc: return "qlc"
        case .kl8: return "kl8"
        case .pl3: return "35"
        }
    }

    /// 预计开奖星期（Calendar weekday：1=周日 ... 7=周六）
    var drawWeekdays: [Int] {
        switch self {
        case .ssq: return [1, 3, 5]
        case .dlt: return [2, 4, 7]
        case .fc3d, .kl8, .pl3: return [1, 2, 3, 4, 5, 6, 7]
        case .qlc: return [1, 2, 4, 6]
        }
    }

    var drawHour: Int {
        self == .kl8 ? 21 : 21
    }

    var drawMinute: Int {
        switch self {
        case .ssq, .fc3d, .qlc: return 15
        case .dlt, .pl3: return 0
        case .kl8: return 30
        }
    }

    /// 普通球数量（双色球/大乐透为红球或前区，3D/排列3为全部号码）
    var mainBallCount: Int {
        switch self {
        case .ssq, .dlt, .qlc: return 5
        case .kl8: return 20
        case .fc3d, .pl3: return 3
        }
    }

    /// 特别号码数量（双色球蓝球 1 个，大乐透后区 2 个）
    var specialBallCount: Int {
        switch self {
        case .ssq: return 1
        case .dlt: return 2
        default: return 0
        }
    }

    var scheduleText: String {
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        let days = drawWeekdays.sorted().map { names[$0 - 1] }.joined(separator: "、")
        return "每周\(days) \(String(format: "%02d", drawHour)):\(String(format: "%02d", drawMinute))（预计）"
    }

    /// 计算下一期预计开奖时间
    func nextDrawDate(from date: Date = Date(), calendar: Calendar = .current) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        comps.hour = drawHour
        comps.minute = drawMinute
        comps.second = 0
        guard let todayDraw = calendar.date(from: comps) else { return date }

        let weekday = calendar.component(.weekday, from: date)
        if drawWeekdays.contains(weekday), date < todayDraw {
            return todayDraw
        }
        var offset = 1
        while offset <= 7 {
            let candidate = (weekday - 1 + offset) % 7 + 1
            if drawWeekdays.contains(candidate) {
                var next = calendar.date(byAdding: .day, value: offset, to: todayDraw) ?? todayDraw
                return next
            }
            offset += 1
        }
        return calendar.date(byAdding: .day, value: 1, to: todayDraw) ?? todayDraw
    }
}

// MARK: - 开奖记录

struct LotteryDraw: Codable, Identifiable, Hashable {
    var issue: String = ""
    var type: LotteryType = .ssq
    var numbers: [String] = []
    var special: [String] = []
    var date: String = ""
    var pool: String? = nil
    var fetchedAt: Date = Date()

    var id: String { "\(type.rawValue)-\(issue)" }

    var formattedNumbers: String {
        var parts: [String] = []
        if type == .ssq {
            parts.append("红 " + numbers.joined(separator: " "))
            parts.append("蓝 " + special.joined(separator: " "))
        } else if type == .dlt {
            parts.append("前区 " + numbers.joined(separator: " "))
            parts.append("后区 " + special.joined(separator: " "))
        } else {
            parts.append(numbers.joined(separator: " "))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 关注的彩种

struct LotteryWatch: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var type: LotteryType = .ssq
    var enabled: Bool = true
    /// 开奖后推送开奖号码
    var notifyOnDraw: Bool = true
    /// 开奖前提醒
    var remindBeforeDraw: Bool = false
    var remindMinutes: Int = 30
    var lastIssue: String? = nil
    var draws: [LotteryDraw] = []
    var lastChecked: Date? = nil

    var nextDrawDate: Date { type.nextDrawDate() }

    var countdownText: String {
        let seconds = nextDrawDate.timeIntervalSinceNow
        if seconds <= 0 { return "即将开奖" }
        let days = Int(seconds) / 86400
        let hours = (Int(seconds) % 86400) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if days > 0 { return "\(days)天 \(hours)小时 后" }
        if hours > 0 { return "\(hours)小时 \(minutes)分 后" }
        return "\(minutes)分钟 后"
    }
}

// MARK: - 彩票设置

struct LotterySettings: Codable {
    var enabled: Bool = true
    var autoCheckOnLaunch: Bool = true
    var lastAutoCheck: Date? = nil
}
