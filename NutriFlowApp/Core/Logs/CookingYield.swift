import Foundation

/// Raw against cooked. Food entries are for one state ("Chicken breast, raw", "Rice, cooked"),
/// and weighing it in the other one is the most common way a log goes wrong: 150 g of cooked
/// chicken logged against the raw entry is about 50 kcal short. When the entry says its state
/// and the food is one cooking changes the weight of, the amount weighed is turned into the
/// entry's state before it's logged.
///
/// Each factor is how much one gram raw weighs cooked, from USDA's own numbers for the two
/// (calories per 100 g raw over calories per 100 g cooked), so the calories come out as eaten.
/// Real yields move with the cut, the heat and the water, so the app always calls it close,
/// not exact. Foods whose cooked weight depends mostly on the cook (oats, potatoes, anything
/// fried in batter) are left out rather than guessed.
enum CookingYield {
    enum State: String, CaseIterable, Hashable {
        case raw = "Raw"
        case cooked = "Cooked"
    }

    struct Fit: Equatable {
        /// The state the entry's numbers are for.
        let entry: State
        /// Grams cooked from one gram raw.
        let factor: Double
    }

    /// Most specific first: "brown rice" before "rice", "chicken breast" before "chicken".
    private static let factors: [(words: [String], factor: Double, dries: Bool)] = [
        (["chicken", "breast"], 0.73, false),
        (["chicken"], 0.70, false),
        (["turkey"], 0.75, false),
        (["beef"], 0.75, false),
        (["steak"], 0.75, false),
        (["pork"], 0.75, false),
        (["lamb"], 0.75, false),
        (["salmon"], 0.80, false),
        (["tuna"], 0.80, false),
        (["cod"], 0.78, false),
        (["tilapia"], 0.75, false),
        (["shrimp"], 0.85, false),
        (["brown", "rice"], 3.0, true),
        (["rice"], 2.8, true),
        (["quinoa"], 3.0, true),
        (["lentil"], 3.0, true),
        (["chickpea"], 2.3, true),
        (["bean"], 2.5, true),
        (["pasta"], 2.3, true),
        (["spaghetti"], 2.3, true),
        (["macaroni"], 2.3, true),
        (["penne"], 2.3, true),
        (["noodle"], 2.8, true),
    ]

    private static let rawWords: Set = ["raw", "uncooked", "dry", "dried"]
    private static let cookedWords: Set = ["cooked", "boiled", "roasted", "grilled", "baked", "broiled", "braised",
                                           "steamed", "stewed", "sauteed", "poached", "simmered", "fried", "rotisserie"]
    /// Not the plain food, or already cooked or prepared in a way the factors don't cover.
    private static let otherFoods: Set = ["cake", "milk", "flour", "cracker", "puffed", "crisp", "bar", "cereal",
                                          "chip", "broth", "soup", "sauce", "jerky", "canned", "deli", "sausage",
                                          "nugget", "breaded", "battered", "salad", "sandwich", "mix", "bowl",
                                          "ready", "microwavable", "instant", "frozen", "meal", "green", "snap", "bran"]

    /// What the entry is for, and its factor; nil when the name doesn't say a state, or the
    /// food isn't one in the table. A packaged grain or legume that doesn't say is dry: that's
    /// what its label is for.
    static func fit(for name: String, packaged: Bool = false) -> Fit? {
        let words = Set(SaidMeal.words(name))
        guard words.isDisjoint(with: otherFoods),
              let food = factors.first(where: { $0.words.allSatisfy(words.contains) }) else { return nil }
        let state: State
        if !words.isDisjoint(with: cookedWords) { state = .cooked }
        else if !words.isDisjoint(with: rawWords) { state = .raw }
        else if packaged && food.dries { state = .raw }
        else { return nil }
        return Fit(entry: state, factor: food.factor)
    }

    /// The grams the entry counts, for `grams` weighed `weighed`.
    static func entryGrams(_ grams: Double, weighed: State, fit: Fit) -> Double {
        switch (fit.entry, weighed) {
        case (.raw, .cooked): grams / fit.factor
        case (.cooked, .raw): grams * fit.factor
        default: grams
        }
    }
}
