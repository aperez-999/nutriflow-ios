import SwiftUI
import UIKit

/// The person's photo in a circle, or their initials until they add one. Loaded once per
/// change (the account says when it last changed) and kept on the phone.
struct ProfilePhoto: View {
    @Environment(SessionStore.self) private var session
    let user: User
    var size: CGFloat = 72

    @State private var image: UIImage?

    private struct Saved: Codable {
        let updatedAt: String
        let data: Data
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(initials)
                    .font(.custom("BigShoulders-ExtraBold", size: size * 0.4, relativeTo: .title))
                    .foregroundStyle(.onInk)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.ink)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .overlay(Circle().strokeBorder(.border))
        .accessibilityLabel(image == nil ? "No profile photo" : "Your profile photo")
        .task(id: user.avatarUpdatedAt) { await load() }
    }

    /// "SB" from "Sam Brooks", "S" from "Sam".
    private var initials: String {
        user.username.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    private func load() async {
        guard let updatedAt = user.avatarUpdatedAt else {
            image = nil
            return
        }
        let cache = DiskCache.forAccount(user.id)
        if let saved = cache.load(Saved.self, "avatar"), saved.updatedAt == updatedAt {
            image = UIImage(data: saved.data)
            return
        }
        guard let data = try? await session.authorized({ try await $0.avatar(token: $1) }) else { return }
        image = UIImage(data: data)
        cache.save(Saved(updatedAt: updatedAt, data: data), "avatar")
    }

    /// A picked photo as it is uploaded: the centre square, 256 points wide, as JPEG.
    static func prepared(_ data: Data) -> Data? {
        guard let source = UIImage(data: data) else { return nil }
        let side = min(source.size.width, source.size.height)
        let crop = CGRect(x: (source.size.width - side) / 2, y: (source.size.height - side) / 2, width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let target = CGSize(width: 256, height: 256)
        let square = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            // Draw the whole image so its scale and orientation are honoured, offset to the square.
            let scale = target.width / side
            source.draw(in: CGRect(x: -crop.minX * scale, y: -crop.minY * scale,
                                   width: source.size.width * scale, height: source.size.height * scale))
        }
        return square.jpegData(compressionQuality: 0.8)
    }
}
