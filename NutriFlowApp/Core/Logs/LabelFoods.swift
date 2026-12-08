import Foundation

/// Products the user added from a photo of their label, by barcode, kept on this phone: the
/// next scan of the same barcode finds them without asking the databases again.
enum LabelFoods {
    private static let key = "labelFoods"

    static func food(for barcode: String, in defaults: UserDefaults = .standard) -> BarcodeFood? {
        guard let data = (defaults.dictionary(forKey: key) as? [String: Data])?[barcode] else { return nil }
        return try? JSONDecoder().decode(BarcodeFood.self, from: data)
    }

    static func remember(_ food: BarcodeFood, in defaults: UserDefaults = .standard) {
        guard !food.barcode.isEmpty, let data = try? JSONEncoder().encode(food) else { return }
        var all = defaults.dictionary(forKey: key) as? [String: Data] ?? [:]
        all[food.barcode] = data
        defaults.set(all, forKey: key)
    }
}
