import SwiftUI

@main
struct WeightAndWattWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchDashboardView()
        }
    }
}

struct WatchPayload: Codable {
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

    /// The gap and steps belong to the day they were saved. After the day turns over they are blank.
    var isToday: Bool {
        let cal = Calendar.current, back = -(cutoffHour ?? 0) * 3600
        return cal.isDate(date.addingTimeInterval(TimeInterval(back)), inSameDayAs: Date().addingTimeInterval(TimeInterval(back)))
    }
}

@MainActor
final class WatchSync: ObservableObject {
    @Published var payload: WatchPayload?
    @Published var lastUpdated: Date?

    private let appGroup = "group.com.melmarion.weightandwatt"
    private var url: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("widget.json")
    }

    func load() {
        guard let url, let data = try? Data(contentsOf: url) else { return }
        payload = try? JSONDecoder().decode(WatchPayload.self, from: data)
        lastUpdated = Date()
    }
}

struct WatchDashboardView: View {
    @StateObject private var sync = WatchSync()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let p = sync.payload {
                    let gap = p.isToday ? p.calGap : nil
                    let steps = p.isToday && p.stepsMet
                    let energy = p.energyUnit.flatMap(EnergyUnit.init) ?? .kcal
                    let weight = p.weightUnit.flatMap(WeightUnit.init) ?? .lb
                    let change = weight.fromPounds(p.weightDelta)
                    Text(gap.map { energy.fromKcal(abs($0)).formatted() } ?? "—")
                        .font(.custom("Rockwell-Bold", size: 42))
                        .foregroundStyle((gap ?? 0) > 0 ? Palette.gold : Palette.onField)
                    Text(gap.map { $0 <= 0 ? "\(energy.label) left today" : "\(energy.label) over target" } ?? (p.tdee == nil ? "No estimate yet" : "Nothing from today yet"))
                    if let burn = p.tdee { Text("You burn \(energy.fromKcal(burn).formatted()) \(energy.label) a day") }
                    Text(String(format: "%@%.1f %@ this week", change < 0 ? "−" : "+", abs(change), weight.label))
                    Text(steps ? "Step goal met" : "Step goal not met yet")
                    if let last = sync.lastUpdated {
                        Text("Updated \(last.formatted(date: .omitted, time: .shortened))")
                            .font(.footnote)
                    }
                } else {
                    Text("Open Weight & Watt on your iPhone to sync today's number.")
                }
            }
            .font(.body)
            .foregroundStyle(Palette.onField)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
        .background(Palette.field.ignoresSafeArea())
        .onAppear { sync.load() }
    }
}
