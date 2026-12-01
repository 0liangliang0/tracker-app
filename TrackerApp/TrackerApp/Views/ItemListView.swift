import SwiftUI

struct ItemListView: View {
    @EnvironmentObject var store: Store
    @State private var editingItem: TrackerItem? = nil
    @State private var path: [UUID] = []
    @State private var showFilter = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if store.items.isEmpty {
                    emptyState
                } else {
                    ForEach(store.filteredItems) { item in
                        NavigationLink(value: item.id) {
                            ItemRow(item: item)
                                .contextMenu {
                                    Button {
                                        store.confirmUpdate(item)
                                    } label: {
                                        Label("确认更新", systemImage: "checkmark.circle")
                                    }
                                    Button {
                                        store.togglePause(item)
                                    } label: {
                                        Label(item.paused ? "恢复追踪" : "暂停追踪",
                                              systemImage: item.paused ? "play.circle" : "pause.circle")
                                    }
                                    Button(role: .destructive) {
                                        store.deleteItem(item)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button {
                                store.confirmUpdate(item)
                            } label: {
                                Label("更新", systemImage: "checkmark")
                            }
                            .tint(.green)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteItem(item)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .searchable(text: $store.searchText, prompt: "搜索事项、备注或标签")
            .navigationTitle("事项追踪")
            .navigationDestination(for: UUID.self) { id in
                if let item = store.items.first(where: { $0.id == id }) {
                    ItemDetailView(itemID: id)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showFilter = true
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editingItem = TrackerItem()
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                    }
                }
            }
            .sheet(item: $editingItem) { item in
                AddEditItemView(item: item)
            }
            .sheet(isPresented: $showFilter) {
                FilterView()
            }
            .onReceive(NotificationCenter.default.publisher(for: .selectItem)) { output in
                if let uuid = output.object as? UUID { path = [uuid] }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "checklist")
                .font(.system(size: 56))
                .foregroundColor(.secondary.opacity(0.5))
            Text("还没有追踪事项")
                .font(.headline)
            Text("点击右上角 + 添加，设置频次后 App 会按时提醒或自动滚动")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 80)
    }
}

struct ItemRow: View {
    @EnvironmentObject var store: Store
    let item: TrackerItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: item.colorHex).opacity(0.16))
                    .frame(width: 42, height: 42)
                Image(systemName: item.symbol)
                    .foregroundColor(Color(hex: item.colorHex))
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.headline)
                        .lineLimit(1)
                    if item.paused {
                        Image(systemName: "pause.circle")
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                }
                HStack(spacing: 8) {
                    if let cat = store.category(for: item) {
                        TagChip(text: cat.name, color: Color(hex: cat.colorHex))
                    }
                    TagChip(text: item.frequency.displayText, color: .secondary)
                    if item.updateMode == .auto {
                        TagChip(text: "自动", color: Color(hex: "#34C759"))
                    }
                }
                Text(item.dueText)
                    .font(.caption)
                    .foregroundColor(item.isOverdue ? Color(hex: "#FF3B30") : .secondary)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 4) {
                Image(systemName: item.priority.icon)
                    .foregroundColor(Color(hex: item.priority.color))
                Text(item.priority.label)
                    .font(.caption2)
                    .foregroundColor(Color(hex: item.priority.color))
            }
        }
        .padding(.vertical, 4)
        .opacity(item.paused ? 0.55 : 1)
    }
}

struct FilterView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("分类") {
                    Button {
                        store.selectedCategoryID = nil
                    } label: {
                        HStack {
                            Text("全部分类")
                            Spacer()
                            if store.selectedCategoryID == nil { Image(systemName: "checkmark") }
                        }
                    }
                    ForEach(store.categories) { cat in
                        Button {
                            store.selectedCategoryID = cat.id
                        } label: {
                            HStack {
                                Label(cat.name, systemImage: cat.symbol)
                                    .foregroundColor(Color(hex: cat.colorHex))
                                Spacer()
                                if store.selectedCategoryID == cat.id { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
                Section("排序") {
                    Picker("排序方式", selection: $store.sortOption) {
                        ForEach(SortOption.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    Toggle("逾期优先", isOn: $store.showOverdueFirst)
                    Toggle("只看逾期", isOn: $store.onlyOverdue)
                }
            }
            .navigationTitle("筛选")
            .toolbar {
                Button("完成") { dismiss() }
            }
        }
    }
}
