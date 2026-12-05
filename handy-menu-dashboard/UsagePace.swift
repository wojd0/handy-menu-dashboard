import Foundation

struct UsageWindow: Equatable {
    let start: Date
    let end: Date

    init?(start: Date, end: Date) {
        guard end > start else { return nil }
        self.start = start
        self.end = end
    }

    static func fixedDuration(_ duration: TimeInterval, endingAt end: Date) -> UsageWindow? {
        guard duration > 0 else { return nil }
        return UsageWindow(start: end.addingTimeInterval(-duration), end: end)
    }

    static func calendarMonth(endingAt end: Date, calendar: Calendar = .utcGregorian) -> UsageWindow? {
        guard let start = calendar.date(byAdding: .month, value: -1, to: end) else { return nil }
        return UsageWindow(start: start, end: end)
    }

    static func calendarMonth(containing date: Date, calendar: Calendar = .utcGregorian) -> UsageWindow? {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return nil }
        return UsageWindow(start: interval.start, end: interval.end)
    }

    func elapsedFraction(at now: Date) -> Double? {
        guard start < now, now < end else { return nil }
        let duration = end.timeIntervalSince(start)
        guard duration > 0 else { return nil }
        return now.timeIntervalSince(start) / duration
    }
}

struct UsagePace: Equatable {
    enum Status: Equatable {
        case ahead
        case behind
    }

    let expectedPercent: Double
    let actualPercent: Double

    var status: Status {
        actualPercent > expectedPercent ? .ahead : .behind
    }

    var iconAssetName: String {
        switch status {
        case .ahead: "speed"
        case .behind: "speed_2"
        }
    }

    var helpText: String {
        let expected = Int(expectedPercent.rounded())
        switch status {
        case .ahead:
            return "Ahead of pace (\(expected)% expected)"
        case .behind:
            return "Behind pace (\(expected)% expected)"
        }
    }

    static func calculate(
        percentUsed: Double,
        window: UsageWindow?,
        now: Date = Date()
    ) -> UsagePace? {
        guard let window, let fraction = window.elapsedFraction(at: now) else { return nil }
        return UsagePace(expectedPercent: fraction * 100, actualPercent: percentUsed)
    }
}

extension Calendar {
    static let utcGregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
