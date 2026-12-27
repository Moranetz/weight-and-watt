import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let snapshots: [DailySnapshot]
    /// Nil while there is no maintenance estimate, in which case no gap is shown.
    let calorieTarget: Int?
    let onTapDay: (DailySnapshot) -> Void

    // HealthKit day-buckets the query range whether or not there is a sample in it, so a
    // brand-new connection queries in with N rows of "—" instead of zero rows. That reads
    // as fabricated history rather than an honest "nothing logged yet."
    private var hasAnyRealData: Bool {
        snapshots.contains { $0.weightLb != nil || $0.caloriesEaten != nil || $0.steps != nil }
    }

    // A system NavigationStack + toolbar here rendered its own translucent nav-bar
    // material over the warm ground, blending into a muddy grey band the paper world
    // never has elsewhere. Every other sheet in the app (Settings, the entry sheets)
    // draws its own header instead of asking UIKit for one; History now matches them.
    var body: some View {
        SwiftUI.Group {
            if hasAnyRealData {
                ScrollView {
                    VStack(spacing: 0) {
                        header
                        LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                            ForEach(grouped) { group in
                                Section {
                                    ForEach(group.days) { day in
                                        row(day)
                                            .background(Palette.paper)
                                        if day.id != group.days.last?.id {
                                            Hairline().padding(.leading, Theme.gutter)
                                        }
                                    }
                                } header: {
                                    HStack {
                                        Text("Week of \(group.weekStart, format: .dateTime.month(.abbreviated).day())")
                                            .sectionLabel()
                                        Spacer()
                                    }
                                    .padding(.horizontal, Theme.gutter)
                                    .padding(.top, 24)
                                    .padding(.bottom, 8)
                                    .background(Palette.paper)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 40)
                }
            } else {
                VStack(spacing: 0) {
                    header
                    noHistoryYet
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .background(SunWash())
        .foregroundStyle(Palette.ink)
    }

    private var header: some View {
        HStack {
            Text("History")
                .font(Theme.titleFont)
            Spacer()
            Button("Done") {
                Haptics.tap()
                dismiss()
            }
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(Palette.green)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 12)
        .padding(.bottom, 20)
    }

    private var noHistoryYet: some View {
        VStack(spacing: 10) {
            Text("No history yet")
                .font(.system(.title2, design: .serif).weight(.light))
            Text("Weigh-ins and calories you log will show up here, one row per day.")
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 100)
    }

    private struct Group: Identifiable {
        let weekStart: Date
        // Not the date itself: a day's ID is its date too, so a week and its first day looked
        // like the same item and the list dropped that day.
        var id: String { "week-\(weekStart.timeIntervalSinceReferenceDate)" }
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
        let gap: Int? = {
            guard let eaten = day.caloriesEaten, let target = calorieTarget else { return nil }
            return settings.energyUnit.fromKcal(eaten - target)
        }()
        let weightStr = day.weightLb.map { String(format: "%.1f", settings.weightUnit.fromPounds($0)) } ?? "—"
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
                        .foregroundStyle(Palette.inkSecondary.opacity(0.7))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(weightStr)
                        .font(Theme.valueFont)
                    Text(day.caloriesEaten.map { settings.energyUnit.fromKcal($0).formatted() } ?? "—")
                        .font(.system(size: 13).monospacedDigit())
                        .foregroundStyle(Palette.inkSecondary)
                }
                .frame(width: 80, alignment: .trailing)
                gapBadge(gap)
                    .frame(width: 64, alignment: .trailing)
            }
            .padding(.horizontal, Theme.gutter)
            .frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle())
    }

    @ViewBuilder
    private func gapBadge(_ gap: Int?) -> some View {
        if let gap {
            let signed = gap >= 0 ? "+\(gap)" : "−\(abs(gap))"
            Text(signed)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(gap <= 0 ? Color.accentColor : Palette.inkSecondary)
        } else {
            Text("—")
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(Palette.inkSecondary.opacity(0.4))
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
