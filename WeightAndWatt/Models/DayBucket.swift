import Foundation

extension Calendar {
    /// The day-bucket a sample at `date` belongs to, given a cutoff hour.
    /// cutoff = 0 → behaves like `startOfDay`. cutoff = 4 → 1:30am Mar 15 buckets as Mar 14.
    func dayBucket(for date: Date, cutoffHour: Int) -> Date {
        let shifted = self.date(byAdding: .hour, value: -cutoffHour, to: date) ?? date
        return self.startOfDay(for: shifted)
    }
}
