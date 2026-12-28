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
                    Text(gap.map { $0 <= 0 ? "−\(abs($0))" : "+\($0)" } ?? "—")
                        .font(.system(size: 36, weight: .light, design: .serif).monospacedDigit())
                        .foregroundStyle((gap ?? 1) <= 0 ? Color.green : Color.primary)
                    Text(gap.map { $0 <= 0 ? "under target" : "over target" } ?? (p.tdee == nil ? "no estimate yet" : "nothing from today yet"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Maint").font(.system(size: 9)).foregroundStyle(.secondary)
                            Text(p.tdee.map(String.init) ?? "—").font(.system(size: 14, weight: .medium).monospacedDigit())
                        }
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text("7d Δ").font(.system(size: 9)).foregroundStyle(.secondary)
                            Text(String(format: "%@%.1f lb",
                                        p.weightDelta < 0 ? "−" : "+",
                                        abs(p.weightDelta)))
                                .font(.system(size: 14, weight: .medium).monospacedDigit())
                                .foregroundStyle(p.weightDelta < 0 ? Color.green : .primary)
                        }
                    }
                    HStack(spacing: 6) {
                        Image(systemName: steps ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(steps ? Color.green : .secondary)
                        Text(steps ? "Step goal met" : "Step goal pending")
                            .font(.system(size: 11))
                    }
                    if let last = sync.lastUpdated {
                        Text("Updated \(last.formatted(date: .omitted, time: .shortened))")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary.opacity(0.6))
                    }
                } else {
                    Text("Open Weight & Watt on your iPhone to sync today's number.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
        .onAppear { sync.load() }
    }
}
