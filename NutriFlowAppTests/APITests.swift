import Foundation
import Testing
@testable import NutriFlowApp

struct APIClientTests {
    @Test func logInPostsCredentialsAndReadsTheUser() async throws {
        let server = StubServer(status: 200, json: #"{"user":\#(userJSON),"token":"t0k"}"#)

        guard case .signedIn(let response) = try await server.client.logIn(email: "sam@example.com", password: "secret1") else {
            Issue.record("Expected a session")
            return
        }

        #expect(response.token == "t0k")
        #expect(response.user.username == "Sam")
        #expect(response.user.goals.weeklyWorkouts == 4)
        let request = try #require(server.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/api/auth/login")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(try server.lastBody() == ["email": "sam@example.com", "password": "secret1"])
    }

    @Test func twoStepSignInAsksForTheCode() async throws {
        let server = StubServer(status: 200, json: #"{"twoFactor":true,"challenge":"ch4","email":"s••@example.com"}"#)

        guard case .needsCode(let challenge) = try await server.client.logIn(email: "sam@example.com", password: "secret1") else {
            Issue.record("Expected a code to be asked for")
            return
        }
        #expect(challenge.challenge == "ch4")
        #expect(challenge.email == "s••@example.com")
    }

    @Test func signUpReadsTheUserFromResult() async throws {
        let server = StubServer(status: 201, json: #"{"result":\#(userJSON),"token":"new"}"#)

        let response = try await server.client.register(name: "Sam", email: "sam@example.com", password: "secret1")

        #expect(response.user.id == "u1")
        #expect(try server.lastBody()["username"] == "Sam")
    }

    @Test func wrongPasswordIsUnauthorizedWithTheServerMessage() async {
        let api = StubServer(status: 401, json: #"{"message":"Invalid email or password"}"#).client

        await #expect(throws: APIError.unauthorized("Invalid email or password")) {
            try await api.logIn(email: "sam@example.com", password: "nope")
        }
    }

    @Test func validationErrorsUseTheFirstMessage() async {
        let body = #"{"errors":[{"msg":"Password must be 6 or more characters"},{"msg":"other"}]}"#
        let api = StubServer(status: 400, json: body).client

        await #expect(throws: APIError.server(status: 400, message: "Password must be 6 or more characters")) {
            try await api.register(name: "Sam", email: "sam@example.com", password: "123")
        }
    }

    @Test func unreadableSuccessIsInvalidResponse() async {
        let api = StubServer(status: 200, json: "<html>").client

        await #expect(throws: APIError.invalidResponse) {
            try await api.logIn(email: "sam@example.com", password: "secret1")
        }
    }
}

struct APIErrorTests {
    @Test func serverErrorWithoutABodyGetsTheGenericMessage() {
        #expect(APIError(status: 500, body: Data()).message == APIError.genericMessage)
    }

    @Test func noConnectionIsOffline() {
        #expect(APIError(transport: URLError(.notConnectedToInternet)) == .offline)
        #expect(APIError(transport: URLError(.timedOut)) == .unreachable)
        #expect(APIError(transport: URLError(.cannotConnectToHost)) == .unreachable)
    }
}
