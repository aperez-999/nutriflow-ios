import Foundation

struct User: Codable, Equatable {
    struct Goals: Codable, Equatable {
        var dailyCalories: Int
        var dailyProtein: Int
        var weeklyWorkouts: Int
        /// Grams; nil means "split the rest of the calories" (see `FuelTargets`).
        var dailyCarbs: Int?
        var dailyFats: Int?
        /// Whether the day's verdict moves the carb target.
        var fuelFollowsVerdict = true

        init(dailyCalories: Int, dailyProtein: Int, weeklyWorkouts: Int,
             dailyCarbs: Int? = nil, dailyFats: Int? = nil, fuelFollowsVerdict: Bool = true) {
            self.dailyCalories = dailyCalories
            self.dailyProtein = dailyProtein
            self.weeklyWorkouts = weeklyWorkouts
            self.dailyCarbs = dailyCarbs
            self.dailyFats = dailyFats
            self.fuelFollowsVerdict = fuelFollowsVerdict
        }

        // Sessions saved before carb and fat targets existed don't have them.
        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            dailyCalories = try container.decode(Int.self, forKey: .dailyCalories)
            dailyProtein = try container.decode(Int.self, forKey: .dailyProtein)
            weeklyWorkouts = try container.decode(Int.self, forKey: .weeklyWorkouts)
            dailyCarbs = try container.decodeIfPresent(Int.self, forKey: .dailyCarbs)
            dailyFats = try container.decodeIfPresent(Int.self, forKey: .dailyFats)
            fuelFollowsVerdict = try container.decodeIfPresent(Bool.self, forKey: .fuelFollowsVerdict) ?? true
        }
    }

    let id: String
    var username: String
    var email: String
    var goals: Goals

    enum CodingKeys: String, CodingKey {
        case id = "_id", username, email, goals
    }
}

/// What log in and sign up return. Log in names the user `user`; sign up names it `result`.
struct AuthResponse: Decodable {
    let token: String
    let user: User

    enum CodingKeys: String, CodingKey { case token, user, result }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        token = try container.decode(String.self, forKey: .token)
        user = try container.decodeIfPresent(User.self, forKey: .user)
            ?? container.decode(User.self, forKey: .result)
    }
}

private struct GoalsResponse: Decodable {
    let user: User
}

private struct MessageResponse: Decodable {
    let message: String
}

extension APIClient {
    func logIn(email: String, password: String) async throws -> AuthResponse {
        struct Body: Encodable { let email, password: String }
        return try await send("POST", "api/auth/login", body: Body(email: email, password: password))
    }

    func register(name: String, email: String, password: String) async throws -> AuthResponse {
        struct Body: Encodable { let username, email, password: String }
        return try await send("POST", "api/auth/register", body: Body(username: name, email: email, password: password))
    }

    /// Returns the server's confirmation, which is the same whether or not the email has an account.
    func requestPasswordReset(email: String) async throws -> String {
        struct Body: Encodable { let email: String }
        let response: MessageResponse = try await send("POST", "api/auth/forgot-password", body: Body(email: email))
        return response.message
    }

    func updateGoals(_ goals: User.Goals, token: String) async throws -> User {
        let response: GoalsResponse = try await send("PUT", "api/auth/me/goals", body: goals, token: token)
        return response.user
    }
}
