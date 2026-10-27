import Foundation
@testable import NutriFlowApp

/// The user the API returns in these tests, as JSON and as a model.
let userJSON = #"{"_id":"u1","username":"Sam","email":"sam@example.com","preferences":{"notificationsEnabled":true},"goals":{"dailyCalories":2200,"dailyProtein":140,"weeklyWorkouts":4}}"#

/// A JWT whose payload expires at `exp` (the signature is not checked on the device).
func token(expiringAt exp: Date) -> String {
    let payload = Data(#"{"id":"u1","iat":0,"exp":\#(Int(exp.timeIntervalSince1970))}"#.utf8)
        .base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
    return "eyJhbGciOiJIUzI1NiJ9.\(payload).signature"
}

let sam = User(id: "u1", username: "Sam", email: "sam@example.com",
               goals: .init(dailyCalories: 2200, dailyProtein: 140, weeklyWorkouts: 4))
