import SwiftUI

struct StatsView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 12) {
                        StatBadge(title: "全部事项", value: "\(store.items.count)", color: Color(hex: "#007AFF"))
                        StatBadge(title: "追踪中", value: "\(store.activeCount)", color: Color(hex: "#34C759"))
                        StatBadge(title: "已逾期", value: "\(store.overdueCount)", color: Color(hex: "#FF3B30"))
                        StatBadge(title: "累计更新", value: "\(store.totalUpdates)", color: Color(hex: "#FF9500"))
                    }

                    Card {
                        Label("更新方式", systemImage: "arrow.left.arrow.right").font(.headline)
                        HStack(spacing: 12) {
                            modeStat(label: "提醒确认", count: store.manualCount, color: Color(hex: "#FF9500"))
                            modeStat(label: "自动滚动", count: store.autoCount, color: Color(hex: "#34C759"))
                        }
                        .padding(.top, 8)
                    }

                    Card {
                        Label("分类分布", systemImage: "square.grid.2x2").font(.headline)
                        ForEach(store.categories) { cat in
                            let count = store.items.filter { $0.categoryID == cat.id }.count
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Label(cat.name, systemImage: cat.symbol)
                                        .foregroundColor(Color(hex: cat.colorHex))
                                    Spacer()
                                    Text("\(count)")
                                        .foregroundColor(.secondary)
                                }
                                .font(.subheadline)
                                ProgressView(value: store.items.isEmpty ? 0 : Double(count) / Double(store.items.count))
                                    .tint(Color(hex: cat.colorHex))
                            }
                            .padding(.top, 6)
                        }
                        let uncategorized = store.items.filter { $0.categoryID == nil }.count
                        if uncategorized > 0 {
                            HStack {
                                Label("未分类", systemImage: "questionmark.circle")
                                Spacer()
                                Text("\(uncategorized)").foregroundColor(.secondary)
                            }
                            .font(.subheadline)
                            .padding(.top, 6)
                        }
                    }

                    Card {
                        Label("优先级分布", systemImage: "flag").font(.headline)
                        ForEach(Priority.allCases) { p in
                            HStack {
                                Label(p.label, systemImage: p.icon)
                                    .foregroundColor(Color(hex: p.color))
                                Spacer()
                                Text("\(store.items.filter { $0.priority == p }.count)")
                                    .foregroundColor(.secondary)
                            }
                            .font(.subheadline)
                            .padding(.top, 6)
                        }
                    }

                    if let summary = store.lastAutoUpdateSummary {
                        Card {
                            Label(summary, systemImage: "checkmark.circle.fill")
                                .foregroundColor(Color(hex: "#34C759"))
                                .font(.subheadline)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("统计")
        }
    }

    private func modeStat(label: String, count: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(count)")
                .font(.title2.bold())
                .foregroundColor(color)
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}
