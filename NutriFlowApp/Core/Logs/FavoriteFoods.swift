import Foundation

/// Foods starred to keep at hand when logging, each on its own (a saved meal is several foods
/// together). Kept by name, so a favorite always shows the latest amount and numbers it was
/// logged with. The account keeps the list; this phone keeps a copy (see RootView).
enum FavoriteFoods {
    static let storageKey = "favoriteFoods"

    /// The starred names, as stored: one a line, in lower case.
    static func names(in stored: String) -> Set<String> {
        Set(stored.split(separator: "\n").map(String.init))
    }

    static func contains(_ name: String, in stored: String) -> Bool {
        names(in: stored).contains(key(name))
    }

    /// The stored list with `name` starred, or unstarred if it was.
    static func toggling(_ name: String, in stored: String) -> String {
        var names = names(in: stored)
        let key = key(name)
        if names.remove(key) == nil { names.insert(key) }
        return names.sorted().joined(separator: "\n")
    }

    /// The favorites among `foods` (each food's latest log, most logged first), in that order.
    static func foods(in stored: String, from foods: [Meal]) -> [Meal] {
        let names = names(in: stored)
        guard !names.isEmpty else { return [] }
        return foods.filter { names.contains(key($0.foodName)) }
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).lowercased()
    }
}
