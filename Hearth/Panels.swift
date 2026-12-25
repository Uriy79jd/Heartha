import SwiftUI
import MediaPlayer

struct ControlPanel: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(MusicStore.self) private var music
    @Environment(Nav.self) private var nav
    @State private var bright = Double(UIScreen.main.brightness)
    @State private var drag: CGFloat = 0
    var body: some View {
        @Bindable var prefs = prefs
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                key("moon.fill", "Quiet", prefs.s.quiet) { prefs.s.quiet.toggle(); Touch.shared.clicks = prefs.s.clicks && !prefs.s.quiet }
                key("lightbulb.slash.fill", "Lights off", false) { home.allLights(false) }
                key("rectangle.on.rectangle", "Ambient", false) { withAnimation(.easeInOut(duration: 0.8)) { nav.panel = false; nav.app = nil; nav.page = .clock; nav.ambient = true } }
                key("cup.and.saucer.fill", "Stay on", prefs.s.awake) { prefs.s.awake.toggle(); UIApplication.shared.isIdleTimerDisabled = prefs.s.awake }
            }
            BarSlider(value: $bright, symbol: "sun.max.fill", label: "Brightness", fill: AnyShapeStyle(.white.opacity(0.9)), height: 70).onChange(of: bright) { _, v in UIScreen.main.brightness = v }
            HStack(spacing: 12) { Image(systemName: "speaker.wave.2.fill").font(.title3); SystemVolume().frame(height: 34) }.padding(.horizontal, 16).frame(height: 62).background(.white.opacity(0.1), in: .rect(cornerRadius: 24))
            if let t = music.title {
                HStack(spacing: 12) {
                    art; VStack(alignment: .leading) { Text(t).font(.headline).lineLimit(1); Text(music.artist ?? "").font(.subheadline).foregroundStyle(.white.opacity(0.75)).lineLimit(1) }
                    Spacer(minLength: 0); RoundButton(symbol: music.playing ? "pause.fill" : "play.fill", label: "Play or pause", size: 48) { music.toggle() }
                }.padding(12).background(.white.opacity(0.1), in: .rect(cornerRadius: 24))
            }
            HStack(spacing: 10) { WideButton(title: "People") { nav.panel = false; nav.people = true }; WideButton(title: "Settings") { nav.open(.settings) } }
            Capsule().fill(.white.opacity(0.5)).frame(width: 40, height: 5)
        }
        .padding(18).glassEffect(.regular.tint(.black.opacity(0.35)), in: .rect(cornerRadius: 40))
        .offset(y: min(0, drag))
        .gesture(DragGesture().onChanged { drag = $0.translation.height }.onEnded { g in if g.translation.height < -50 { nav.back() }; withAnimation(.snappy) { drag = 0 } })
    }
    private var art: some View { Group { if let a = music.art { Image(uiImage: a).resizable() } else { Image(systemName: "music.note").frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.15)) } }.frame(width: 50, height: 50).clipShape(.rect(cornerRadius: 12)) }
    private func key(_ s: String, _ t: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Press(kind: on ? .off : .on, action: f) {
            VStack(spacing: 7) { Image(systemName: s).font(.title3.weight(.semibold)).foregroundStyle(on ? .black : .white).frame(width: 60, height: 60).background(on ? AnyShapeStyle(prefs.accent) : AnyShapeStyle(.white.opacity(0.14)), in: .circle); Text(t).font(.caption.weight(.semibold)).lineLimit(1) }.frame(maxWidth: .infinity)
        }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct SystemVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView { let v = MPVolumeView(); v.tintColor = .white; return v }
    func updateUIView(_ v: MPVolumeView, context: Context) {}
}

struct SheetFrame<C: View>: View {
    let title: String; var subtitle: String?
    @ViewBuilder var content: () -> C
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) { VStack(alignment: .leading, spacing: 2) { Text(title).font(.title.bold()); if let subtitle { Text(subtitle).foregroundStyle(.secondary) } }; Spacer(); RoundButton(symbol: "xmark", label: "Close", size: 44) { dismiss() } }
                content()
            }.padding(24)
        }.scrollBounceBehavior(.basedOnSize).presentationDragIndicator(.visible).presentationCornerRadius(40).preferredColorScheme(.dark)
    }
}

struct DeviceSheet: View {
    let id: String
    @Environment(HomeStore.self) private var home
    @Environment(Prefs.self) private var prefs
    var body: some View {
        if let d = home.devices.first(where: { $0.id == id }) {
            SheetFrame(title: d.name, subtitle: [d.room, d.status].joined(separator: ", ")) {
                if d.kind == .thermostat { heat(d) }
                else if d.level != nil {
                    BarSlider(value: Binding(get: { d.isOn ? (home.devices.first { $0.id == id }?.level ?? 0) : 0 }, set: { home.send(.level($0), to: id) }), symbol: d.symbol, label: d.kind == .light ? "Brightness" : d.kind == .cover ? "Open" : "Speed", fill: AnyShapeStyle(d.tint.gradient), height: 104)
                }
                if d.warmth != nil {
                    BarSlider(value: Binding(get: { home.devices.first { $0.id == id }?.warmth ?? 0.5 }, set: { home.send(.warmth($0), to: id) }), symbol: "circle.lefthalf.filled", label: "Warm to cool", fill: AnyShapeStyle(LinearGradient(colors: [.orange, Color(red: 1, green: 0.93, blue: 0.8), Color(red: 0.75, green: 0.87, blue: 1)], startPoint: .leading, endPoint: .trailing)), knob: true)
                }
                WideButton(title: action(d), symbol: d.symbol, prominent: !d.isActive) { home.toggle(d, guest: prefs.isGuest) }
                if let m = d.maker { Text("Made by \(m)").font(.footnote).foregroundStyle(.secondary) }
            }.presentationDetents([.medium, .large])
        } else { SheetFrame(title: "Device not found") { Text("It may have been removed.") } }
    }
    private func action(_ d: Device) -> String {
        switch d.kind { case .lock: d.isOn ? "Unlock" : "Lock"; case .cover: d.isOn ? "Close" : "Open"; case .vacuum: d.isOn ? "Send to dock" : "Start cleaning"; default: d.isOn ? "Turn off" : "Turn on" }
    }
    @ViewBuilder private func heat(_ d: Device) -> some View {
        if let t = d.target {
            let lo = 10.0, hi = 30.0
            Text(d.isOn ? Temp.text(t) : "Off").font(.system(size: 92, weight: .medium, design: .rounded)).contentTransition(.numericText()).frame(maxWidth: .infinity).animation(.snappy, value: t)
            BarSlider(value: Binding(get: { min(1, max(0, ((home.devices.first { $0.id == id }?.target ?? t) - lo) / (hi - lo))) }, set: { home.send(.target(lo + $0 * (hi - lo)), to: id) }), symbol: "thermometer.medium", label: "\(Temp.text(lo)) to \(Temp.text(hi))", fill: AnyShapeStyle(LinearGradient(colors: [.cyan, .orange, .red], startPoint: .leading, endPoint: .trailing)), steps: Temp.isF ? 36 : 40)
        }
    }
}

struct Choice<T: Hashable>: View {
    let items: [(T, String)]; @Binding var value: T
    var body: some View {
        ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(items, id: \.0) { i in
            Press { withAnimation(.snappy) { value = i.0 } } label: { Text(i.1).font(.headline).foregroundStyle(value == i.0 ? .black : .white).padding(.horizontal, 18).frame(height: 46).background(value == i.0 ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.13)), in: .capsule) }.accessibilityAddTraits(value == i.0 ? .isSelected : [])
        } } }.scrollIndicators(.hidden).clipShape(.capsule)
    }
}
struct AccentPicker: View {
    @Environment(Prefs.self) private var prefs
    static let hues = [0.11, 0.03, 0.93, 0.76, 0.58, 0.48, 0.36]
    var body: some View {
        HStack(spacing: 0) { ForEach(Self.hues, id: \.self) { h in
            Press { withAnimation(.snappy) { prefs.s.accentHue = h } } label: { Circle().fill(Color(hue: h, saturation: 0.62, brightness: 1)).frame(maxWidth: 36, maxHeight: 36).padding(4).overlay { Circle().stroke(.white, lineWidth: prefs.s.accentHue == h ? 3 : 0) }.frame(maxWidth: .infinity, minHeight: 46) }.accessibilityLabel("Color \(Int(h * 100))")
        } }
    }
}
struct CustomizeSheet: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    var body: some View {
        @Bindable var prefs = prefs
        SheetFrame(title: "Customize") {
            Text("Clock").font(.headline); Choice(items: ClockStyle.allCases.map { ($0, $0.title) }, value: $prefs.s.clock)
            Text("Background").font(.headline); Choice(items: Backdrop.allCases.map { ($0, $0.title) }, value: $prefs.s.backdrop)
            Text("Color").font(.headline); AccentPicker()
            if !home.devices.isEmpty {
                Text("Show in Controls").font(.headline)
                ForEach(home.devices) { d in
                    Toggle(isOn: Binding(get: { !prefs.s.hidden.contains(d.id) }, set: { on in Touch.shared.play(on ? .on : .off); if on { prefs.s.hidden.remove(d.id) } else { prefs.s.hidden.insert(d.id) } })) { VStack(alignment: .leading) { Text(d.name); Text(d.room).font(.subheadline).foregroundStyle(.secondary) } }
                }
            }
        }.presentationDetents([.medium, .large]).presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }
}
struct PeopleSheet: View {
    @Environment(Prefs.self) private var prefs
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    var body: some View {
        SheetFrame(title: "Who’s here?", subtitle: "Guests can use lights, music and weather. They can’t open doors or see your day.") {
            ForEach(prefs.s.people) { p in row(p, p.id == prefs.s.current).contextMenu { Button("Remove", systemImage: "trash", role: .destructive) { prefs.s.people.removeAll { $0.id == p.id }; if prefs.s.current == p.id { prefs.s.current = nil } } } }
            row(nil, prefs.isGuest)
            if prefs.s.people.count < 6 { NameField(name: $name) }
        }.presentationDetents([.medium, .large])
    }
    private func row(_ p: Person?, _ on: Bool) -> some View {
        Press { prefs.s.current = p?.id; dismiss() } label: { HStack(spacing: 14) { Avatar(person: p, size: 44); Text(p?.name ?? "Guest").font(.title3.weight(.semibold)); Spacer(); if on { Image(systemName: "checkmark").font(.headline) } }.frame(minHeight: 56) }
    }
}
struct NameField: View {
    @Binding var name: String
    @Environment(Prefs.self) private var prefs
    var body: some View {
        HStack { TextField("Add a name", text: $name, prompt: hint("Add a name")).textContentType(.givenName).submitLabel(.done).onSubmit(add); Press(kind: .on, action: add) { Image(systemName: "plus.circle.fill").font(.title).frame(width: 44, height: 44) }.accessibilityLabel("Add person") }
            .padding(.leading, 18).padding(.trailing, 6).frame(height: 56).background(.white.opacity(0.13), in: .capsule)
    }
    private func add() {
        let n = name.trimmingCharacters(in: .whitespaces); guard !n.isEmpty, prefs.s.people.count < 6 else { return }
        let p = Person(name: String(n.prefix(20)), hue: AccentPicker.hues[prefs.s.people.count % AccentPicker.hues.count])
        withAnimation(.snappy) { prefs.s.people.append(p) }; if prefs.s.current == nil { prefs.s.current = p.id }; name = ""
    }
}
