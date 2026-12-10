import SwiftUI
import AppKit
import CinderCore

/// Replaceable art (F5-119 (2), ART_ASSET_MANIFEST §0): every drawn element has a stable asset name. When the asset
/// catalog holds an image with that name (PNG, PDF, …), it is shown instead of the drawing in code; otherwise the
/// drawing. So a finished illustration replaces a placeholder by adding one image set, without a code change.
/// Presentation only: art never carries rules.
struct ArtSlot<Fallback: View>: View {
    let name: String
    var contentMode: ContentMode = .fit
    let fallback: () -> Fallback

    init(_ name: String, contentMode: ContentMode = .fit, @ViewBuilder fallback: @escaping () -> Fallback) {
        self.name = name
        self.contentMode = contentMode
        self.fallback = fallback
    }

    var body: some View {
        if let image = ArtLibrary.image(named: name) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: contentMode)
        } else {
            fallback()
        }
    }
}

/// Looks up art assets once per name.
@MainActor
enum ArtLibrary {
    private static var cache: [String: NSImage?] = [:]

    static func image(named name: String) -> NSImage? {
        if let known = cache[name] { return known }
        let image = NSImage(named: NSImage.Name(name))
        cache[name] = image
        return image
    }

    /// The asset name for a content record: `tile.blood_path` → `art_tile_blood_path`.
    nonisolated static func name(for id: ContentID) -> String {
        "art_" + id.rawValue.replacingOccurrences(of: ".", with: "_")
    }
}
