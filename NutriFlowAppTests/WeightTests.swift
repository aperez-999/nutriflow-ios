import Foundation
import Testing
@testable import NutriFlowApp

struct WeightTests {
    @Test func readsTheWeeklyCheckIn() throws {
        let ready = #"{"status":"ready","progress":{"weighIns":14,"foodDays":20,"spanDays":26,"needs":{"weighIns":6,"foodDays":10,"spanDays":10}},"trendKg":78.1,"weeklyChangeKg":-0.5,"averageIntake":2000,"expenditure":2550,"suggestion":{"calories":2000,"weeklyRateKg":-0.5,"differs":true},"line":"You burn about 2,550 kcal a day. To lose 0.5 kg a week, eat about 2,000 kcal."}"#
        let energy = try JSONDecoder().decode(EnergyBalance.self, from: Data(ready.utf8))
        #expect(energy.isReady)
        #expect(energy.expenditure == 2550)
        #expect(energy.suggestion?.differs == true)

        let learning = #"{"status":"learning","progress":{"weighIns":2,"foodDays":4,"spanDays":3,"needs":{"weighIns":6,"foodDays":10,"spanDays":10}},"trendKg":null,"line":"Weigh in a few mornings a week."}"#
        let early = try JSONDecoder().decode(EnergyBalance.self, from: Data(learning.utf8))
        #expect(!early.isReady)
        #expect(early.trendKg == nil)
        #expect(early.progress.needs.foodDays == 10)
    }

    @Test func showsWeightInTheirUnits() {
        #expect(WeightUnit.display(78.14, system: .metric) == "78.1 kg")
        #expect(WeightUnit.display(78.1, system: .us) == "172.2 lb")
        #expect(WeightUnit.weeklyChange(-0.5, system: .metric) == "−0.5 kg a week")
        #expect(WeightUnit.weeklyChange(-0.5, system: .us) == "−1.1 lb a week")
        #expect(WeightUnit.weeklyChange(0.02, system: .metric) == "steady")
        #expect(abs(WeightUnit.kilograms(from: 172, system: .us) - 78.0) < 0.05)
    }

    @Test func aTypedWeightComesBackAsTyped() {
        for tenths in 660...6600 {
            let typed = Double(tenths) / 10
            #expect(WeightUnit.typed(fromKilograms: WeightUnit.kilograms(from: typed, system: .us), system: .us) == typed)
        }
        #expect(WeightUnit.display(WeightUnit.kilograms(from: 154.8, system: .us), system: .us) == "154.8 lb")
        #expect(WeightUnit.display(WeightUnit.kilograms(from: 70.3, system: .metric), system: .metric) == "70.3 kg")
    }

    @Test func savesAWeighInForADay() async throws {
        let server = StubServer(status: 200, json: #"{"dayKey":"2026-10-29","kg":76.4,"source":"health"}"#)
        let saved = try await server.client.saveWeighIn(kg: 76.4, on: DayKey(rawValue: "2026-10-29")!, fromHealth: true, token: "t")
        #expect(server.lastRequest?.httpMethod == "PUT")
        #expect(server.lastRequest?.url?.path() == "/api/weights/2026-10-29")
        let body = try server.lastBodyObject()
        #expect(body["kg"] as? Double == 76.4)
        #expect(body["source"] as? String == "health")
        #expect(saved.kg == 76.4)
    }
}

struct FiberTests {
    @Test func fiberIsOptionalEverywhere() throws {
        let without = try JSONDecoder().decode(Nutrition.self, from: Data(#"{"calories":97,"protein":1.1,"carbs":23,"fats":0.3}"#.utf8))
        #expect(without.fiber == 0)
        let with = try JSONDecoder().decode(Nutrition.self, from: Data(#"{"calories":97,"protein":1.1,"carbs":23,"fats":0.3,"fiber":2.6}"#.utf8))
        #expect(with.scaled(by: 2).fiber == 5.2)
    }

    @Test func theDayCountsFiberAgainstFourteenPerThousand() {
        var oats = meal("2026-10-27T13:00:00.000Z", calories: 300)
        oats.fiber = 8
        let day = FuelDay(meals: [oats, meal("2026-10-27T17:00:00.000Z", calories: 500)], day: DayKey(rawValue: "2026-10-27")!, calendar: newYork)
        #expect(day.eaten.fiber == 8)
        #expect(FuelTargets(calories: 2000, protein: 150, carbs: 200, fats: 67).fiber == 28)
    }

    @Test func aRepeatedMealKeepsItsFiber() {
        var oats = meal("2026-10-26T13:00:00.000Z", calories: 300)
        oats.fiber = 8
        #expect(NewMeal(again: oats, as: .breakfast, on: DayKey(rawValue: "2026-10-27")!).fiber == 8)
    }
}
