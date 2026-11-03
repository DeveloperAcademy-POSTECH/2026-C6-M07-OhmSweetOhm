import Foundation

nonisolated struct SnackHistoryDay: Identifiable, Sendable {
    let date: Date
    let seeds: [Seed]
    var id: Date { date }

    func count(of snack: SnackKind) -> Int {
        seeds.filter { $0.snack == snack }.count
    }
}

nonisolated enum SnackHistory {
    /// Consumption dates, not harvest dates, determine the history day.
    static func days(from seeds: [Seed], calendar: Calendar = .current) -> [SnackHistoryDay] {
        let eaten = seeds.filter { $0.consumedAt != nil }.sorted {
            if $0.consumedAt != $1.consumedAt { return $0.consumedAt! > $1.consumedAt! }
            return $0.id.uuidString < $1.id.uuidString
        }
        let groups = Dictionary(grouping: eaten) { calendar.startOfDay(for: $0.consumedAt!) }
        return groups.keys.sorted(by: >).map { SnackHistoryDay(date: $0, seeds: groups[$0]!) }
    }
}
