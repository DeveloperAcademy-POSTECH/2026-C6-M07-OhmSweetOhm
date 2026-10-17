import Combine
import Foundation

nonisolated struct OSOTestEvent: Codable, Equatable, Identifiable {
    let id: UUID
    let timestamp: Date
    let name: String
    let outcome: String
    let duration: TimeInterval?
    let count: Int?
    let timeZoneIdentifier: String?
}

@MainActor
final class OSOTestEventStore: ObservableObject {
    static let shared = OSOTestEventStore()
    @Published private(set) var events: [OSOTestEvent]
    private let defaults: UserDefaults
    private let key = "user-test.events.v1"
    let participantID: String

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let participantKey = "user-test.installation-id.v1"
        participantID = defaults.string(forKey: participantKey) ?? UUID().uuidString
        defaults.set(participantID, forKey: participantKey)
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode([OSOTestEvent].self, from: data) { events = saved }
        else { events = [] }
    }

    func record(_ name: String, outcome: String = "completed", duration: TimeInterval? = nil,
                count: Int? = nil, id: UUID = UUID(), at date: Date = .now) {
        guard !events.contains(where: { $0.id == id }) else { return }
        let event = OSOTestEvent(id: id, timestamp: date, name: name, outcome: outcome, duration: duration, count: count,
                                 timeZoneIdentifier: TimeZone.current.identifier)
        let updated = events + [event]
        guard let data = try? JSONEncoder().encode(updated) else { return }
        defaults.set(data, forKey: key)
        events = updated
    }

    var csv: String {
        let formatter = ISO8601DateFormatter()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        dayFormatter.dateFormat = "yyyy-MM-dd"
        let rows = events.map { event in
            dayFormatter.timeZone = event.timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .current
            return [participantID, version, build, event.id.uuidString, formatter.string(from: event.timestamp), dayFormatter.string(from: event.timestamp),
             dayFormatter.timeZone.identifier, event.name, event.outcome, event.duration.map { String($0) } ?? "", event.count.map { String($0) } ?? ""]
                .map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }.joined(separator: ",")
        }
        return "installation_id,app_version,build,event_id,timestamp_utc,local_day,time_zone,event,outcome,duration_seconds,count\n" + rows.joined(separator: "\n") + "\n"
    }
}
