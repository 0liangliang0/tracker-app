import SwiftUI
import UIKit
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Binding var darkMode: Bool
    @State private var editingCategory: Category? = nil
    @State private var showExport = false
    @State private var showImport = false
    @State private var importText = ""
    @State private var importResult = ""
    @State private var exportedText = ""

    var body: some View {
        NavigationStack {
            List {
                Section("通知") {
                    Toggle("启用提醒", isOn: $store.settings.notificationsEnabled)
                        .onChange(of: store.settings.notificationsEnabled) { _ in
                            store.save()
                            store.refreshNotifications()
                        }
                    Button("重新请求通知权限") {
                        Task { await store.requestNotificationPermission() }
                    }
                    DatePicker("默认提醒时间",
                               selection: defaultTimeBinding,
                               displayedComponents: .hourAndMinute)
                    Toggle("启动时自动检查到期", isOn: $store.settings.autoCheckOnLaunch)
                        .onChange(of: store.settings.autoCheckOnLaunch) { _ in store.save() }
                }

                Section("显示") {
                    Toggle("深色模式", isOn: $darkMode)
                    Toggle("逾期事项优先显示", isOn: $store.settings.showOverdueFirst)
                        .onChange(of: store.settings.showOverdueFirst) { _ in store.save() }
                }

                Section("分类管理") {
                    ForEach(store.categories) { cat in
                        HStack {
                            Image(systemName: cat.symbol)
                                .foregroundColor(Color(hex: cat.colorHex))
                            Text(cat.name)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editingCategory = cat }
                    }
                    Button {
                        editingCategory = Category()
                    } label: {
                        Label("新增分类", systemImage: "plus.circle.fill")
                    }
                }

                Section("数据") {
                    Button {
                        exportedText = store.exportJSON()
                        UIPasteboard.general.string = exportedText
                        showExport = true
                    } label: {
                        Label("导出全部数据（复制到剪贴板）", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        importText = UIPasteboard.general.string ?? ""
                        showImport = true
                    } label: {
                        Label("从剪贴板导入数据", systemImage: "square.and.arrow.down")
                    }
                }

                Section("关于") {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("1.0.0").foregroundColor(.secondary)
                    }
                    Text("事项追踪器 · 支持提醒确认与自动滚动两种更新模式")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("设置")
            .sheet(item: $editingCategory) { cat in
                CategoryEditView(category: cat)
            }
            .alert("已导出", isPresented: $showExport) {
                Button("好", role: .cancel) {}
            } message: {
                Text("JSON 数据已复制到剪贴板，可粘贴保存到备忘录或云盘。")
            }
            .alert("导入数据", isPresented: $showImport) {
                TextField("粘贴 JSON", text: $importText)
                Button("取消", role: .cancel) {}
                Button("导入") {
                    let ok = store.importJSON(importText)
                    importResult = ok ? "导入成功" : "导入失败：格式不正确"
                    showResult = true
                }
            } message: {
                Text("导入将覆盖当前所有事项与分类。")
            }
            .alert(importResult, isPresented: $showResult) {
                Button("好", role: .cancel) {}
            }
        }
    }

    @State private var showResult = false

    private var defaultTimeBinding: Binding<Date> {
        Binding(
            get: {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                let parts = store.settings.defaultReminderTime.split(separator: ":").compactMap { Int($0) }
                comps.hour = parts.first ?? 9
                comps.minute = parts.count > 1 ? parts[1] : 0
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                store.settings.defaultReminderTime = String(format: "%02d:%02d", comps.hour ?? 9, comps.minute ?? 0)
                store.save()
            }
        )
    }
}

struct CategoryEditView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var category: Category

    private var isNew: Bool { !store.categories.contains { $0.id == category.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section("分类信息") {
                    TextField("分类名称", text: $category.name)
                    Picker("图标", selection: $category.symbol) {
                        ForEach(presetSymbols, id: \.self) { symbol in
                            Label(symbol, systemImage: symbol).tag(symbol)
                        }
                    }
                    ColorGrid(selection: $category.colorHex)
                }
                if !isNew {
                    Section {
                        Button(role: .destructive) {
                            store.categories.removeAll { $0.id == category.id }
                            store.items.indices.forEach { idx in
                                if store.items[idx].categoryID == category.id { store.items[idx].categoryID = nil }
                            }
                            store.save()
                            dismiss()
                        } label: {
                            Label("删除分类", systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "新增分类" : "编辑分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard !category.name.isEmpty else { return }
                        if isNew {
                            store.categories.append(category)
                        } else if let idx = store.categories.firstIndex(where: { $0.id == category.id }) {
                            store.categories[idx] = category
                        }
                        store.save()
                        dismiss()
                    }
                }
            }
        }
    }
}
