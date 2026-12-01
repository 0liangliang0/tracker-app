import SwiftUI

struct AddEditItemView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var item: TrackerItem
    @State private var tagInput = ""

    private var isNew: Bool { !store.items.contains { $0.id == item.id } }
    private let weekdaySymbols = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("事项名称", text: $item.title)
                    TextField("备注（可选）", text: $item.note, axis: .vertical)
                        .lineLimit(2...4)
                    Picker("分类", selection: $item.categoryID) {
                        Text("无分类").tag(nil as UUID?)
                        ForEach(store.categories) { cat in
                            Text(cat.name).tag(cat.id as UUID?)
                        }
                    }
                    Picker("优先级", selection: $item.priority) {
                        ForEach(Priority.allCases) { p in
                            Label(p.label, systemImage: p.icon).tag(p)
                        }
                    }
                }

                Section("图标与颜色") {
                    SymbolGrid(selection: $item.symbol)
                    ColorGrid(selection: $item.colorHex)
                }

                Section("标签") {
                    ForEach(item.tags, id: \.self) { tag in
                        HStack {
                            TagChip(text: tag, color: Color(hex: item.colorHex))
                            Spacer()
                            Button(role: .destructive) {
                                item.tags.removeAll { $0 == tag }
                            } label: {
                                Image(systemName: "xmark.circle")
                            }
                        }
                    }
                    HStack {
                        TextField("输入标签", text: $tagInput)
                            .onSubmit { addTag() }
                        Button("添加") { addTag() }
                    }
                }

                Section("更新频次") {
                    Stepper("每 \(item.frequency.value) \(item.frequency.unit.label)",
                            value: $item.frequency.value, in: 1...365)
                    Picker("单位", selection: $item.frequency.unit) {
                        ForEach(FrequencyUnit.allCases) { unit in
                            Text(unit.label).tag(unit)
                        }
                    }
                    if item.frequency.unit == .week {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("固定星期（留空则按周数滚动）").font(.caption).foregroundColor(.secondary)
                            HStack(spacing: 6) {
                                ForEach(0..<7, id: \.self) { day in
                                    Button {
                                        if item.frequency.weekdays.contains(day) {
                                            item.frequency.weekdays.removeAll { $0 == day }
                                        } else {
                                            item.frequency.weekdays.append(day)
                                        }
                                    } label: {
                                        Text(weekdaySymbols[day])
                                            .font(.caption.weight(.semibold))
                                            .frame(width: 28, height: 28)
                                            .foregroundColor(item.frequency.weekdays.contains(day) ? .white : .primary)
                                            .background(item.frequency.weekdays.contains(day)
                                                        ? Color(hex: item.colorHex)
                                                        : Color.secondary.opacity(0.12),
                                                        in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    Text("当前规则：\(item.frequency.displayText)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section("更新方式") {
                    Picker("模式", selection: $item.updateMode) {
                        ForEach(UpdateMode.allCases) { mode in
                            Label(mode.label, systemImage: mode.icon).tag(mode)
                        }
                    }
                    Text(item.updateMode.hint)
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Toggle("启用提醒", isOn: $item.reminderEnabled)
                    if item.reminderEnabled {
                        DatePicker("提醒时间", selection: reminderDateBinding,
                                   displayedComponents: .hourAndMinute)
                    }
                    DatePicker("首次到期时间", selection: $item.nextUpdateAt,
                               displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle(isNew ? "新增事项" : "编辑事项")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
        }
    }

    private func addTag() {
        let tag = tagInput.trimmingCharacters(in: .whitespaces)
        guard !tag.isEmpty, !item.tags.contains(tag) else { return }
        item.tags.append(tag)
        tagInput = ""
    }

    private func save() {
        guard !item.title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if isNew {
            store.addItem(item)
        } else {
            store.updateItem(item)
        }
        dismiss()
    }

    private var reminderDateBinding: Binding<Date> {
        Binding(
            get: {
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                let parts = item.reminderTime.split(separator: ":").compactMap { Int($0) }
                comps.hour = parts.first ?? 9
                comps.minute = parts.count > 1 ? parts[1] : 0
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { newDate in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                item.reminderTime = String(format: "%02d:%02d", comps.hour ?? 9, comps.minute ?? 0)
            }
        )
    }
}
