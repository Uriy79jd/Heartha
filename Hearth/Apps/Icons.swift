import SwiftUI

/// App icons, drawn in layers: a lit background, a glyph with depth, and a glass edge.
struct AppIcon: View {
    let app: AppKind; var size: CGFloat = 64
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
        ZStack {
            if app == .music { Image("GlassMusic").resizable().scaledToFill() }
            else { LinearGradient(colors: back.map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom); art }
        }
        .frame(width: size, height: size).clipShape(shape)
        .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.08), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(0.8, size * 0.013)) }
        .shadow(color: .black.opacity(0.22), radius: size * 0.09, y: size * 0.05).accessibilityHidden(true)
    }
    private var back: [UInt32] {
        switch app {
        case .home: [0xFFB65C, 0xF2703A]; case .calendar: [0xFF8A7A, 0xE0415C]; case .weather: [0x3B6FE0, 0xFFA880]; case .notes: [0xFFDA6B, 0xF3A42B]
        case .reminders: [0x7C8BFF, 0x4A4BDB]; case .timers: [0x45464F, 0x17181D]; case .recipes: [0x8BDD7E, 0x2FA45F]; case .photos: [0xC48BFF, 0x7A48E0]
        case .cameras: [0xE9EDF3, 0xAFB9C7]; case .ask: [0x45E0D0, 0x1583B8]; default: [0xB9BEC9, 0x737987]
        }
    }
    private func p(_ v: Double) -> CGFloat { size * v }
    private var white: LinearGradient { LinearGradient(colors: [.white, Color(white: 0.88)], startPoint: .top, endPoint: .bottom) }
    private func bar(_ w: Double, _ h: Double, _ c: Color, _ x: Double, _ y: Double) -> some View { Capsule().fill(c).frame(width: p(w), height: p(h)).offset(x: p(x), y: p(y)) }
    @ViewBuilder private var art: some View {
        switch app {
        case .home:
            ZStack {
                House().fill(white).frame(width: p(0.62), height: p(0.56)).shadow(color: .black.opacity(0.22), radius: p(0.04), y: p(0.03))
                UnevenRoundedRectangle(topLeadingRadius: p(0.08), topTrailingRadius: p(0.08)).fill(LinearGradient(colors: [Color(hex: 0xFFC46B), Color(hex: 0xEE6A35)], startPoint: .top, endPoint: .bottom)).frame(width: p(0.16), height: p(0.24)).offset(y: p(0.16))
            }
        case .calendar:
            ZStack {
                RoundedRectangle(cornerRadius: p(0.11), style: .continuous).fill(white).frame(width: p(0.62), height: p(0.58)).offset(y: p(0.03)).shadow(color: .black.opacity(0.22), radius: p(0.04), y: p(0.03))
                ForEach(0..<9, id: \.self) { i in Circle().fill(i == 4 ? Color(hex: 0xE8435A) : Color(hex: 0xC9CDD6)).frame(width: p(i == 4 ? 0.15 : 0.09)).offset(x: p(Double(i % 3 - 1) * 0.17), y: p(Double(i / 3 - 1) * 0.155 + 0.04)) }
                bar(0.05, 0.15, .white, -0.15, -0.27); bar(0.05, 0.15, .white, 0.15, -0.27)
            }
        case .weather:
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: 0xFFF3B8), Color(hex: 0xFFB53D)], startPoint: .top, endPoint: .bottom)).frame(width: p(0.46)).shadow(color: Color(hex: 0xFFD77A).opacity(0.8), radius: p(0.12)).offset(y: p(-0.02))
                Ellipse().fill(.white.opacity(0.55)).frame(width: p(0.95), height: p(0.5)).offset(x: p(-0.3), y: p(0.38)); Ellipse().fill(white).frame(width: p(1.05), height: p(0.52)).offset(x: p(0.24), y: p(0.44))
            }
        case .notes:
            ZStack {
                RoundedRectangle(cornerRadius: p(0.07), style: .continuous).fill(white).frame(width: p(0.5), height: p(0.6)).overlay { VStack(alignment: .leading, spacing: p(0.07)) { ForEach([0.33, 0.32, 0.2], id: \.self) { w in Capsule().fill(Color(hex: 0xC9CDD6)).frame(width: p(w), height: p(0.035)) } }.offset(x: p(-0.02), y: p(-0.05)) }.rotationEffect(.degrees(-7)).shadow(color: .black.opacity(0.2), radius: p(0.04), y: p(0.03))
                Image(systemName: "pencil").font(.system(size: p(0.38), weight: .bold)).foregroundStyle(LinearGradient(colors: [Color(hex: 0xFF8A4A), Color(hex: 0xD9482B)], startPoint: .top, endPoint: .bottom)).offset(x: p(0.17), y: p(0.13)).shadow(color: .black.opacity(0.2), radius: p(0.02), y: p(0.02))
            }
        case .reminders:
            VStack(spacing: p(0.075)) {
                ForEach(0..<3, id: \.self) { i in HStack(spacing: p(0.07)) { ZStack { Circle().fill(i == 2 ? .white.opacity(0.35) : .white); if i < 2 { Image(systemName: "checkmark").font(.system(size: p(0.09), weight: .heavy)).foregroundStyle(Color(hex: 0x4A4BDB)) } }.frame(width: p(0.17), height: p(0.17)); Capsule().fill(.white.opacity(i == 2 ? 0.9 : 0.5)).frame(width: p(0.34), height: p(0.065)) } }
            }.shadow(color: .black.opacity(0.2), radius: p(0.03), y: p(0.02))
        case .timers:
            ZStack {
                Circle().stroke(.white.opacity(0.16), lineWidth: p(0.09)).frame(width: p(0.6)); Circle().trim(from: 0, to: 0.7).stroke(AngularGradient(colors: [Color(hex: 0xFFC44D), Color(hex: 0xFF6A2B)], center: .center), style: StrokeStyle(lineWidth: p(0.09), lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: p(0.6))
                Capsule().fill(white).frame(width: p(0.055), height: p(0.24)).offset(y: p(-0.09)).rotationEffect(.degrees(40)); Circle().fill(.white).frame(width: p(0.1))
            }
        case .recipes:
            ZStack {
                Circle().fill(white).frame(width: p(0.66)).shadow(color: .black.opacity(0.22), radius: p(0.04), y: p(0.03)); Circle().stroke(Color(hex: 0xD5DAD6), lineWidth: p(0.02)).frame(width: p(0.48))
                Image(systemName: "leaf.fill").font(.system(size: p(0.3), weight: .semibold)).foregroundStyle(LinearGradient(colors: [Color(hex: 0x74CF6B), Color(hex: 0x1F8E50)], startPoint: .top, endPoint: .bottom))
            }
        case .photos:
            ZStack {
                RoundedRectangle(cornerRadius: p(0.09), style: .continuous).fill(.white.opacity(0.45)).frame(width: p(0.52), height: p(0.44)).rotationEffect(.degrees(-12)).offset(x: p(-0.05), y: p(-0.07))
                RoundedRectangle(cornerRadius: p(0.09), style: .continuous).fill(white).frame(width: p(0.58), height: p(0.48)).overlay {
                    ZStack { LinearGradient(colors: [Color(hex: 0x8AD0FF), Color(hex: 0xD8F0FF)], startPoint: .top, endPoint: .bottom); Circle().fill(Color(hex: 0xFFC94D)).frame(width: p(0.11)).offset(x: p(0.13), y: p(-0.09)); Ellipse().fill(Color(hex: 0x58B87A)).frame(width: p(0.5), height: p(0.3)).offset(x: p(-0.1), y: p(0.19)); Ellipse().fill(Color(hex: 0x2F9668)).frame(width: p(0.44), height: p(0.24)).offset(x: p(0.16), y: p(0.2)) }.clipShape(.rect(cornerRadius: p(0.055), style: .continuous)).padding(p(0.045))
                }.offset(x: p(0.03), y: p(0.05)).shadow(color: .black.opacity(0.25), radius: p(0.04), y: p(0.03))
            }
        case .cameras:
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: 0x50545F), Color(hex: 0x16181E)], startPoint: .top, endPoint: .bottom)).frame(width: p(0.66)).shadow(color: .black.opacity(0.35), radius: p(0.05), y: p(0.04))
                Circle().fill(RadialGradient(colors: [Color(hex: 0x6FB6FF), Color(hex: 0x233A88), Color(hex: 0x0B0F22)], center: .center, startRadius: 0, endRadius: p(0.21))).frame(width: p(0.42)); Circle().fill(.white.opacity(0.85)).frame(width: p(0.09)).offset(x: p(-0.08), y: p(-0.09)); Circle().fill(Color(hex: 0x43E07A)).frame(width: p(0.055)).offset(x: p(0.31), y: p(-0.31))
            }
        case .ask:
            ZStack {
                Image(systemName: "bubble.fill").font(.system(size: p(0.6))).foregroundStyle(white).shadow(color: .black.opacity(0.2), radius: p(0.04), y: p(0.03))
                HStack(spacing: p(0.05)) { ForEach([0.12, 0.24, 0.17, 0.08], id: \.self) { h in Capsule().fill(LinearGradient(colors: [Color(hex: 0x2CC9C4), Color(hex: 0x1583B8)], startPoint: .top, endPoint: .bottom)).frame(width: p(0.055), height: p(h)) } }.offset(y: p(-0.03))
            }
        default:
            VStack(spacing: p(0.1)) { ForEach([0.13, -0.12, 0.05], id: \.self) { x in ZStack { Capsule().fill(.white.opacity(0.45)).frame(width: p(0.58), height: p(0.07)); Circle().fill(white).frame(width: p(0.17)).shadow(color: .black.opacity(0.3), radius: p(0.025), y: p(0.02)).offset(x: p(x)) }.frame(height: p(0.12)) } }
        }
    }
    private struct House: Shape {
        func path(in r: CGRect) -> Path {
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }
            var p = Path(); let k = r.width * 0.09
            p.move(to: at(0.5, 0)); p.addArc(tangent1End: at(1.02, 0.5), tangent2End: at(0.88, 0.5), radius: k); p.addLine(to: at(0.88, 0.5)); p.addArc(tangent1End: at(0.88, 1), tangent2End: at(0.5, 1), radius: k); p.addArc(tangent1End: at(0.12, 1), tangent2End: at(0.12, 0.5), radius: k); p.addLine(to: at(0.12, 0.5)); p.addArc(tangent1End: at(-0.02, 0.5), tangent2End: at(0.5, 0), radius: k)
            p.closeSubpath(); return p
        }
    }
}
