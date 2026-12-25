import PhotosUI
import SwiftUI

/// Plain, a quiet falloff of light, or a photo of your own.
enum Wall: String, Codable, CaseIterable {
    case soft, plain, photo
    var name: String { rawValue.capitalized }
    /// A name from an older build falls back instead of resetting every setting.
    init(from d: Decoder) throws { self = Wall(rawValue: try d.singleValueContainer().decode(String.self)) ?? .soft }
}

struct Wallpaper: View {
    var wall: Wall?
    @Environment(Hub.self) private var hub
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let w = wall ?? hub.settings.saved.wall, dark = scheme == .dark
        if w == .photo, let p = hub.pictures.wall { Color.black.overlay { Image(uiImage: p).resizable().scaledToFill() }.overlay((dark ? Color.black : .white).opacity(dark ? 0.3 : 0.25)).clipped() }
        else if w == .plain { Color.ground }
        else {
            Color.ground.overlay { RadialGradient(colors: [Color(light: 0xFFFFFF, dark: 0x343842), .clear], center: UnitPoint(x: 0.78, y: 0.05), startRadius: 0, endRadius: 620) }
                .overlay { RadialGradient(colors: [Color(light: 0xD3D8E2, dark: 0x1C2028), .clear], center: UnitPoint(x: 0.1, y: 1.05), startRadius: 0, endRadius: 560) }
        }
    }
}

/// Pick a background, or a photo from the library.
struct Walls: View {
    @Environment(Hub.self) private var hub
    @State private var pick: PhotosPickerItem?
    var body: some View {
        HStack(spacing: 10) {
            ForEach([Wall.soft, .plain], id: \.self) { w in Tap(act: { withAnimation(.easeInOut(duration: 0.5)) { hub.settings.saved.wall = w } }) { frame(w) { Wallpaper(wall: w) } }.accessibilityLabel(w.name) }
            PhotosPicker(selection: $pick, matching: .images) { frame(.photo) { if hub.pictures.wall != nil { Wallpaper(wall: .photo) } else { Color.raised.overlay { Image(systemName: "photo.badge.plus").font(.title3) } } } }.accessibilityLabel("Choose a photo")
        }.onChange(of: pick) { _, i in guard let i else { return }; Task { if let d = try? await i.loadTransferable(type: Data.self) { await hub.pictures.paint(d) }; pick = nil } }
    }
    private func frame<V: View>(_ w: Wall, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(maxWidth: .infinity).frame(height: 58).clipShape(.rect(cornerRadius: 16, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ink.opacity(0.14)) }.overlay { RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Color.ink.opacity(hub.settings.saved.wall == w ? 0.9 : 0), lineWidth: 2.5).padding(-3.5) }
    }
}
