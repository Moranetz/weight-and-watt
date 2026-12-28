import WidgetKit
import SwiftUI
import AppIntents

struct WeightAndWattEntry: TimelineEntry {
    let date: Date
    let calGap: Int?
    let target: Int?
    let inDeficit: Bool
    let stepsMet: Bool
    let tdee: Int?
    let weightDelta: Double
    let weightSeries: [Double]
}

struct WeightAndWattProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeightAndWattEntry {
        sample()
    }
    func getSnapshot(in context: Context, completion: @escaping (WeightAndWattEntry) -> Void) {
        completion(loadFromGroup() ?? sample())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WeightAndWattEntry>) -> Void) {
        let entry = loadFromGroup() ?? sample()
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func sample() -> WeightAndWattEntry {
        WeightAndWattEntry(date: Date(), calGap: -68, target: 1578, inDeficit: true,
                      stepsMet: true, tdee: 1818, weightDelta: -0.2,
                      weightSeries: [181.0, 180.9, 180.8, 180.6, 180.5, 180.4, 180.3, 180.2, 180.1, 180.0])
    }

    private func loadFromGroup() -> WeightAndWattEntry? {
        let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.melmarion.weightandwatt")?
            .appendingPathComponent("widget.json")
        guard let url, let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WidgetPayload.self, from: data) else { return nil }
        return WeightAndWattEntry(date: decoded.date, calGap: decoded.isToday ? decoded.calGap : nil, target: decoded.target,
                             inDeficit: decoded.isToday && decoded.inDeficit, stepsMet: decoded.isToday && decoded.stepsMet,
                             tdee: decoded.tdee, weightDelta: decoded.weightDelta,
                             weightSeries: decoded.weightSeries)
    }
}

struct WidgetPayload: Codable {
    let date: Date
    let cutoffHour: Int?
    let calGap: Int?
    let target: Int?
    let inDeficit: Bool
    let stepsMet: Bool
    let tdee: Int?
    let weightDelta: Double
    let weightSeries: [Double]

    /// The gap and steps belong to the day they were saved. After the day turns over they are blank.
    var isToday: Bool {
        let cal = Calendar.current, back = -(cutoffHour ?? 0) * 3600
        return cal.isDate(date.addingTimeInterval(TimeInterval(back)), inSameDayAs: Date().addingTimeInterval(TimeInterval(back)))
    }
}

struct WeightAndWattWidgetEntryView: View {
    var entry: WeightAndWattEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall: small
        case .systemMedium: medium
        default: small
        }
    }

    private var calGapText: String {
        entry.calGap.map { $0 <= 0 ? "−\(abs($0))" : "+\($0)" } ?? "—"
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Cal gap").font(.system(size: 10, weight: .medium)).tracking(0.5).foregroundStyle(.secondary)
                Spacer()
                Image(systemName: entry.stepsMet ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12))
                    .foregroundStyle(entry.stepsMet ? Color.accentColor : .secondary.opacity(0.5))
            }
            Text(calGapText)
                .font(.system(size: 36, weight: .light, design: .serif).monospacedDigit())
                .foregroundStyle(entry.inDeficit ? Color.accentColor : .primary)
            Text("\(entry.tdee.map(String.init) ?? "—") maint.")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            HStack(spacing: 4) {
                Image(systemName: entry.weightDelta < 0 ? "arrow.down" : "arrow.up")
                    .font(.system(size: 9))
                Text(String(format: "%.1f lb 7d", abs(entry.weightDelta)))
                    .font(.system(size: 11).monospacedDigit())
            }
            .foregroundStyle(entry.weightDelta < 0 ? Color.accentColor : .secondary)
        }
        .padding(12)
        .containerBackground(for: .widget) { Color(.systemBackground) }
    }

    private var medium: some View {
        HStack(spacing: 14) {
            small.frame(width: 130)
            VStack(alignment: .leading, spacing: 6) {
                Text("Quick log").font(.system(size: 10, weight: .medium)).tracking(0.5).foregroundStyle(.secondary)
                quickButton(label: "+250 cal", intent: QuickAddCalories(amount: 250))
                quickButton(label: "+500 cal", intent: QuickAddCalories(amount: 500))
                quickButton(label: "Weigh-in", intent: QuickWeighIn())
                Spacer(minLength: 0)
                Text("Maint \(entry.tdee.map(String.init) ?? "—") kcal")
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.7))
            }
        }
        .padding(12)
        .containerBackground(for: .widget) { Color(.systemBackground) }
    }

    private func quickButton<I: AppIntent>(label: String, intent: I) -> some View {
        Button(intent: intent) {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }
}

@main
struct WeightAndWattWidget: Widget {
    let kind = "WeightAndWattWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WeightAndWattProvider()) { entry in
            WeightAndWattWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Weight & Watt")
        .description("Today's cal gap and weight trend.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
