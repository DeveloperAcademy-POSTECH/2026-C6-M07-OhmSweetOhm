import Foundation

@main
struct CabinetCalendarChecks {
    static func main() {
        let cal = CabinetCalendar.calendar
        func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
            cal.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
        }
        let november = CabinetCalendar.days(in: date(2026, 11, 8))
        precondition(november.count == 35 && november.first! != nil)
        precondition(november.compactMap { $0 }.count == 30)
        precondition(cal.component(.day, from: november[0]!) == 1, "Sunday-first November starts without leading blanks")
        let august = CabinetCalendar.days(in: date(2026, 8, 1))
        precondition(august.count == 42 && august.prefix(6).allSatisfy { $0 == nil })
        precondition(cal.component(.day, from: august[6]!) == 1)
        precondition(CabinetCalendar.days(in: date(2024, 2, 1)).compactMap { $0 }.count == 29)
        precondition(CabinetCalendar.days(in: date(2100, 2, 1)).compactMap { $0 }.count == 28)
        let records = [
            Memory(id: "earlier", date: date(2026, 11, 8, 1), title: "", note: "", response: "", artwork: "", isExample: false),
            Memory(id: "later", date: date(2026, 11, 8, 22), title: "", note: "", response: "", artwork: "", isExample: false),
            Memory(id: "other", date: date(2026, 11, 9), title: "", note: "", response: "", artwork: "", isExample: false)
        ]
        precondition(CabinetCalendar.records(on: date(2026, 11, 8), in: records).map(\.id) == ["later", "earlier"])
        print("PASS: Sunday alignment, five/six-week months, leap years, local-day grouping and chronological order")
    }
}
