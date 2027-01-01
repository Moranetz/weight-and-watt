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
    var weightUnit = WeightUnit.lb
    var energyUnit = EnergyUnit.kcal
    var onTheScale: String? = nil
    var pretzel = false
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
                      weightSeries: [181.0, 180.9, 180.8, 180.6, 180.5, 180.4, 180.3, 180.2, 180.1, 180.0],
                      onTheScale: "+2.3 lb, mostly water", pretzel: true)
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
                             weightSeries: decoded.weightSeries,
                             weightUnit: decoded.weightUnit.flatMap(WeightUnit.init) ?? .lb,
                             energyUnit: decoded.energyUnit.flatMap(EnergyUnit.init) ?? .kcal,
                             onTheScale: decoded.isToday ? decoded.onTheScale : nil,
                             pretzel: decoded.isToday && decoded.pretzel == true)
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
    // Missing in a file written by an older version of the app.
    let weightUnit: String?
    let energyUnit: String?
    let onTheScale: String?
    let pretzel: Bool?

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

    private func energy(_ kcal: Int) -> String { entry.energyUnit.fromKcal(kcal).formatted() }

    private var gapNote: String {
        guard let gap = entry.calGap else { return entry.tdee == nil ? "No estimate yet" : "Nothing from today yet" }
        let unit = entry.energyUnit == .kJ ? "kJ" : "calories"
        return gap > 0 ? "\(unit) over target" : "\(unit) left today"
    }

    private var weightNote: String {
        if let today = entry.onTheScale { return today }
        let change = entry.weightUnit.fromPounds(entry.weightDelta)
        return String(format: "%@%.1f %@ this week", change < 0 ? "−" : "+", abs(change), entry.weightUnit.label)
    }

    private var today: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Text(entry.calGap.map { energy(abs($0)) } ?? "—")
                    .font(.custom("Rockwell-Bold", fixedSize: 40))
                    .foregroundStyle((entry.calGap ?? 0) > 0 ? Palette.gold : Palette.onField)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 4)
                if entry.pretzel { Pretzel(width: 44).padding(.top, 2) }
            }
            Text(gapNote).font(.system(size: 14, weight: .semibold)).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Text(weightNote).font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.onField)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var small: some View {
        today.containerBackground(for: .widget) { Palette.field }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            today
            VStack(spacing: 7) {
                quickButton(label: "+250 kcal", intent: QuickAddCalories(amount: 250))
                quickButton(label: "+500 kcal", intent: QuickAddCalories(amount: 500))
                quickButton(label: "Weigh in", intent: QuickWeighIn())
            }
            .frame(width: 118)
        }
        .containerBackground(for: .widget) { Palette.field }
    }

    private func quickButton<I: AppIntent>(label: String, intent: I) -> some View {
        Button(intent: intent) {
            Text(label)
                .font(.system(size: 14, weight: .bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.gold, in: RoundedRectangle(cornerRadius: 9))
                .foregroundStyle(Palette.ink)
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
        .description("What's left to eat today, and what the scale said.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
