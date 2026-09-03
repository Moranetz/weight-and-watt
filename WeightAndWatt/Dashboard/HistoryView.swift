import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let snapshots: [DailySnapshot]
    let calorieTarget: Int
    let onTapDay: (DailySnapshot) -> Void

    // HealthKit day-buckets the query range whether or not there is a sample in it, so a
    // brand-new connection queries in with N rows of "—" instead of zero rows. That reads
    // as fabricated history rather than an honest "nothing logged yet."
    private var hasAnyRealData: Bool {
        snapshots.contains { $0.weightLb != nil || $0.caloriesEaten != nil || $0.steps != nil }
    }

    var body: some View {
        NavigationStack {
            SwiftUI.Group {
                if hasAnyRealData {
                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                            ForEach(grouped, id: \.weekStart) { group in
                                Section {
                                    ForEach(group.days) { day in
                                        row(day)
                                            .background(Color(.systemBackground))
                                        if day.id != group.days.last?.id {
                                            Hairline().padding(.leading, Theme.gutter)
                                        }
                                    }
                                } header: {
                                    HStack {
                                        Text(group.weekStart, format: .dateTime.month(.abbreviated).day())
                                            .sectionLabel()
                                        Spacer()
                                        Text("Week of")
                                            .sectionLabel()
                                    }
                                    .padding(.horizontal, Theme.gutter)
                                    .padding(.top, 24)
                                    .padding(.bottom, 8)
                                    .background(Color(.systemBackground))
                                }
                            }
                        }
                        Spacer(minLength: 40)
                    }
                } else {
                    noHistoryYet
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var noHistoryYet: some View {
        VStack(spacing: 10) {
            Text("No history yet")
                .font(.system(.title2, design: .serif).weight(.light))
            Text("Weigh-ins and calories you log will show up here, one row per day.")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }

    private struct Group {
        let weekStart: Date
        let days: [DailySnapshot]
    }

    private var grouped: [Group] {
        let cal = Calendar.current
        let buckets = Dictionary(grouping: snapshots.reversed()) { day -> Date in
            cal.dateInterval(of: .weekOfYear, for: day.date)?.start ?? day.date
        }
        return buckets.keys.sorted(by: >).map { key in
            Group(weekStart: key, days: buckets[key]!.sorted(by: { $0.date > $1.date }))
        }
    }

    private func row(_ day: DailySnapshot) -> some View {
        let gap = (day.caloriesEaten ?? 0) - calorieTarget
        let weightStr: String = {
            guard let lb = day.weightLb else { return "—" }
            switch settings.weightUnit {
            case .lb: return String(format: "%.1f", lb)
            case .kg: return String(format: "%.1f", lb * 0.453592)
            }
        }()
        return Button {
            Haptics.tap()
            onTapDay(day)
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day())
                        .font(Theme.labelFont)
                    Text(relativeLabel(for: day.date))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary.opacity(0.7))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(weightStr)
                        .font(Theme.valueFont)
                    Text(day.caloriesEaten.map { "\($0.formatted())" } ?? "—")
                        .font(.system(size: 13).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(width: 80, alignment: .trailing)
                gapBadge(gap, hasCalories: day.caloriesEaten != nil)
                    .frame(width: 64, alignment: .trailing)
            }
            .padding(.horizontal, Theme.gutter)
            .frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle())
    }

    @ViewBuilder
    private func gapBadge(_ gap: Int, hasCalories: Bool) -> some View {
        if !hasCalories {
            Text("—")
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(.secondary.opacity(0.4))
        } else {
            let signed = gap >= 0 ? "+\(gap)" : "−\(abs(gap))"
            Text(signed)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(gap <= 0 ? Color.accentColor : .secondary)
        }
    }

    private func relativeLabel(for date: Date) -> String {
        let cal = Calendar.current
        let nowBucket = cal.dayBucket(for: Date(), cutoffHour: settings.dayCutoffHour)
        let days = cal.dateComponents([.day], from: date, to: nowBucket).day ?? 0
        if days == 0 { return "today" }
        if days == 1 { return "yesterday" }
        return "\(days)d ago"
    }
}
