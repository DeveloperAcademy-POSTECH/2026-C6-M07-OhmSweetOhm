import Foundation

/// Gregorian month cells, Sunday first; dates are grouped in the user's local time zone.
enum CabinetCalendar {
    static var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.firstWeekday = 1
        return value
    }
    static func monthStart(_ date: Date) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }
    static func days(in month: Date) -> [Date?] {
        let cal = calendar
        let start = monthStart(month)
        let count = cal.range(of: .day, in: .month, for: start)!.count
        let leading = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        var result = Array<Date?>(repeating: nil, count: leading)
        result += (0..<count).map { cal.date(byAdding: .day, value: $0, to: start) }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }
    static func records(on day: Date, in memories: [Memory]) -> [Memory] {
        memories.filter { calendar.isDate($0.date, inSameDayAs: day) }.sorted { $0.date > $1.date }
    }
}
