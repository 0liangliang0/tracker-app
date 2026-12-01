import SwiftUI

struct ItemDetailView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let itemID: UUID
    @State private var showEdit = false
    @State private var showDeleteConfirm = false

    private var item: TrackerItem? {
        store.items.first { $0.id == itemID }
    }

    var body: some View {
        Group {
            if let item {
                detailView(item: item)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "questionmark.circle")
                        .font(.largeTitle)
                    Text("事项不存在或已删除")
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("事项详情")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func detailView(item: TrackerItem) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                header(item: item)

                Card {
                    Label("追踪配置", systemImage: "slider.horizontal.3")
                        .font(.headline)
                    Divider().padding(.vertical, 4)
                    infoRow(icon: "folder", label: "分类",
                            value: store.category(for: item)?.name ?? "无分类")
                    infoRow(icon: item.priority.icon, label: "优先级", value: item.priority.label)
                    infoRow(icon: "repeat", label: "更新频次", value: item.frequency.displayText)
                    infoRow(icon: item.updateMode.icon, label: "更新方式", value: item.updateMode.label)
                    infoRow(icon: "bell", label: "提醒",
                            value: item.reminderEnabled ? "\(item.reminderTime) 提醒" : "关闭")
                    infoRow(icon: "calendar", label: "下次更新",
                            value: item.nextUpdateAt.formatted(date: .abbreviated, time: .shortened))
                    infoRow(icon: "flame", label: "连续更新", value: "\(item.streak) 次")
                    if !item.tags.isEmpty {
                        HStack {
                            Label("标签", systemImage: "tag")
                            Spacer()
                            HStack(spacing: 4) {
                                ForEach(item.tags, id: \.self) { tag in
                                    TagChip(text: tag, color: Color(hex: item.colorHex))
                                }
                            }
                        }
                        .font(.subheadline)
                    }
                }

                if !item.note.isEmpty {
                    Card {
                        Label("备注", systemImage: "note.text").font(.headline)
                        Text(item.note)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.top, 4)
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        store.confirmUpdate(item)
                    } label: {
                        Label("确认更新", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: "#34C759"), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundColor(.white)
                    }
                    Button {
                        store.confirmUpdate(item, skipped: true)
                    } label: {
                        Label("跳过", systemImage: "forward.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        store.togglePause(item)
                    } label: {
                        Label(item.paused ? "恢复追踪" : "暂停追踪",
                              systemImage: item.paused ? "play.circle" : "pause.circle")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    }
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: "#FF3B30").opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    }
                }

                historySection(item: item)
            }
            .padding()
        }
        .sheet(isPresented: $showEdit) {
            if let item { AddEditItemView(item: item) }
        }
        .alert("确认删除？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                store.deleteItem(item)
                dismiss()
            }
        } message: {
            Text("删除后该事项及其更新历史将无法恢复。")
        }
    }

    private func header(item: TrackerItem) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color(hex: item.colorHex).opacity(0.16))
                    .frame(width: 72, height: 72)
                Image(systemName: item.symbol)
                    .font(.system(size: 32))
                    .foregroundColor(Color(hex: item.colorHex))
            }
            Text(item.title)
                .font(.title2.bold())
            Text(item.dueText)
                .font(.subheadline)
                .foregroundColor(item.isOverdue ? Color(hex: "#FF3B30") : .secondary)
            if item.paused {
                TagChip(text: "已暂停", color: .secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func infoRow(icon: String, label: String, value: String) -> some View {
        HStack {
            Label(label, systemImage: icon)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .padding(.vertical, 2)
    }

    private func historySection(item: TrackerItem) -> some View {
        Card {
            HStack {
                Label("更新历史", systemImage: "clock.arrow.circlepath")
                    .font(.headline)
                Spacer()
                Text("共 \(item.history.count) 条")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            if item.history.isEmpty {
                Text("暂无记录")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.top, 6)
            } else {
                ForEach(item.history.sorted(by: { $0.at > $1.at }).prefix(20)) { record in
                    HStack {
                        Image(systemName: record.kind == .auto ? "arrow.triangle.2.circlepath"
                              : record.kind == .skipped ? "forward" : "checkmark.circle")
                            .foregroundColor(record.kind == .auto ? Color(hex: "#34C759") : .secondary)
                        Text(record.kindLabel)
                        Spacer()
                        Text(record.at.formatted(date: .abbreviated, time: .shortened))
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                    .padding(.vertical, 3)
                }
            }
        }
    }
}
