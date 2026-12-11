import Foundation

struct User: Codable, Equatable {
    struct Goals: Codable, Equatable {
        var dailyCalories: Int
        var dailyProtein: Int
        var weeklyWorkouts: Int
        /// Grams; nil means "split the rest of the calories" (see `FuelTargets`).
        var dailyCarbs: Int?
        var dailyFats: Int?
        /// Whether the day's verdict moves the carb target, and by how many percent.
        var fuelFollowsVerdict = true
        var pushCarbBoost = 20
        var recoveryCarbCut = 15

        init(dailyCalories: Int, dailyProtein: Int, weeklyWorkouts: Int,
             dailyCarbs: Int? = nil, dailyFats: Int? = nil, fuelFollowsVerdict: Bool = true,
             pushCarbBoost: Int = 20, recoveryCarbCut: Int = 15) {
            self.dailyCalories = dailyCalories
            self.dailyProtein = dailyProtein
            self.weeklyWorkouts = weeklyWorkouts
            self.dailyCarbs = dailyCarbs
            self.dailyFats = dailyFats
            self.fuelFollowsVerdict = fuelFollowsVerdict
            self.pushCarbBoost = pushCarbBoost
            self.recoveryCarbCut = recoveryCarbCut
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
            pushCarbBoost = try container.decodeIfPresent(Int.self, forKey: .pushCarbBoost) ?? 20
            recoveryCarbCut = try container.decodeIfPresent(Int.self, forKey: .recoveryCarbCut) ?? 15
        }
    }

    /// What the user is training for and how they eat. The coach reads it before every answer.
    struct About: Codable, Equatable {
        /// The same lists the API accepts.
        static let goals = ["Lose fat", "Build muscle", "Get stronger", "Train for an event", "Feel better"]
        static let diets = ["Vegetarian", "Vegan", "Pescatarian", "Halal", "Kosher", "Gluten-free", "Dairy-free", "No nuts"]

        var goal: String?
        var diet: [String] = []
        var injuries = ""
        var note = ""

        var isEmpty: Bool { goal == nil && diet.isEmpty && injuries.isEmpty && note.isEmpty }
    }

    /// Optional, for suggesting targets (see `TargetSuggestion`).
    struct Body: Codable, Equatable {
        enum Sex: String, Codable, CaseIterable, Identifiable {
            case female, male
            var id: String { rawValue }
        }

        var heightCm: Double?
        var weightKg: Double?
        var birthYear: Int?
        var sex: Sex?
        /// Where they want their weight to be.
        var goalKg: Double?

        var isEmpty: Bool { heightCm == nil && weightKg == nil && birthYear == nil && sex == nil }

        enum CodingKeys: String, CodingKey { case heightCm, weightKg, birthYear, sex, goalKg }

        // Every field is sent, null included, so clearing one clears it on the server.
        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(heightCm, forKey: .heightCm)
            try container.encode(weightKg, forKey: .weightKg)
            try container.encode(birthYear, forKey: .birthYear)
            try container.encode(sex, forKey: .sex)
            try container.encode(goalKg, forKey: .goalKg)
        }
    }

    let id: String
    var username: String
    var email: String
    var goals: Goals
    var about = About()
    var coachStyle = CoachStyle()
    var body = Body()
    /// The day's meals, in order (the usual four by default).
    var meals = Meal.Kind.defaults.map(\.rawValue)
    /// Meals of a few foods saved under one name, newest last.
    var savedMeals: [SavedMeal] = []
    /// Starred foods by name, in lower case.
    var favoriteFoods: [String] = []
    /// When the profile photo last changed; nil without one. The photo itself is fetched apart.
    var avatarUpdatedAt: String?
    /// Whether the email link was opened. Unknown (older saved sessions) counts as confirmed
    /// until the account is read again, so the reminder doesn't show by mistake.
    var emailVerified = true
    /// Accounts made with Google have no password until they add one.
    var hasPassword = true
    var google = false
    /// Two-step sign-in: a code by email after the password.
    var twoFactor = false

    enum CodingKeys: String, CodingKey {
        case id = "_id", username, email, goals, about, coachStyle, body, avatarUpdatedAt, meals, savedMeals, favoriteFoods, emailVerified, hasPassword, google, twoFactor
    }

    /// When the account was made, read from its id (a MongoDB id starts with its creation time).
    var memberSince: Date? {
        guard id.count >= 8, let seconds = UInt32(id.prefix(8), radix: 16) else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }
}

// Sessions saved before About existed don't have it.
extension User {
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        username = try container.decode(String.self, forKey: .username)
        email = try container.decode(String.self, forKey: .email)
        goals = try container.decode(Goals.self, forKey: .goals)
        about = try container.decodeIfPresent(About.self, forKey: .about) ?? About()
        coachStyle = try container.decodeIfPresent(CoachStyle.self, forKey: .coachStyle) ?? CoachStyle()
        body = try container.decodeIfPresent(Body.self, forKey: .body) ?? Body()
        avatarUpdatedAt = try container.decodeIfPresent(String.self, forKey: .avatarUpdatedAt)
        meals = try container.decodeIfPresent([String].self, forKey: .meals) ?? Meal.Kind.defaults.map(\.rawValue)
        savedMeals = try container.decodeIfPresent([SavedMeal].self, forKey: .savedMeals) ?? []
        favoriteFoods = try container.decodeIfPresent([String].self, forKey: .favoriteFoods) ?? []
        emailVerified = try container.decodeIfPresent(Bool.self, forKey: .emailVerified) ?? true
        hasPassword = try container.decodeIfPresent(Bool.self, forKey: .hasPassword) ?? true
        google = try container.decodeIfPresent(Bool.self, forKey: .google) ?? false
        twoFactor = try container.decodeIfPresent(Bool.self, forKey: .twoFactor) ?? false
    }
}

/// Your invite code and how many friends joined with it.
struct Invites: Decodable, Equatable {
    let code: String
    let joined: Int

    /// The link a friend opens: the website's sign-up page, with the code.
    var link: URL {
        AppConfig.productionURL.appending(path: "register").appending(queryItems: [URLQueryItem(name: "invite", value: code)])
    }
}

extension User.About {
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        goal = try container.decodeIfPresent(String.self, forKey: .goal)
        diet = try container.decodeIfPresent([String].self, forKey: .diet) ?? []
        injuries = try container.decodeIfPresent(String.self, forKey: .injuries) ?? ""
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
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

/// A Google account NutriFlow doesn't know yet: signing up finishes with this (15 minutes),
/// once the user has chosen their name. Nothing is made before that.
struct GoogleSignUpOffer: Decodable, Hashable {
    let token: String
    let email: String
    /// A free name to start from, from their Google first name.
    let name: String
}

/// Continue with Google: signed in, or an account still to be made.
enum GoogleSignInResult {
    case signedIn(AuthResponse)
    case needsSignUp(GoogleSignUpOffer)
}

private struct GoogleAnswer: Decodable {
    let needsSignUp: Bool?
    let signUp: GoogleSignUpOffer?
}

/// The answers that carry the account: goals, profile and "me".
/// A password that was right, on an account with two-step sign-in: the code went to `email`
/// (shown partly hidden), and `challenge` goes back with it.
struct LogInChallenge: Decodable, Equatable {
    let twoFactor: Bool
    let challenge: String
    let email: String
}

enum LogInResult {
    case signedIn(AuthResponse)
    case needsCode(LogInChallenge)
}

private struct UserResponse: Decodable {
    let user: User
}

private struct MessageResponse: Decodable {
    let message: String
}

/// Answers that start a new session for this device (the old token stops working).
private struct TokenResponse: Decodable {
    let token: String
}

extension APIClient {
    /// Signed in, or (with two-step sign-in on) a code was emailed and must be sent back.
    func logIn(email: String, password: String) async throws -> LogInResult {
        struct Body: Encodable { let email, password: String }
        let data = try await data("POST", "api/auth/login", body: Body(email: email, password: password))
        if let challenge = try? Self.decoder.decode(LogInChallenge.self, from: data), challenge.twoFactor {
            return .needsCode(challenge)
        }
        guard let response = try? Self.decoder.decode(AuthResponse.self, from: data) else { throw APIError.invalidResponse }
        return .signedIn(response)
    }

    func verifyLogInCode(_ code: String, challenge: LogInChallenge) async throws -> AuthResponse {
        try await send("POST", "api/auth/login/code", body: ["challenge": challenge.challenge, "code": code])
    }

    func resendLogInCode(_ challenge: LogInChallenge) async throws -> String {
        let response: MessageResponse = try await send("POST", "api/auth/login/code/resend", body: ["challenge": challenge.challenge])
        return response.message
    }

    /// Turning two-step sign-in on: a code to the inbox first, then that code back.
    func startTwoFactor(token: String) async throws {
        let _: MessageResponse = try await send("POST", "api/auth/me/two-factor/start", token: token)
    }

    func enableTwoFactor(code: String, token: String) async throws -> User {
        let response: UserResponse = try await send("POST", "api/auth/me/two-factor", body: ["code": code], token: token)
        return response.user
    }

    func disableTwoFactor(password: String, token: String) async throws -> User {
        let response: UserResponse = try await send("DELETE", "api/auth/me/two-factor", body: ["password": password], token: token)
        return response.user
    }

    func register(name: String, email: String, password: String) async throws -> AuthResponse {
        struct Body: Encodable { let username, email, password: String }
        return try await send("POST", "api/auth/register", body: Body(username: name, email: email, password: password))
    }

    /// Signs in with a Google ID token (see `GoogleSignIn`), or says the account is still to be made.
    func signInWithGoogle(idToken: String) async throws -> GoogleSignInResult {
        let data = try await data("POST", "api/auth/google", body: ["credential": idToken])
        if let answer = try? Self.decoder.decode(GoogleAnswer.self, from: data), answer.needsSignUp == true, let offer = answer.signUp {
            return .needsSignUp(offer)
        }
        guard let response = try? Self.decoder.decode(AuthResponse.self, from: data) else { throw APIError.invalidResponse }
        return .signedIn(response)
    }

    func registerWithGoogle(_ offer: GoogleSignUpOffer, name: String) async throws -> AuthResponse {
        struct Body: Encodable { let signUpToken, username: String }
        return try await send("POST", "api/auth/google/register", body: Body(signUpToken: offer.token, username: name))
    }

    /// Returns the server's confirmation, which is the same whether or not the email has an account.
    func requestPasswordReset(email: String) async throws -> String {
        struct Body: Encodable { let email: String }
        let response: MessageResponse = try await send("POST", "api/auth/forgot-password", body: Body(email: email))
        return response.message
    }

    func updateGoals(_ goals: User.Goals, token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/goals", body: goals, token: token)
        return response.user
    }

    func updateBody(_ body: User.Body, token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/body", body: body, token: token)
        return response.user
    }

    /// A small square JPEG (see `ProfilePhoto.prepared`).
    func uploadAvatar(_ jpeg: Data, token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/avatar", body: ["image": jpeg.base64EncodedString()], token: token)
        return response.user
    }

    func avatar(token: String) async throws -> Data {
        try await data("GET", "api/auth/me/avatar", token: token)
    }

    func deleteAvatar(token: String) async throws -> User {
        let response: UserResponse = try await send("DELETE", "api/auth/me/avatar", token: token)
        return response.user
    }

    func invites(token: String) async throws -> Invites {
        try await send("GET", "api/auth/me/invites", token: token)
    }

    func updateMeals(_ meals: [String], token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/meals", body: ["meals": meals], token: token)
        return response.user
    }

    /// The whole list of saved meals; the server gives new ones their ids.
    func updateSavedMeals(_ savedMeals: [SavedMeal], token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/saved-meals", body: SavedMealsBody(savedMeals: savedMeals), token: token)
        return response.user
    }

    /// The whole list of starred foods.
    func updateFavoriteFoods(_ names: [String], token: String) async throws -> User {
        struct Body: Encodable { let favoriteFoods: [String] }
        let response: UserResponse = try await send("PUT", "api/auth/me/favorite-foods", body: Body(favoriteFoods: names), token: token)
        return response.user
    }

    func updateCoachStyle(_ style: CoachStyle, token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/coach-style", body: style, token: token)
        return response.user
    }

    func updateAbout(_ about: User.About, token: String) async throws -> User {
        let response: UserResponse = try await send("PUT", "api/auth/me/about", body: about, token: token)
        return response.user
    }

    /// The account as the server has it now (goals may have changed on the website).
    func me(token: String) async throws -> User {
        let response: UserResponse = try await send("GET", "api/auth/me", token: token)
        return response.user
    }

    func updateProfile(name: String, email: String, token: String) async throws -> User {
        struct Body: Encodable { let username, email: String }
        let response: UserResponse = try await send("PUT", "api/auth/me", body: Body(username: name, email: email), token: token)
        return response.user
    }

    /// Every other session ends; the answer's token keeps this one going.
    func changePassword(current: String, new: String, token: String) async throws -> String {
        struct Body: Encodable { let currentPassword, newPassword: String }
        let response: TokenResponse = try await send("PUT", "api/auth/me/password", body: Body(currentPassword: current, newPassword: new), token: token)
        return response.token
    }

    /// Signs out every other device and browser; returns this device's new token.
    func signOutOtherDevices(token: String) async throws -> String {
        let response: TokenResponse = try await send("POST", "api/auth/me/sessions/revoke", token: token)
        return response.token
    }

    /// Emails the confirmation link again; returns what to tell the user.
    func resendVerification(token: String) async throws -> String {
        let response: MessageResponse = try await send("POST", "api/auth/me/verify-email", token: token)
        return response.message
    }

    /// Everything stored for the account, as the JSON file the website downloads.
    func exportData(token: String) async throws -> Data {
        try await data("GET", "api/auth/me/export", token: token)
    }

    /// Deletes the account and everything in it. A wrong password is a 400 with a message.
    /// An account without a password confirms with its email instead.
    func deleteAccount(password: String, token: String) async throws {
        struct Body: Encodable { let password: String }
        let _: EmptyResponse = try await send("DELETE", "api/auth/me", body: Body(password: password), token: token)
    }
}

private struct SavedMealsBody: Encodable {
    let savedMeals: [SavedMeal]
}
