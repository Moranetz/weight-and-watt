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
    let calGap: Int
    let target: Int
    let inDeficit: Bool
    let stepsMet: Bool
    let tdee: Int
    let weightDelta: Double
    let weightSeries: [Double]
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
                    Text(p.inDeficit ? "−\(abs(p.calGap))" : "+\(p.calGap)")
                        .font(.system(size: 36, weight: .light, design: .serif).monospacedDigit())
                        .foregroundStyle(p.inDeficit ? Color.green : Color.primary)
                    Text(p.inDeficit ? "under target" : "over target")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    HStack {
                        VStack(alignment: .leading) {
                            Text("Maint").font(.system(size: 9)).foregroundStyle(.secondary)
                            Text("\(p.tdee)").font(.system(size: 14, weight: .medium).monospacedDigit())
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
                        Image(systemName: p.stepsMet ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(p.stepsMet ? Color.green : .secondary)
                        Text(p.stepsMet ? "Step goal met" : "Step goal pending")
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
