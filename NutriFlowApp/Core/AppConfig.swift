import Foundation

enum AppConfig {
    /// The deployed website, whose `/api` the app talks to in release builds.
    static let productionURL = URL(string: "https://nutriflowdev.vercel.app")!

    /// Debug builds in the Simulator talk to the backend running on this Mac
    /// (`npm --prefix backend run dev`); everything on a real iPhone talks to the deployed site,
    /// since "localhost" there is the phone. `NUTRIFLOW_API_URL` overrides both; the UI tests
    /// use it to point the app at a test backend.
    static let apiBaseURL: URL = {
        if let value = ProcessInfo.processInfo.environment["NUTRIFLOW_API_URL"], let url = URL(string: value) {
            return url
        }
        #if DEBUG && targetEnvironment(simulator)
        return URL(string: "http://localhost:3000")!
        #else
        return productionURL
        #endif
    }()

    /// The iOS OAuth client ID from Google Cloud ("….apps.googleusercontent.com"), for Sign in
    /// with Google. It isn't a secret. Empty turns the button off.
    private static let bundledGoogleClientID = ""

    /// `GOOGLE_IOS_CLIENT_ID` in the scheme's environment overrides the bundled one.
    static let googleClientID: String? = {
        let value = ProcessInfo.processInfo.environment["GOOGLE_IOS_CLIENT_ID"] ?? bundledGoogleClientID
        return value.isEmpty ? nil : value
    }()
}
