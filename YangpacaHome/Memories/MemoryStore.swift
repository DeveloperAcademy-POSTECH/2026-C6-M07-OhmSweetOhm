import SwiftUI
import Combine

struct Memory: Identifiable, Codable {
    var id: String
    var date: Date
    var title: String
    var note: String
    var response: String
    var artwork: String
    var isExample: Bool
    var isSpecial: Bool = false
    var isDemo: Bool = false
    var photoFilename: String? = nil
    var addedAt: Date? = nil
    /// Optional display data supplied by the integrating app; no mission/transcript processing here.
    var missionPhotoFilename: String? = nil
    var completedWishTitle: String? = nil
    var heardPhrases: [String]? = nil
    var keywords: [String]? = nil
}

struct WarpWish: Identifiable {
    let id: String
    let title: String
    let icon: String
    var question: String { id == "greeting" ? "이름이 뭘까?" : title }
    var thought: String { id == "greeting" ? "다음에 만나면 물어보고 싶다..." : "다음에 만나면 꼭 해보고 싶어" }
    var invitation: String {
        switch id {
        case "greeting": "지구에 온 김에, 더 많은 친구를 만나고 싶어!"
        case "name": "네 이름을 알면, 조금 더 가까워질 것 같아!"
        case "sky": "오늘 지구의 하늘은 무슨 색일까? 함께 올려다보자!"
        case "walk": "네 발걸음을 따라, 모르는 길도 가 보고 싶어!"
        case "music": "네가 좋아하는 소리는 어떤 기분일지 궁금해!"
        case "flower": "이 작은 지구 식물은 무슨 향기가 날까?"
        case "friend": "너의 친구도 나와 친구가 되어 줄까?"
        case "sunset": "하늘이 주황빛으로 물드는 순간을 함께 보고 싶어!"
        case "secret": "오늘 고마웠던 작은 순간을 나에게도 들려줄래?"
        case "goodnight": "오늘의 마지막 인사도 너와 나누고 싶어!"
        default: "너의 세계에서 새로운 일을 함께 해 보고 싶어!"
        }
    }
    static let all = [
        WarpWish(id: "greeting", title: "눈을 보고 다정하게 인사하기", icon: "hand.wave"),
        WarpWish(id: "walk", title: "나란히 산책하기", icon: "figure.walk"),
        WarpWish(id: "music", title: "좋아하는 노래 함께 듣기", icon: "music.note"),
        WarpWish(id: "sky", title: "예쁜 하늘 함께 올려다보기", icon: "cloud.sun"),
        WarpWish(id: "secret", title: "오늘 고마웠던 일 들려주기", icon: "heart")
    ]
}

@MainActor
/// FE view data plus local photo-preview persistence. No Attach or memory-generation workflow.
final class MemoryStore: ObservableObject {
    @Published var memories: [Memory]
    @Published var storageError: String?
    /// Input from the owning app, used only to choose a home animation.
    @Published var lastDetachedAt: Date?
    @AppStorage("yangpaca.onboarded.v1") var onboarded = false
    private static let key = "yangpaca.ia13.memories"
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard, records: [Memory]? = nil, detachedAt: Date? = nil) {
        self.defaults = defaults
        lastDetachedAt = detachedAt
        if let records {
            memories = records
        } else if let data = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode([Memory].self, from: data) {
            memories = saved
        } else {
            memories = (0..<6).map { i in
                Memory(id: "example-\(i)", date: Calendar.current.date(byAdding: .day, value: -(i + 1), to: Date())!,
                       title: ["처음 배운 인사", "함께 있는 시간", "새로운 인간과", "눈을 맞춘 순간", "궁금한 너의 하루", "조금 더 가까이"][i],
                       note: "오늘 처음 지구인을 만났다.\n나를 보고 손을 흔들었다.\n손에 무언가 묻은 걸까?\n나도 따라 했더니 웃었다.\n아무래도 지구의 암호인 것 같다.",
                       response: "같이 손 흔들기", artwork: "SampleMemoryPhoto", isExample: true, isSpecial: i == 0)
            }
        }
        // Migrate old flattened example orbs to an independent photo layer.
        for index in memories.indices where memories[index].artwork.hasPrefix("Memory") {
            memories[index].artwork = memories[index].isExample ? "SampleMemoryPhoto" : ""
        }
    }
    var recent: Memory? {
        memories.max { ($0.addedAt ?? $0.date) < ($1.addedAt ?? $1.date) }
    }
    var latestAddedAt: Date? { memories.filter { !$0.isExample }.map { $0.addedAt ?? $0.date }.max() }
    func recentMemory(now: Date = Date()) -> Memory? {
        memories.filter { !$0.isExample && (0..<7200).contains(now.timeIntervalSince($0.addedAt ?? $0.date)) }
            .max { ($0.addedAt ?? $0.date) < ($1.addedAt ?? $1.date) }
    }
    /// "오늘 Attach 했는지" for the home bubble: a Detach time from the host app, or a real
    /// (non-example) memory added today, both in the local calendar day of `now`.
    func attachedToday(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        if let lastDetachedAt, calendar.isDate(lastDetachedAt, inSameDayAs: now) { return true }
        return memories.contains { !$0.isExample && calendar.isDate($0.addedAt ?? $0.date, inSameDayAs: now) }
    }
    var completedWishIDs: Set<String> { Set(memories.filter { !$0.isExample && $0.isSpecial }.map(\.response)) }
    @discardableResult
    func setPhoto(filename: String, for memoryID: String, mission: Bool = false) -> Bool {
        guard let index = memories.firstIndex(where: { $0.id == memoryID }) else { return false }
        let previous = memories[index]
        if mission { memories[index].missionPhotoFilename = filename }
        else { memories[index].photoFilename = filename }
        guard save() else { memories[index] = previous; return false }
        return true
    }
    @discardableResult
    private func save() -> Bool {
        do {
            defaults.set(try JSONEncoder().encode(memories), forKey: Self.key)
            return true
        } catch {
            storageError = "기록을 저장하지 못했어요. 다시 시도해 주세요."
            return false
        }
    }
}

extension Memory {
    /// Home bubble text candidates, longest first. Cuts only after a whole sentence
    /// ending in "…다" (e.g. "흔들었다"), then appends "...". The full note comes first.
    var bubbleCandidates: [String] {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var ends: [String.Index] = []
        var i = text.startIndex
        while i < text.endIndex {
            let next = text.index(after: i)
            let c = text[i]
            if c == "\n" || (".?!".contains(c) && (next == text.endIndex || !".?!".contains(text[next]))) {
                ends.append(c == "\n" ? i : next)
            }
            i = next
        }
        var heads: [String] = []
        for end in ends.reversed() where end < text.endIndex {
            var head = String(text[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            while let last = head.last, ".?!".contains(last) { head.removeLast() }
            if !head.isEmpty, heads.last != head { heads.append(head) }
        }
        // Prefer "…다" sentence ends; casual notes without them cut at any sentence end.
        let preferred = heads.filter { $0.hasSuffix("다") }
        return [text] + (preferred.isEmpty ? heads : preferred).map { $0 + "..." }
    }
}
