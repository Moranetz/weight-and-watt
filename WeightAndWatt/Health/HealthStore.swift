import Foundation
import HealthKit
import SwiftUI

@MainActor
final class HealthStore: ObservableObject {
    enum AuthState: Equatable {
        case unknown, requesting, authorized, denied, unavailable
    }

    @Published var auth: AuthState = .unknown
    @Published var snapshots: [DailySnapshot] = []
    /// Both weigh-ins and calories were turned off on Apple's sheet, so nothing logged here can be kept.
    @Published private(set) var savingRefused = false
    @Published var isLoading = false
    @Published var lastError: String?

    /// Days of history loaded. The dashboard's longest chart is 90 days.
    nonisolated static let historyDays = 90

    private let store = HKHealthStore()
    private var observing = false

    /// Hour at which a new day starts, as set in Settings. Read here so that every refresh,
    /// including the ones HealthKit triggers in the background, buckets days the same way.
    private var cutoffHour: Int { UserDefaults.standard.integer(forKey: "dayCutoffHour") }

    private let stepType    = HKQuantityType(.stepCount)
    private let weightType  = HKQuantityType(.bodyMass)
    private let dietaryType = HKQuantityType(.dietaryEnergyConsumed)
    private let activeType  = HKQuantityType(.activeEnergyBurned)
    private let proteinType = HKQuantityType(.dietaryProtein)
    private let fatType     = HKQuantityType(.dietaryFatTotal)
    private let carbType    = HKQuantityType(.dietaryCarbohydrates)

    private var readTypes: Set<HKObjectType> {
        [stepType, weightType, dietaryType, activeType, proteinType, fatType, carbType]
    }
    private var writeTypes: Set<HKSampleType> {
        [weightType, dietaryType, proteinType, fatType, carbType]
    }

    init() {
        if !HKHealthStore.isHealthDataAvailable() {
            auth = .unavailable
        }
    }

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            auth = .unavailable
            return
        }
        auth = .requesting
        do {
            try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
            auth = .authorized
            // This call succeeds whatever was chosen on Apple's sheet. An app is never told that
            // reading was refused, but it can ask whether it may write.
            savingRefused = [weightType, dietaryType].allSatisfy { store.authorizationStatus(for: $0) == .sharingDenied }
            await refresh()
            startObserving()
        } catch {
            auth = .denied
            lastError = error.localizedDescription
        }
    }

    #if DEBUG
    /// Fleet-loop capture only: shows the real "connected, zero entries yet" day-one
    /// state without a live HealthKit permission prompt blocking the screenshot.
    func debugForceEmptyAuthorized() {
        auth = .authorized
        snapshots = []
    }
    #endif

    func openIOSSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
        #endif
    }

    func seedDemoSamples() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let cal = Calendar.current
        let mock = MockData.thirtyDays()
        var samples: [HKQuantitySample] = []
        for snap in mock {
            let day = cal.entryDate(forBucket: snap.date, cutoffHour: cutoffHour)
            if let lb = snap.weightLb {
                let q = HKQuantity(unit: .pound(), doubleValue: lb)
                samples.append(HKQuantitySample(type: weightType, quantity: q, start: day, end: day))
            }
            if let kcal = snap.caloriesEaten {
                let q = HKQuantity(unit: .kilocalorie(), doubleValue: Double(kcal))
                samples.append(HKQuantitySample(type: dietaryType, quantity: q, start: day, end: day))
            }
            if let active = snap.activeEnergyKcal {
                let q = HKQuantity(unit: .kilocalorie(), doubleValue: Double(active))
                samples.append(HKQuantitySample(type: activeType, quantity: q, start: day, end: day))
            }
            if let steps = snap.steps {
                let q = HKQuantity(unit: .count(), doubleValue: Double(steps))
                samples.append(HKQuantitySample(type: stepType, quantity: q, start: day, end: day))
            }
        }
        do {
            try await store.save(samples)
            await refresh()
        } catch {
            lastError = "Seed failed: \(error.localizedDescription)"
        }
    }

    func startObserving() {
        // Asking for access again must not stack a second set of observers on the first.
        guard auth == .authorized, !observing else { return }
        observing = true
        for type in [stepType, weightType, dietaryType, activeType] {
            let q = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, _ in
                Task { @MainActor in await self?.refresh() }
                completion()
            }
            store.execute(q)
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }

    func refresh(days: Int = HealthStore.historyDays) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        isLoading = true
        defer { isLoading = false }

        let cal = Calendar.current
        let cutoffHour = self.cutoffHour
        let endBucket = cal.dayBucket(for: Date(), cutoffHour: cutoffHour)
        guard let startBucket = cal.date(byAdding: .day, value: -(days - 1), to: endBucket) else { return }
        let queryStart = cal.date(byAdding: .hour, value: cutoffHour, to: startBucket) ?? startBucket
        let queryEnd = cal.date(byAdding: .hour, value: cutoffHour, to: cal.date(byAdding: .day, value: 1, to: endBucket) ?? Date()) ?? Date()

        async let steps   = dailySum(quantity: stepType,    unit: .count(),       start: queryStart, end: queryEnd, cutoffHour: cutoffHour)
        async let cals    = dailySum(quantity: dietaryType, unit: .kilocalorie(), start: queryStart, end: queryEnd, cutoffHour: cutoffHour)
        async let active  = dailySum(quantity: activeType,  unit: .kilocalorie(), start: queryStart, end: queryEnd, cutoffHour: cutoffHour)
        async let weight  = dailyEarliest(quantity: weightType, unit: .pound(),   start: queryStart, end: queryEnd, cutoffHour: cutoffHour)
        async let protein = dailySum(quantity: proteinType, unit: .gram(),        start: queryStart, end: queryEnd, cutoffHour: cutoffHour)
        async let fat     = dailySum(quantity: fatType,     unit: .gram(),        start: queryStart, end: queryEnd, cutoffHour: cutoffHour)
        async let carb    = dailySum(quantity: carbType,    unit: .gram(),        start: queryStart, end: queryEnd, cutoffHour: cutoffHour)

        let (s, c, a, w, p, f, cb) = await (steps, cals, active, weight, protein, fat, carb)

        var built: [DailySnapshot] = []
        for i in 0..<days {
            let day = cal.date(byAdding: .day, value: i, to: startBucket)!
            built.append(DailySnapshot(
                date: day,
                steps: s[day].map { Int($0) },
                weightLb: w[day],
                caloriesEaten: c[day].map { Int($0) },
                activeEnergyKcal: a[day].map { Int($0) },
                proteinG: p[day],
                fatG: f[day],
                carbG: cb[day]
            ))
        }
        snapshots = built
    }

    // MARK: - Writing

    // HealthKit sums every dietary sample in a day and lets an app delete only the samples
    // it wrote. The entry sheets edit a day's total. So setting a total means: remove what
    // this app wrote for that day, see what other apps have logged, and write the difference.
    // Saving the new total on top of the old one would count the day twice.

    func setCalories(kcal: Int, on day: Date) async {
        await setDailyTotal(Double(kcal), type: dietaryType, unit: .kilocalorie(), on: day) { $0.caloriesEaten.map(Double.init) }
    }

    func setProtein(g: Double, on day: Date) async {
        await setDailyTotal(g, type: proteinType, unit: .gram(), on: day) { $0.proteinG }
    }

    /// Adds to the current day's total, for the quick-add intent.
    func addCalories(kcal: Int) async {
        guard kcal > 0 else { return }
        let now = Date()
        await save(HKQuantitySample(type: dietaryType,
                                    quantity: HKQuantity(unit: .kilocalorie(), doubleValue: Double(kcal)),
                                    start: now, end: now))
    }

    /// Replaces this app's weigh-in for the day. The dashboard reads the earliest weigh-in of
    /// a day, so an earlier reading from a scale or another app still takes precedence.
    func setWeight(lb: Double, on day: Date) async {
        await deleteOwnSamples(of: weightType, on: day)
        let date = Calendar.current.entryDate(forBucket: day, cutoffHour: cutoffHour)
        await save(HKQuantitySample(type: weightType,
                                    quantity: HKQuantity(unit: .pound(), doubleValue: lb),
                                    start: date, end: date))
    }

    func deleteWeight(on day: Date) async {
        if let error = await deleteOwnSamples(of: weightType, on: day) { lastError = error }
        await refresh()
    }

    func deleteCalories(on day: Date) async {
        if let error = await deleteOwnSamples(of: dietaryType, on: day) { lastError = error }
        await refresh()
    }

    func deleteProtein(on day: Date) async {
        if let error = await deleteOwnSamples(of: proteinType, on: day) { lastError = error }
        await refresh()
    }

    private func setDailyTotal(_ total: Double, type: HKQuantityType, unit: HKUnit, on day: Date,
                               read: (DailySnapshot) -> Double?) async {
        // If the delete fails, the old entry is still counted in the refreshed total below,
        // so the difference written is still the right one.
        await deleteOwnSamples(of: type, on: day)
        await refresh()
        let bucket = Calendar.current.startOfDay(for: day)
        let fromOtherSources = snapshots.first { $0.date == bucket }.flatMap(read) ?? 0
        let ours = total - fromOtherSources
        guard ours > 0 else {
            if ours < 0 {
                lastError = "Other apps already logged more than that for this day. Lower it in the app that wrote it."
            }
            return
        }
        let date = Calendar.current.entryDate(forBucket: day, cutoffHour: cutoffHour)
        await save(HKQuantitySample(type: type, quantity: HKQuantity(unit: unit, doubleValue: ours),
                                    start: date, end: date))
    }

    private func save(_ sample: HKQuantitySample) async {
        do {
            try await store.save(sample)
            await refresh()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Deletes the samples this app wrote in the day's bucket. Returns the error text on failure.
    @discardableResult
    private func deleteOwnSamples(of type: HKQuantityType, on day: Date) async -> String? {
        let interval = Calendar.current.bucketInterval(for: day, cutoffHour: cutoffHour)
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end, options: .strictStartDate)
        do {
            try await store.deleteObjects(of: type, predicate: predicate)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func dailyEarliest(quantity: HKQuantityType, unit: HKUnit, start: Date, end: Date, cutoffHour: Int = 0) async -> [Date: Double] {
        await withCheckedContinuation { cont in
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
            let q = HKSampleQuery(sampleType: quantity, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, results, _ in
                let cal = Calendar.current
                var dict: [Date: Double] = [:]
                for s in (results as? [HKQuantitySample]) ?? [] {
                    let day = cal.dayBucket(for: s.startDate, cutoffHour: cutoffHour)
                    if dict[day] == nil {
                        dict[day] = s.quantity.doubleValue(for: unit)
                    }
                }
                cont.resume(returning: dict)
            }
            store.execute(q)
        }
    }

    private func dailySum(quantity: HKQuantityType, unit: HKUnit, start: Date, end: Date, cutoffHour: Int = 0) async -> [Date: Double] {
        await withCheckedContinuation { cont in
            let cal = Calendar.current
            let interval = DateComponents(day: 1)
            let anchor = start
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let query = HKStatisticsCollectionQuery(
                quantityType: quantity,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: anchor,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, results, _ in
                var dict: [Date: Double] = [:]
                results?.enumerateStatistics(from: start, to: end) { stats, _ in
                    if let q = stats.sumQuantity() {
                        let bucket = cal.dayBucket(for: stats.startDate, cutoffHour: cutoffHour)
                        dict[bucket] = q.doubleValue(for: unit)
                    }
                }
                cont.resume(returning: dict)
            }
            store.execute(query)
        }
    }

    var hasAnyData: Bool {
        snapshots.contains { $0.steps != nil || $0.weightLb != nil || $0.caloriesEaten != nil }
    }
}
