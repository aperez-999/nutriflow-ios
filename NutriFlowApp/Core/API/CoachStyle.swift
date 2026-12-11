import Foundation

/// How the coach talks to them and trains them. Every choice is optional: left empty, the coach
/// decides. The lists match what the API accepts.
struct CoachStyle: Codable, Equatable {
    enum Voice: String, Codable, CaseIterable {
        case direct, encouraging, tough
        var title: String {
            switch self {
            case .direct: "Straight to the point"
            case .encouraging: "Encouraging"
            case .tough: "Tough, holds me to it"
            }
        }
    }

    enum Detail: String, Codable, CaseIterable {
        case brief, detailed
        var title: String { self == .brief ? "Short answers" : "Explain the why" }
    }

    enum Push: String, Codable, CaseIterable {
        case gentle, steady, hard
        var title: String {
            switch self {
            case .gentle: "Easy, recovery first"
            case .steady: "Steady"
            case .hard: "Push me every week"
            }
        }
    }

    static let splits = ["Push / Pull / Legs", "Upper / Lower", "Full body", "Body-part split"]
    static let equipment = ["Full gym", "Home gym", "Dumbbells only", "Bodyweight only"]
    static let noteLimit = 300

    var voice: Voice?
    var detail: Detail?
    var push: Push?
    var split: String?
    var equipment: String?
    var note = ""

    var isEmpty: Bool { self == CoachStyle() }

    /// "Straight to the point, short answers", or nil when the coach decides everything.
    var summary: String? {
        let parts = [voice?.title, detail?.title.lowercased(), split].compactMap { $0 }
        if parts.isEmpty { return note.isEmpty ? nil : "Your note" }
        return parts.joined(separator: ", ")
    }

    init(voice: Voice? = nil, detail: Detail? = nil, push: Push? = nil, split: String? = nil, equipment: String? = nil, note: String = "") {
        self.voice = voice; self.detail = detail; self.push = push
        self.split = split; self.equipment = equipment; self.note = note
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // A choice this version doesn't know (added on the website later) reads as unset.
        voice = (try? c.decodeIfPresent(Voice.self, forKey: .voice)) ?? nil
        detail = (try? c.decodeIfPresent(Detail.self, forKey: .detail)) ?? nil
        push = (try? c.decodeIfPresent(Push.self, forKey: .push)) ?? nil
        split = try c.decodeIfPresent(String.self, forKey: .split)
        equipment = try c.decodeIfPresent(String.self, forKey: .equipment)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}
