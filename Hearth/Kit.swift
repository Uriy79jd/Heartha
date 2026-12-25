import SwiftUI

/// Button that clicks. Everything tappable goes through this.
struct Press<L: View>: View {
    var kind: Touch.Kind? = .tap
    let action: () -> Void
    @ViewBuilder var label: () -> L
    var body: some View {
        Button { if let kind { Touch.shared.play(kind) }; action() } label: { label().contentShape(.rect) }.buttonStyle(Sink())
    }
}
struct Sink: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.955 : 1).animation(.spring(duration: 0.22, bounce: 0.45), value: configuration.isPressed)
    }
}
struct RoundButton: View {
    let symbol: String, label: String; var size: CGFloat = 46; var kind: Touch.Kind? = .tap; let action: () -> Void
    var body: some View {
        Press(kind: kind, action: action) { Image(systemName: symbol).font(.system(size: size * 0.38, weight: .semibold)).frame(width: size, height: size).glassEffect(.regular.interactive(), in: .circle) }.accessibilityLabel(label)
    }
}
struct WideButton: View {
    let title: String; var symbol: String?; var prominent = false; let action: () -> Void
    @Environment(Prefs.self) private var prefs
    var body: some View {
        Press(action: action) {
            HStack(spacing: 8) { if let symbol { Image(systemName: symbol) }; Text(title) }.font(.headline).foregroundStyle(prominent ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 52).glassEffect(prominent ? .regular.tint(prefs.accent).interactive() : .regular.interactive(), in: .capsule)
        }
    }
}
/// Things arrive one after another with a small spring.
struct Rise: ViewModifier {
    let index: Int
    @State private var up = false
    @Environment(\.accessibilityReduceMotion) private var still
    init(_ i: Int) { index = i }
    func body(content: Content) -> some View {
        content.opacity(up ? 1 : 0).scaleEffect(up ? 1 : 0.82).offset(y: up ? 0 : 18)
            .onAppear { if still { up = true } else { withAnimation(.spring(duration: 0.5, bounce: 0.32).delay(Double(min(index, 12)) * 0.035)) { up = true } } }
    }
}

extension EnvironmentValues { @Entry var insets = EdgeInsets() }

/// Placeholder text that stays readable on glass.
func hint(_ s: String) -> Text { Text(s).foregroundStyle(.white.opacity(0.65)) }

extension View {
    func card(_ r: CGFloat = 28) -> some View { padding(18).frame(maxWidth: .infinity, alignment: .leading).glassEffect(.regular, in: .rect(cornerRadius: r)) }
}

/// Chunky slider with a click at every step.
struct BarSlider: View {
    @Binding var value: Double
    var symbol: String, label: String, fill: AnyShapeStyle = AnyShapeStyle(.white), steps = 20, height: CGFloat = 78, knob = false
    @State private var start: Double?
    @State private var last = -1
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                if knob {
                    Rectangle().fill(fill)
                    Capsule().fill(.white).frame(width: 8).padding(.vertical, 14).shadow(radius: 4).offset(x: 10 + value * (g.size.width - 28))
                } else {
                    Rectangle().fill(.white.opacity(0.1))
                    Rectangle().fill(fill).frame(width: max(0, g.size.width * value))
                }
                HStack(spacing: 10) { Image(systemName: symbol).font(.title3.weight(.semibold)); Text(label).font(.headline) }
                    .foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 9).background(.black.opacity(0.42), in: .capsule).padding(.leading, 14)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2).onChanged { d in
                if start == nil { start = value }
                let v = min(1, max(0, (start ?? 0) + d.translation.width / g.size.width))
                value = v
                let q = Int((v * Double(steps)).rounded()); if q != last { if last >= 0 { Touch.shared.play(.tick) }; last = q }
            }.onEnded { _ in start = nil; last = -1 })
            .simultaneousGesture(SpatialTapGesture().onEnded { t in Touch.shared.play(.tap); withAnimation(.snappy) { value = min(1, max(0, t.location.x / g.size.width)) } })
        }
        .frame(height: height).clipShape(.rect(cornerRadius: 26))
        .accessibilityElement().accessibilityLabel(label).accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { value = min(1, max(0, value + ($0 == .increment ? 0.1 : -0.1))) }
    }
}

struct Avatar: View {
    let person: Person?; var size: CGFloat = 34
    var body: some View {
        Circle().fill((person?.color ?? .gray).gradient).frame(width: size, height: size)
            .overlay { if let c = person?.name.first { Text(String(c)).font(.system(size: size * 0.46, weight: .bold, design: .rounded)).foregroundStyle(.black.opacity(0.75)) } else { Image(systemName: "person.fill").font(.system(size: size * 0.42)).foregroundStyle(.white) } }
    }
}

/// Moving colour behind everything. Follows the hour and the weather in Sky mode.
struct BackdropView: View {
    let style: Backdrop; var weather: Forecast?; var calm = false; var paused = false
    @Environment(\.accessibilityReduceMotion) private var still
    private func palette(_ d: Date) -> [Color] {
        func h(_ x: UInt32) -> Color { Color(red: Double(x >> 16 & 255) / 255, green: Double(x >> 8 & 255) / 255, blue: Double(x & 255) / 255) }
        switch style {
        case .coral: return [h(0x3A0F1E), h(0x8E2B3F), h(0xF0705A), h(0xFFB08A)]
        case .forest: return [h(0x06231B), h(0x0F4A38), h(0x2E8062), h(0xA9D18E)]
        case .ocean: return [h(0x03182F), h(0x07427A), h(0x1684C4), h(0x7FE0E6)]
        case .graphite: return [h(0x0A0B0D), h(0x1B1E23), h(0x343A42), h(0x6B7480)]
        case .sky:
            let gray = (weather?.code ?? 0) >= 3
            let rise = weather?.days.first?.rise, set = weather?.days.first?.set
            let hr = Double(Calendar.current.component(.hour, from: d)) + Double(Calendar.current.component(.minute, from: d)) / 60
            let r = rise.map { d.timeIntervalSince($0) / 3600 } ?? hr - 7, s = set.map { $0.timeIntervalSince(d) / 3600 } ?? 19 - hr
            if r < -0.9 || s < -0.9 { return [h(0x030A1C), h(0x0A1E42), h(0x173A6B), h(0x3E6A9E)] }
            if abs(r) <= 0.9 { return [h(0x22345F), h(0x7A5B86), h(0xEB8E72), h(0xFFD29A)] }
            if abs(s) <= 0.9 { return [h(0x14264F), h(0x5D3D73), h(0xE06A50), h(0xFFB56B)] }
            return gray ? [h(0x24405C), h(0x3F6484), h(0x7497B2), h(0xB9CEDC)] : [h(0x0B4DA8), h(0x1C78D8), h(0x57AFF2), h(0xBFE6FF)]
        }
    }
    var body: some View {
        TimelineView(.animation(minimumInterval: calm ? 0.1 : 1 / 24, paused: still || paused)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate / 9, c = palette(tl.date)
            let a = Float(sin(t) * 0.12), b = Float(cos(t * 0.8) * 0.12)
            let top: Float = 0.5 + a, left: Float = 0.45 + b, midX: Float = 0.5 - b, right: Float = 0.55 - a, low: Float = 0.5 + b
            let pts: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(top, 0), SIMD2(1, 0), SIMD2(0, left), SIMD2(midX, top), SIMD2(1, right), SIMD2(0, 1), SIMD2(low, 1), SIMD2(1, 1)]
            MeshGradient(width: 3, height: 3, points: pts,
                         colors: [c[0], c[0], c[1], c[1], c[1], c[2], c[1], c[2], c[3]])
            .overlay { if style == .sky, let w = weather, w.snows || w.rains, !still { Canvas { x, size in fall(x, size, tl.date.timeIntervalSinceReferenceDate, w.snows) } } }
        }
        .ignoresSafeArea()
    }
    private func fall(_ x: GraphicsContext, _ s: CGSize, _ t: Double, _ snow: Bool) {
        for i in 0..<(snow ? 70 : 90) {
            let f = Double(i), depth = 0.4 + (f * 0.618).truncatingRemainder(dividingBy: 1) * 0.6
            let speed = snow ? 34 * depth : 620 * depth
            let y = (f * 97.3 + t * speed).truncatingRemainder(dividingBy: s.height + 40) - 20
            let px = (f * 61.7 + (snow ? sin(t * 0.6 + f) * 16 : 0)).truncatingRemainder(dividingBy: s.width + 20)
            if snow { let r = 2.2 * depth; x.fill(Path(ellipseIn: CGRect(x: px, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.55 * depth))) }
            else { var p = Path(); p.move(to: .init(x: px, y: y)); p.addLine(to: .init(x: px - 2, y: y + 20 * depth)); x.stroke(p, with: .color(.white.opacity(0.24 * depth)), lineWidth: 1.2) }
        }
    }
}
func clock(_ s: Double) -> String {
    let t = Int(s.rounded(.up)); return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
}
