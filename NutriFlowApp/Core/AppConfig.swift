import Foundation

enum AppConfig {
    /// The deployed website, whose `/api` the app talks to in release builds.
    /// Placeholder until the Vercel production URL is set here.
    static let productionURL = URL(string: "https://nutriflow.invalid")!

    /// Debug builds talk to the backend running on this Mac (`npm --prefix backend run dev`),
    /// release builds to the deployed site. `NUTRIFLOW_API_URL` overrides both; the UI tests
    /// use it to point the app at a test backend.
    static let apiBaseURL: URL = {
        if let value = ProcessInfo.processInfo.environment["NUTRIFLOW_API_URL"], let url = URL(string: value) {
            return url
        }
        #if DEBUG
        return URL(string: "http://localhost:3000")!
        #else
        return productionURL
        #endif
    }()
}
