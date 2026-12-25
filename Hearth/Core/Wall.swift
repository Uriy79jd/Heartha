import PhotosUI
import SwiftUI

enum Wall: String, Codable, CaseIterable { case dunes, petals, ribbons, photo; var name: String { rawValue.capitalized } }

/// What the glass has to bend: three drawn wallpapers, or a photo.
struct Wallpaper: View {
    var wall: Wall?
    @Environment(Hub.self) private var hub
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let w = wall ?? hub.settings.saved.wall
        if w == .photo, let p = hub.pictures.wall { Color.black.overlay { Image(uiImage: p).resizable().scaledToFill() }.overlay((scheme == .dark ? Color.black : .white).opacity(scheme == .dark ? 0.3 : 0.25)).clipped() }
        else { Drawn(wall: w, dark: scheme == .dark) }
    }
}

private struct Drawn: View {
    let wall: Wall; let dark: Bool
    private func shades(_ light: [UInt32], _ deep: [UInt32]) -> [Color] { (dark ? deep : light).map { Color(hex: $0) } }
    var body: some View {
        Canvas(opaque: true) { c, s in
            switch wall { case .petals: petals(c, s); case .ribbons: ribbons(c, s); default: dunes(c, s) }
        }
    }
    private func sky(_ c: GraphicsContext, _ s: CGSize, _ k: [Color]) { c.fill(Path(CGRect(origin: .zero, size: s)), with: .linearGradient(Gradient(colors: k), startPoint: .zero, endPoint: CGPoint(x: s.width * 0.3, y: s.height))) }

    private func dunes(_ c: GraphicsContext, _ s: CGSize) {
        sky(c, s, shades([0x8FC4E8, 0xF6D9C4, 0xF9B48C], [0x141B45, 0x54336E, 0xC25C5B]))
        let sun = CGRect(x: s.width * 0.6, y: s.height * 0.16, width: s.height * 0.5, height: s.height * 0.5)
        c.fill(Path(ellipseIn: sun), with: .linearGradient(Gradient(colors: shades([0xFFF6E3, 0xFFD2A0], [0xFFD9A0, 0xF0705A])), startPoint: CGPoint(x: sun.midX, y: sun.minY), endPoint: CGPoint(x: sun.midX, y: sun.maxY)))
        let top = shades([0xF7B79A, 0xEF9A86, 0xDD7F80, 0xB96A83], [0xA84A63, 0x7C3764, 0x4F2A5E, 0x2A1C47]), low = shades([0xF3A184, 0xE08278, 0xC46C79, 0x94587A], [0x7C3764, 0x542A5C, 0x331F4D, 0x150F2C])
        for i in 0..<4 {
            let d = Double(i), high = Double(s.height), wide = Double(s.width)
            let base: Double = high * (0.5 + d * 0.13), rise: Double = high * (0.13 - d * 0.012)
            var p = Path(); p.move(to: CGPoint(x: 0, y: s.height))
            for x in stride(from: 0.0, through: wide + 6, by: 6) {
                let t: Double = x / wide, slow: Double = sin(t * 4.2 + d * 1.9) * 0.75, quick: Double = sin(t * 7.3 + d * 3.1) * 0.25
                p.addLine(to: CGPoint(x: x, y: base - rise * (slow + quick)))
            }
            p.addLine(to: CGPoint(x: s.width, y: s.height)); p.closeSubpath()
            c.fill(p, with: .linearGradient(Gradient(colors: [top[i], low[i]]), startPoint: CGPoint(x: 0, y: base - rise), endPoint: CGPoint(x: s.width * 0.2, y: s.height)))
        }
    }
    private func petals(_ c: GraphicsContext, _ s: CGSize) {
        sky(c, s, shades([0xCFE6F2, 0xB9D3F0], [0x0B1230, 0x101C44]))
        let a = shades([0x7FC4E6, 0x8E9BEA, 0xF3A7B8, 0xF8C58F], [0x1F6FA8, 0x4A46B8, 0xB0406F, 0xC9743A]), mid = CGPoint(x: s.width * 0.62, y: s.height * 0.6), r = s.height * 0.95
        for i in 0..<8 {
            var g = c; g.translateBy(x: mid.x, y: mid.y); g.rotate(by: .degrees(Double(i) * 45 + 12)); g.opacity = 0.62
            g.fill(Path(ellipseIn: CGRect(x: 0, y: -r * 0.27, width: r, height: r * 0.54)), with: .linearGradient(Gradient(colors: [a[i % 4], a[(i + 1) % 4].opacity(0.55)]), startPoint: .zero, endPoint: CGPoint(x: r, y: 0)))
        }
    }
    private func ribbons(_ c: GraphicsContext, _ s: CGSize) {
        sky(c, s, shades([0xD8EFE4, 0xA9D8D2], [0x04211F, 0x06343A]))
        let a = shades([0x8FD3B6, 0x5FBFB2, 0x4AA3B8, 0x5C8FC9, 0xA6D79A], [0x1E7A5E, 0x13616A, 0x164C7A, 0x28408A, 0x4C8A4A])
        for i in 0..<5 {
            let y: CGFloat = s.height * (0.02 + CGFloat(i) * 0.23); var p = Path()
            let start = CGPoint(x: -s.width * 0.1, y: y + s.height * 0.3), end = CGPoint(x: s.width * 1.1, y: y - s.height * 0.15)
            let one = CGPoint(x: s.width * 0.35, y: y - s.height * 0.45), two = CGPoint(x: s.width * 0.62, y: y + s.height * 0.7)
            p.move(to: start); p.addCurve(to: end, control1: one, control2: two)
            var g = c; g.addFilter(.shadow(color: .black.opacity(dark ? 0.45 : 0.16), radius: 24, y: -6))
            g.stroke(p, with: .linearGradient(Gradient(colors: [a[i], a[(i + 1) % 5]]), startPoint: .zero, endPoint: CGPoint(x: s.width, y: s.height)), style: StrokeStyle(lineWidth: s.height * 0.3, lineCap: .round))
        }
    }
}

/// Pick a wallpaper, or a photo from the library.
struct Walls: View {
    @Environment(Hub.self) private var hub
    @State private var pick: PhotosPickerItem?
    var body: some View {
        HStack(spacing: 10) {
            ForEach([Wall.dunes, .petals, .ribbons], id: \.self) { w in Tap(act: { withAnimation(.easeInOut(duration: 0.5)) { hub.settings.saved.wall = w } }) { frame(w) { Wallpaper(wall: w) } }.accessibilityLabel(w.name) }
            PhotosPicker(selection: $pick, matching: .images) { frame(.photo) { if hub.pictures.wall != nil { Wallpaper(wall: .photo) } else { Color.raised.overlay { Image(systemName: "photo.badge.plus").font(.title3) } } } }.accessibilityLabel("Choose a photo")
        }.onChange(of: pick) { _, i in guard let i else { return }; Task { if let d = try? await i.loadTransferable(type: Data.self) { await hub.pictures.paint(d) }; pick = nil } }
    }
    private func frame<V: View>(_ w: Wall, @ViewBuilder _ v: () -> V) -> some View {
        v().frame(maxWidth: .infinity).frame(height: 58).clipShape(.rect(cornerRadius: 16, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Color.ink.opacity(hub.settings.saved.wall == w ? 0.9 : 0), lineWidth: 2.5).padding(-3.5) }
    }
}
