import SwiftUI

struct LotteryView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var editingWatch: LotteryWatch? = nil
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("自动获取开奖号码", systemImage: "wand.and.stars")
                            .font(.headline)
                        Text("添加关注的彩种后，App 会自动从官方渠道获取最新开奖结果。发现新一期时推送开奖号码，也可设置开奖前提醒。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        if !store.lotteryStatus.isEmpty {
                            Label(store.lotteryStatus, systemImage: "info.circle")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("正在关注") {
                    if store.lotteryWatches.isEmpty {
                        Text("还没有关注的彩种，点击下方添加")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    ForEach(store.lotteryWatches) { watch in
                        NavigationLink {
                            LotteryDetailView(watch: watch)
                        } label: {
                            LotteryWatchRow(watch: watch)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.removeLotteryWatch(watch.id)
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                        }
                    }
                }

                Section {
                    Button {
                        showAdd = true
                    } label: {
                        Label("添加关注彩种", systemImage: "plus.circle.fill")
                    }
                }
            }
            .navigationTitle("彩票开奖")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isChecking = true
                        Task {
                            await store.checkLotteryResults()
                            isChecking = false
                        }
                    } label: {
                        if isChecking {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                    }
                    .disabled(isChecking)
                }
            }
            .sheet(isPresented: $showAdd) {
                AddLotteryView()
            }
            .task {
                if store.lotterySettings.autoCheckOnLaunch {
                    await store.checkLotteryResults()
                }
            }
        }
    }
}

struct LotteryWatchRow: View {
    @EnvironmentObject var store: Store
    let watch: LotteryWatch

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color(hex: watch.type.color).opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: watch.type.symbol)
                        .foregroundColor(Color(hex: watch.type.color))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(watch.type.name)
                        .font(.headline)
                    Text(watch.enabled ? "追踪中" : "已关闭")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(watch.countdownText)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Color(hex: watch.type.color))
                    Text("下期预计")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            if let latest = watch.draws.first {
                HStack(spacing: 5) {
                    Text("第\(latest.issue)期")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    ForEach(latest.numbers.prefix(8), id: \.self) { num in
                        BallView(number: num, color: Color(hex: watch.type.color))
                    }
                    if latest.numbers.count > 8 {
                        Text("+\(latest.numbers.count - 8)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    ForEach(latest.special, id: \.self) { num in
                        BallView(number: num, color: Color(hex: "#FF9500"))
                    }
                }
            } else {
                Text("正在获取开奖信息…")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                if watch.notifyOnDraw {
                    Label("开奖推送", systemImage: "bell.fill")
                }
                if watch.remindBeforeDraw {
                    Label("开奖前提醒", systemImage: "clock.fill")
                }
            }
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct BallView: View {
    let number: String
    let color: Color

    var body: some View {
        Text(number)
            .font(.caption2.bold())
            .monospacedDigit()
            .foregroundColor(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(color))
    }
}

// MARK: - 详情与配置

struct LotteryDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var watch: LotteryWatch

    var body: some View {
        List {
            Section("开奖推送") {
                Toggle("启用此彩种", isOn: $watch.enabled)
                Toggle("开奖后推送号码", isOn: $watch.notifyOnDraw)
                Toggle("开奖前提醒", isOn: $watch.remindBeforeDraw)
                if watch.remindBeforeDraw {
                    Stepper("提前 \(watch.remindMinutes) 分钟", value: $watch.remindMinutes, in: 5...180, step: 5)
                }
                Button("保存配置") {
                    store.updateLotteryWatch(watch)
                    dismiss()
                }
            }

            Section("下期开奖") {
                HStack {
                    Text("预计时间")
                    Spacer()
                    Text(watch.nextDrawDate.formatted(date: .abbreviated, time: .shortened))
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("倒计时")
                    Spacer()
                    Text(watch.countdownText)
                        .foregroundColor(Color(hex: watch.type.color))
                        .fontWeight(.semibold)
                }
                Text(watch.type.scheduleText)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("最近开奖") {
                if watch.draws.isEmpty {
                    Text("暂无开奖记录")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(watch.draws) { draw in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("第 \(draw.issue) 期")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(draw.date)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            HStack(spacing: 4) {
                                ForEach(draw.numbers.prefix(10), id: \.self) { num in
                                    BallView(number: num, color: Color(hex: watch.type.color))
                                }
                                ForEach(draw.special, id: \.self) { num in
                                    BallView(number: num, color: Color(hex: "#FF9500"))
                                }
                            }
                            if let pool = draw.pool, !pool.isEmpty {
                                Text("奖池：\(pool)")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle(watch.type.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 添加彩种

struct AddLotteryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    private var available: [LotteryType] {
        LotteryType.allCases.filter { type in
            !store.lotteryWatches.contains { $0.type == type }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(available) { type in
                    Button {
                        store.addLotteryWatch(type)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: type.color).opacity(0.15))
                                    .frame(width: 40, height: 40)
                                Image(systemName: type.symbol)
                                    .foregroundColor(Color(hex: type.color))
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(type.name)
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                Text(type.scheduleText)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundColor(Color(hex: type.color))
                        }
                    }
                }
                if available.isEmpty {
                    Text("已关注全部彩种")
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("添加彩种")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("完成") { dismiss() }
            }
        }
    }
}
