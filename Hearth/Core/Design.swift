import SwiftUI

// One ground, one surface, one ink. Colour belongs to content: skies, covers, photos, small icons.
extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    init(light: UInt32, dark: UInt32) { self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) }) }
    static let ground = Color(light: 0xF0F0F2, dark: 0x08080A)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1A1A1E)
    static let raised = Color(light: 0xE6E6EA, dark: 0x2A2A30)
    static let ink = Color(light: 0x121214, dark: 0xF7F7F8)
    static let quiet = Color(light: 0x66666E, dark: 0x9C9CA6)
    /// The opposite of ink, for text on filled shapes.
    static let paper = Color(light: 0xFFFFFF, dark: 0x0E0E10)
}

extension Font {
    static func numeral(_ size: CGFloat, _ weight: Font.Weight = .light) -> Font { .system(size: size, weight: weight) }
}

extension Animation {
    static let settle = Animation.spring(duration: 0.45, bounce: 0.14)
    static let calm = Animation.smooth(duration: 0.3)
}

extension EnvironmentValues { @Entry var edges = EdgeInsets() }

struct Panel: ViewModifier {
    var radius: CGFloat; var fill: Color
    func body(content: Content) -> some View { content.background(fill, in: .rect(cornerRadius: radius, style: .continuous)).contentShape(.rect(cornerRadius: radius)) }
}
struct Margins: ViewModifier {
    @Environment(\.edges) private var e
    func body(content: Content) -> some View { content.padding(.leading, max(28, e.leading)).padding(.trailing, max(28, e.trailing)).padding(.bottom, max(22, e.bottom) + 8) }
}
extension View {
    func panel(_ radius: CGFloat = 32, _ fill: Color = .surface) -> some View { modifier(Panel(radius: radius, fill: fill)) }
    func margins() -> some View { modifier(Margins()) }
    /// Plain text the size a reader needs from across the counter.
    func secondary() -> some View { font(.subheadline).foregroundStyle(Color.quiet) }
}

/// Everything that can be pressed. It sinks a little, clicks once and comes back.
struct Tap<Label: View>: View {
    var feel: Feel.Touch? = .tap
    let act: () -> Void
    @ViewBuilder var label: Label
    init(_ feel: Feel.Touch? = .tap, act: @escaping () -> Void, @ViewBuilder label: () -> Label) { self.feel = feel; self.act = act; self.label = label() }
    var body: some View { Button { if let feel { Feel.play(feel) }; act() } label: { label.contentShape(.rect) }.buttonStyle(Sink()) }
    private struct Sink: ButtonStyle {
        func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.96 : 1).animation(.spring(duration: 0.25, bounce: 0.4), value: c.isPressed) }
    }
}

struct Dot: View {
    let icon: String; let name: String; var size: CGFloat = 52; var on = false; var feel: Feel.Touch = .tap; let act: () -> Void
    var body: some View {
        Tap(feel, act: act) { Image(systemName: icon).font(.system(size: size * 0.36, weight: .medium)).foregroundStyle(on ? Color.paper : .ink).contentTransition(.symbolEffect(.replace)).frame(width: size, height: size).background(on ? Color.ink : .raised, in: .circle) }
            .accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct Wide: View {
    let title: String; var icon: String?; var strong = false; let act: () -> Void
    var body: some View {
        Tap(act: act) {
            HStack(spacing: 10) { if let icon { Image(systemName: icon) }; Text(title).lineLimit(1).minimumScaleFactor(0.8) }.font(.headline).foregroundStyle(strong ? Color.paper : .ink)
                .padding(.horizontal, 24).frame(maxWidth: .infinity, minHeight: 54).background(strong ? Color.ink : .raised, in: .capsule)
        }
    }
}

/// A thick track you drag anywhere on. It ticks as it passes each step.
struct Track: View {
    @Binding var value: Double
    let icon: String; let name: String
    var height: CGFloat = 64
    var steps = 20
    var paint: LinearGradient?
    @State private var from: Double?
    @State private var step = -1
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                if let paint {
                    Rectangle().fill(paint)
                    Capsule().fill(.white).frame(width: 7, height: height * 0.56).shadow(color: .black.opacity(0.35), radius: 4).offset(x: 14 + value * (g.size.width - 35))
                } else {
                    Color.raised
                    Color.ink.frame(width: g.size.width * value)
                    Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(g.size.width * value > 50 ? Color.paper : .ink).padding(.leading, 22)
                }
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 3).onChanged { d in
                let base = from ?? value; from = base
                value = min(1, max(0, base + d.translation.width / g.size.width))
                let s = Int((value * Double(steps)).rounded())
                if s != step { if step >= 0 { Feel.play(.tick) }; step = s }
            }.onEnded { _ in from = nil; step = -1 })
            .simultaneousGesture(SpatialTapGesture().onEnded { t in Feel.play(.tap); withAnimation(.calm) { value = min(1, max(0, t.location.x / g.size.width)) } })
        }
        .frame(height: height).clipShape(.capsule)
        .accessibilityElement().accessibilityLabel(name).accessibilityValue("\(Int(value * 100)) percent")
        .accessibilityAdjustableAction { value = min(1, max(0, value + ($0 == .increment ? 0.1 : -0.1))) }
    }
}

struct Pick<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var value: Value
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { o in
                    Tap(act: { withAnimation(.calm) { value = o.0 } }) { Text(o.1).font(.headline).foregroundStyle(value == o.0 ? Color.paper : .ink).padding(.horizontal, 20).frame(height: 48).background(value == o.0 ? Color.ink : .raised, in: .capsule) }.accessibilityAddTraits(value == o.0 ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden).clipShape(.capsule)
    }
}

struct Field: View {
    let hint: String; @Binding var text: String; var secret = false; var submit: () -> Void = {}
    var body: some View {
        Group { if secret { SecureField(hint, text: $text, prompt: Text(hint).foregroundStyle(Color.quiet)) } else { TextField(hint, text: $text, prompt: Text(hint).foregroundStyle(Color.quiet)) } }
            .font(.title3).foregroundStyle(Color.ink).submitLabel(.done).onSubmit(submit).padding(.horizontal, 22).frame(height: 56).background(Color.raised, in: .capsule)
    }
}

struct Face: View {
    let person: Person?; var size: CGFloat = 36
    var body: some View {
        Circle().fill(person.map { Color(hue: $0.hue, saturation: 0.32, brightness: 0.92) } ?? .raised).frame(width: size, height: size).overlay {
            if let c = person?.name.first { Text(String(c)).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.black.opacity(0.75)) } else { Image(systemName: "person.fill").font(.system(size: size * 0.4)).foregroundStyle(Color.quiet) }
        }
    }
}

/// Content comes in softly, one piece after the next.
struct Arrive: ViewModifier {
    let order: Int
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(here ? 1 : 0).offset(y: here ? 0 : 14).onAppear { withAnimation(still ? nil : .spring(duration: 0.55, bounce: 0.12).delay(Double(min(order, 10)) * 0.03)) { here = true } }
    }
}
extension View { func arrive(_ order: Int = 0) -> some View { modifier(Arrive(order: order)) } }

/// Tap and hold on one shape, polite to the scroll view around it.
struct TapHold: ViewModifier {
    let tap: () -> Void; let hold: () -> Void
    @State private var down = false
    func body(content: Content) -> some View {
        content.scaleEffect(down ? 0.965 : 1).animation(.spring(duration: 0.25, bounce: 0.35), value: down).onTapGesture(perform: tap)
            .onLongPressGesture(minimumDuration: 0.42, maximumDistance: 12) { Feel.play(.hold); hold() } onPressingChanged: { down = $0 }
    }
}

/// A scrolling column with the app's margins.
struct Page<Content: View>: View {
    var width: CGFloat = 1100
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) { content }.frame(maxWidth: width, alignment: .leading).frame(maxWidth: .infinity).padding(.top, 8).margins() }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
    }
}

/// What a screen says when it has nothing to show yet.
struct Empty<Actions: View>: View {
    let icon: String; let title: String; let text: String
    @ViewBuilder var actions: Actions
    var body: some View {
        HStack(spacing: 40) {
            Image(systemName: icon).font(.system(size: 76, weight: .thin)).foregroundStyle(Color.ink).frame(width: 130)
            VStack(alignment: .leading, spacing: 10) { Text(title).font(.largeTitle.weight(.semibold)); Text(text).font(.title3).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true); HStack(spacing: 10) { actions }.padding(.top, 10) }.frame(maxWidth: 440, alignment: .leading)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).margins()
    }
}

func countdown(_ seconds: Double) -> String {
    let s = Int(seconds.rounded(.up)), h = s / 3600, m = s / 60 % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s % 60) : String(format: "%d:%02d", m, s % 60)
}
enum Clock {
    static func time(_ d: Date) -> String { d.formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()) }
    static func date(_ d: Date) -> String { d.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
}
enum Degrees {
    static let fahrenheit = Locale.current.measurementSystem == .us
    static func local(_ c: Double) -> Int { Int((fahrenheit ? c * 9 / 5 + 32 : c).rounded()) }
    static func text(_ c: Double) -> String { "\(local(c))°" }
    static func celsius(_ v: Double) -> Double { fahrenheit ? (v - 32) * 5 / 9 : v }
}
