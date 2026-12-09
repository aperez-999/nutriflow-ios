import Foundation
import Testing
@testable import NutriFlowApp

struct CookingYieldTests {
    @Test func readsTheStateFromTheEntry() {
        #expect(CookingYield.fit(for: "Chicken, breast, boneless, skinless, raw") == .init(entry: .raw, factor: 0.73))
        #expect(CookingYield.fit(for: "Chicken, broilers or fryers, thigh, meat only, cooked, roasted")?.entry == .cooked)
        #expect(CookingYield.fit(for: "Rice, white, long-grain, regular, enriched, cooked") == .init(entry: .cooked, factor: 2.8))
        #expect(CookingYield.fit(for: "Rice, brown, long-grain, raw")?.factor == 3.0)
        #expect(CookingYield.fit(for: "Beans, black, mature seeds, raw")?.factor == 2.5)
    }

    @Test func leavesAloneWhatItCantBeSureOf() {
        #expect(CookingYield.fit(for: "Chicken breast") == nil, "No state said")
        #expect(CookingYield.fit(for: "Rice cakes, brown rice, plain") == nil)
        #expect(CookingYield.fit(for: "Beans, black, canned, drained") == nil)
        #expect(CookingYield.fit(for: "Chicken broth, ready to serve") == nil)
        #expect(CookingYield.fit(for: "Beans, snap, green, raw") == nil, "Green beans don't change weight like dry beans")
        #expect(CookingYield.fit(for: "Oats, raw") == nil, "Oatmeal depends on the water")
    }

    @Test func aPackagedGrainIsDry() {
        #expect(CookingYield.fit(for: "JASMINE RICE", packaged: true)?.entry == .raw)
        #expect(CookingYield.fit(for: "JASMINE RICE", packaged: false) == nil)
        #expect(CookingYield.fit(for: "READY RICE, JASMINE", packaged: true) == nil)
        #expect(CookingYield.fit(for: "CHICKEN BREAST FILLETS", packaged: true) == nil, "Meat isn't guessed")
    }

    @Test func turnsTheWeightIntoTheEntrysState() throws {
        let chicken = try #require(CookingYield.fit(for: "Chicken, breast, boneless, skinless, raw"))
        // 150 g cooked chicken was about 205 g raw.
        #expect(CookingYield.entryGrams(150, weighed: .cooked, fit: chicken).rounded() == 205)
        #expect(CookingYield.entryGrams(150, weighed: .raw, fit: chicken) == 150)
        let rice = try #require(CookingYield.fit(for: "Rice, white, long-grain, regular, enriched, cooked"))
        // 75 g of dry rice cooks to 210 g.
        #expect(CookingYield.entryGrams(75, weighed: .raw, fit: rice) == 210)
    }
}

struct BatchTests {
    @Test func aShareIsTheTotalsOverTheCookedWeight() throws {
        let chili = SavedMeal(name: "Chili", items: [
            .init(name: "Ground beef, raw", calories: 2540, protein: 172, carbs: 0, fats: 200),
            .init(name: "Black beans, dry", calories: 1023, protein: 65, carbs: 188, fats: 4),
        ], cookedGrams: 3000)
        let portions = try #require(chili.batchPortions)
        let share = portions.nutrition(for: Portion(unit: .gram, quantity: 750))
        #expect(share.calories.rounded() == 891, "A quarter of the pot")
        #expect(share.protein.rounded() == 59)
        #expect(chili.summary == "Batch, 3,000 g cooked, 3,563 kcal")
        #expect(SavedMeal(name: "Lunch", items: chili.items).batchPortions == nil, "Not a batch: logged whole")
    }
}
