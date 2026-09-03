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
    @Published var isLoading = false
    @Published var lastError: String?

    private let store = HKHealthStore()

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
        let today = cal.startOfDay(for: Date())
        let mock = MockData.thirtyDays()
        var samples: [HKQuantitySample] = []
        for snap in mock {
            let day = snap.date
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
                let end = cal.date(byAdding: .hour, value: 23, to: day) ?? day
                samples.append(HKQuantitySample(type: stepType, quantity: q, start: day, end: end))
            }
            _ = today
        }
        do {
            try await store.save(samples)
            await refresh()
        } catch {
            lastError = "Seed failed: \(error.localizedDescription)"
        }
    }

    func startObserving() {
        guard auth == .authorized else { return }
        for type in [stepType, weightType, dietaryType, activeType] {
            let q = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, _ in
                Task { @MainActor in await self?.refresh() }
                completion()
            }
            store.execute(q)
            store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
        }
    }

    func refresh(days: Int = 30, cutoffHour: Int = 0) async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        isLoading = true
        defer { isLoading = false }

        let cal = Calendar.current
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

    func saveProtein(g: Double, date: Date = Date()) async {
        let qty = HKQuantity(unit: .gram(), doubleValue: g)
        let sample = HKQuantitySample(type: proteinType, quantity: qty, start: date, end: date)
        do {
            try await store.save(sample)
            await refresh()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func deleteProtein(on day: Date) async {
        await deleteSamples(of: proteinType, on: day)
    }

    func saveWeight(lb: Double, date: Date = Date()) async {
        let qty = HKQuantity(unit: .pound(), doubleValue: lb)
        let sample = HKQuantitySample(type: weightType, quantity: qty, start: date, end: date)
        do {
            try await store.save(sample)
            await refresh()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func saveCalories(kcal: Int, date: Date = Date()) async {
        let qty = HKQuantity(unit: .kilocalorie(), doubleValue: Double(kcal))
        let sample = HKQuantitySample(type: dietaryType, quantity: qty, start: date, end: date)
        do {
            try await store.save(sample)
            await refresh()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func deleteWeight(on day: Date) async {
        await deleteSamples(of: weightType, on: day)
    }
    func deleteCalories(on day: Date) async {
        await deleteSamples(of: dietaryType, on: day)
    }

    private func deleteSamples(of type: HKQuantityType, on day: Date) async {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? day
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        do {
            try await store.deleteObjects(of: type, predicate: predicate)
            await refresh()
        } catch {
            lastError = error.localizedDescription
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

    private func dailyLatest(quantity: HKQuantityType, unit: HKUnit, start: Date, end: Date) async -> [Date: Double] {
        await withCheckedContinuation { cont in
            let cal = Calendar.current
            let interval = DateComponents(day: 1)
            let anchor = cal.startOfDay(for: start)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let query = HKStatisticsCollectionQuery(
                quantityType: quantity,
                quantitySamplePredicate: predicate,
                options: .discreteAverage,
                anchorDate: anchor,
                intervalComponents: interval
            )
            query.initialResultsHandler = { _, results, _ in
                var dict: [Date: Double] = [:]
                results?.enumerateStatistics(from: start, to: end) { stats, _ in
                    if let q = stats.averageQuantity() {
                        dict[cal.startOfDay(for: stats.startDate)] = q.doubleValue(for: unit)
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
