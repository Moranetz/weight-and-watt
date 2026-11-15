import Foundation

extension Calendar {
    /// The day-bucket a sample at `date` belongs to, given a cutoff hour.
    /// cutoff = 0 → behaves like `startOfDay`. cutoff = 4 → 1:30am Mar 15 buckets as Mar 14.
    func dayBucket(for date: Date, cutoffHour: Int) -> Date {
        let shifted = self.date(byAdding: .hour, value: -cutoffHour, to: date) ?? date
        return self.startOfDay(for: shifted)
    }

    /// The span of time that buckets to `bucket`. With cutoff = 4, the bucket for Mar 14
    /// runs from 4am Mar 14 up to 4am Mar 15.
    func bucketInterval(for bucket: Date, cutoffHour: Int) -> DateInterval {
        let day = startOfDay(for: bucket)
        let start = date(byAdding: .hour, value: cutoffHour, to: day) ?? day
        let nextDay = date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        let end = date(byAdding: .hour, value: cutoffHour, to: nextDay) ?? nextDay
        return DateInterval(start: start, end: max(start, end))
    }

    /// The timestamp to give an entry logged for `bucket`, chosen so that reading it back
    /// lands in the same bucket. An entry for the current bucket is stamped `now`. An entry
    /// for another day is stamped at the middle of that bucket.
    func entryDate(forBucket bucket: Date, cutoffHour: Int, now: Date = Date()) -> Date {
        let interval = bucketInterval(for: bucket, cutoffHour: cutoffHour)
        if interval.start <= now && now < interval.end { return now }
        return interval.start.addingTimeInterval(interval.duration / 2)
    }
}
