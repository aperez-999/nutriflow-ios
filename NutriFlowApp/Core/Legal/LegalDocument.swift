import Foundation

/// The privacy policy and terms, as they apply to the app: written into it, so they read the
/// same offline and say what the phone itself does (Apple Health, the camera, what's kept here).
struct LegalDocument: Identifiable, Hashable {
    struct Section: Hashable {
        let title: String
        var text: String?
        var points: [String] = []
    }

    let id: String
    let title: String
    let summary: String
    let updated: String
    let sections: [Section]

    /// Links inside the app's text open these instead of a web page: nutriflow-legal://privacy.
    static let scheme = "nutriflow-legal"
    var url: URL { URL(string: "\(Self.scheme)://\(id)")! }

    static func from(_ url: URL) -> LegalDocument? {
        guard url.scheme == scheme else { return nil }
        return [privacy, terms].first { $0.id == url.host() }
    }

    static let privacy = LegalDocument(
        id: "privacy",
        title: "Privacy Policy",
        summary: "What NutriFlow keeps, why, and who else handles it.",
        updated: "December 27, 2026",
        sections: [
            Section(title: "What NutriFlow keeps", points: [
                "Your account: name, email, and a password stored only as a bcrypt hash, or the link to your Google account if you sign in with Google.",
                "What you log: meals, workouts, check-ins, water, weigh-ins, and the goals and body details you enter.",
                "What you tell the coach: your chats, your notes about yourself, the short notes the coach keeps, and plans you save.",
                "A profile photo, if you add one.",
            ]),
            Section(title: "How it's used",
                    text: "Only to run NutriFlow for you. Your targets, charts and coach answers come from your own logs. There are no ads, no analytics and no tracking, and your data is never sold or shared for marketing."),
            Section(title: "Apple Health",
                    text: "If you turn it on, NutriFlow reads sleep, heart rate variability, resting heart rate, active energy, weight and workouts, only the ones you allow. They fill in your check-in and add workouts from your watch. What you import is saved with your logs like anything you enter. Health data is never used for ads or shared with anyone for marketing. Your check-in, with the sleep and heart readings in it, is part of what the coach reads (see Services below). You can change access at any time in the Health app."),
            Section(title: "Camera and photos", points: [
                "Barcodes are read on the phone.",
                "A meal photo or a nutrition label photo is made smaller on the phone, sent once for an estimate, and not stored.",
                "When you choose a photo, NutriFlow sees only that photo, not your library.",
            ]),
            Section(title: "On this phone", points: [
                "A copy of your logs, so the app opens at once and can log without signal. It's removed when you sign out.",
                "Your sign-in, kept in the iOS Keychain.",
                "Your settings, and foods you added from a label photo.",
                "Face ID or the passcode is checked by iOS. NutriFlow never sees it.",
            ]),
            Section(title: "Services that handle your data", text: "Each gets only what its job needs.", points: [
                "MongoDB Atlas stores the database, and Vercel runs the server.",
                "Groq runs the AI. Each coach message goes with a short summary of your profile, recent logs and check-ins. That includes sleep, soreness, weight, injuries and how your heart rate compares to usual, some of it from Apple Health if you use it. What you describe and the photos you send for an estimate go there too.",
                "The USDA food database and Open Food Facts receive the foods you search for and the barcodes you scan, never who you are.",
                "Google receives your sign-in only if you choose Continue with Google.",
                "Gmail sends account emails, such as sign-in codes and password resets.",
            ]),
            Section(title: "Security",
                    text: "Everything travels over HTTPS. You can add two-step sign-in with an emailed code, and lock the app with Face ID. Changing your password signs out every other device. No system is perfectly secure, so use a password you don't use anywhere else."),
            Section(title: "Your choices",
                    text: "Download everything NutriFlow keeps about you, or delete your account and all of its data, from Settings under Your data. Deleting is immediate and permanent. Notifications, Apple Health and the camera can each be turned off in iOS Settings."),
            Section(title: "Changes and questions",
                    text: "If this policy changes, the new version will be here with a new date. Questions go through Contact in Settings."),
        ]
    )

    static let terms = LegalDocument(
        id: "terms",
        title: "Terms of Service",
        summary: "The rules for using NutriFlow, in plain words.",
        updated: "December 27, 2026",
        sections: [
            Section(title: "Using NutriFlow",
                    text: "NutriFlow is free for personal, non-commercial use. By creating an account or using the app, you agree to these terms. If you don't agree, please don't use it."),
            Section(title: "Not medical advice",
                    text: "Targets, plans, estimates and coach answers are general guidance worked out from what you log. They aren't medical, nutritional or training advice for your situation. Talk to a doctor or a qualified professional before changing your diet or training, especially if you have a health condition, an injury or are pregnant. Stop any exercise that causes pain or dizziness."),
            Section(title: "Estimates can be wrong",
                    text: "Calories and macros from photos, descriptions, barcodes and workouts are estimates. The AI and the food databases can be wrong, so check anything that looks off before you rely on it."),
            Section(title: "Your account",
                    text: "Keep your sign-in to yourself. You're responsible for what happens under your account. If you think someone else has used it, change your password, which signs out every other device."),
            Section(title: "Fair use",
                    text: "Don't try to break, overload or get around the limits of the service, reach other people's data, or use it to send spam. Daily limits on the AI keep it free for everyone. Accounts that misuse the service may be removed."),
            Section(title: "Your content",
                    text: "What you log and write stays yours. NutriFlow only uses it to run the service for you, as the privacy policy describes, and you can download or delete it at any time."),
            Section(title: "Changes and availability",
                    text: "NutriFlow is provided as is, without warranties. Features may change, and the service may be paused or stopped. To the extent the law allows, NutriFlow isn't liable for losses that come from using it."),
            Section(title: "Governing law",
                    text: "These terms are governed by the laws of the United States. If they change, the new version will be here with a new date."),
        ]
    )
}
