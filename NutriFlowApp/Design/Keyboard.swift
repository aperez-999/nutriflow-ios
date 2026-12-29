import UIKit

extension UIApplication {
    /// Closes the keyboard, whichever field it's for. A number pad has no return key, and a row
    /// of number boxes has no one focus to clear.
    func closeKeyboard() {
        sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
