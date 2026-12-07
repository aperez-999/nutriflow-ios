import Testing
import UIKit
@testable import NutriFlowApp

struct MealPhotoTests {
    /// A noisy photo-sized image, so the JPEG doesn't compress to nothing.
    func photo(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            var generator = SystemRandomNumberGenerator()
            for x in stride(from: 0, to: Int(width), by: 8) {
                for y in stride(from: 0, to: Int(height), by: 8) {
                    UIColor(hue: .random(in: 0...1, using: &generator), saturation: 0.6, brightness: 0.8, alpha: 1).setFill()
                    context.fill(CGRect(x: x, y: y, width: 8, height: 8))
                }
            }
        }
    }

    @Test func aPhoneSizedPhotoIsShrunkToSendAsAJPEG() throws {
        let data = try #require(MealPhoto.prepared(photo(width: 4032, height: 3024)))
        let image = try #require(UIImage(data: data))
        #expect(image.size == CGSize(width: 1024, height: 768), "The longest side is 1,024, in proportion")
        #expect(data.count <= MealPhoto.maxBytes)
        #expect(data.prefix(3) == Data([0xFF, 0xD8, 0xFF]), "A JPEG, as the server expects")
    }

    @Test func aSmallPhotoIsNotEnlarged() throws {
        let data = try #require(MealPhoto.prepared(photo(width: 600, height: 800)))
        #expect(UIImage(data: data)?.size == CGSize(width: 600, height: 800))
    }

    @Test func somethingThatIsNotAPhotoIsRefused() {
        #expect(MealPhoto.prepared(Data("not a photo".utf8)) == nil)
    }
}
