import SwiftUI
import MediaPlayer

/// Two halves: the house on the left, this display on the right.
struct ControlPanel: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(MusicStore.self) private var music
    @Environment(GlassStore.self) private var glass
    @Environment(Nav.self) private var nav
    @State private var bright = Double(UIScreen.main.brightness)
    @State private var drag: CGFloat = 0
    var body: some View {
        let quick = home.devices.filter { !prefs.s.hidden.contains($0.id) && $0.kind != .thermostat }.prefix(6)
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                if !quick.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) { ForEach(Array(quick.enumerated()), id: \.element.id) { k, d in Tile(d: d, height: 78).modifier(Rise(k)) } }.frame(maxWidth: .infinity)
                }
                VStack(spacing: 8) {
                    song.modifier(Rise(1))
                    BarSlider(value: $bright, symbol: "sun.max.fill", label: "Brightness", fill: AnyShapeStyle(prefs.accent.gradient), height: 54).onChange(of: bright) { _, v in UIScreen.main.brightness = v }.modifier(Rise(2))
                    HStack(spacing: 12) { Image(systemName: "speaker.wave.2.fill").font(.title3); SystemVolume().frame(height: 34) }.padding(.horizontal, 16).frame(height: 54).background(.white.opacity(0.1), in: .rect(cornerRadius: 26)).modifier(Rise(3))
                    HStack(spacing: 4) {
                        key("moon.fill", "Quiet", prefs.s.quiet) { prefs.s.quiet.toggle(); Touch.shared.clicks = prefs.s.clicks && !prefs.s.quiet }
                        key("lightbulb.slash.fill", "Lights off", false) { home.allLights(false) }
                        key("rectangle.inset.filled", "Ambient", false) { withAnimation(.easeInOut(duration: 0.8)) { nav.panel = false; nav.app = nil; nav.page = .clock; nav.ambient = true } }
                        key("slider.horizontal.3", "Edit", false) { nav.show { $0.customize = true } }
                        key("gear", "Settings", false) { nav.open(.settings) }
                    }.modifier(Rise(4))
                }.frame(maxWidth: .infinity)
            }
            Capsule().fill(.white.opacity(0.5)).frame(width: 40, height: 5)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 9).glassEffect(.regular.tint(.black.opacity(0.42)), in: .rect(cornerRadius: 40))
        .offset(y: min(0, drag))
        .gesture(DragGesture().onChanged { drag = $0.translation.height }.onEnded { g in if g.translation.height < -50 { nav.back() }; withAnimation(.snappy) { drag = 0 } })
    }
    private var song: some View {
        let fromGlass = glass.now != nil
        return Press { nav.open(.music) } label: {
            HStack(spacing: 12) {
                Artwork(image: fromGlass ? nil : music.art, url: glass.now?.artURL, radius: 12).frame(width: 46)
                VStack(alignment: .leading, spacing: 1) { Text(glass.now?.title ?? music.title ?? "Music").font(.headline).lineLimit(1); Text(glass.now?.artist ?? music.artist ?? "Nothing playing").font(.subheadline).foregroundStyle(.white.opacity(0.78)).lineLimit(1) }
                Spacer(minLength: 0)
                if fromGlass || music.title != nil { RoundButton(symbol: !fromGlass && music.playing ? "pause.fill" : "play.fill", label: "Play or pause", size: 46) { fromGlass ? glass.play() : music.toggle() } }
            }.padding(9).background(.white.opacity(0.1), in: .rect(cornerRadius: 24))
        }
    }
    private func key(_ s: String, _ t: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Press(kind: on ? .off : .on, action: f) {
            VStack(spacing: 4) { Image(systemName: s).font(.headline).foregroundStyle(on ? .black : .white).frame(maxWidth: .infinity).frame(height: 46).background(on ? AnyShapeStyle(prefs.accent) : AnyShapeStyle(.white.opacity(0.14)), in: .rect(cornerRadius: 18)); Text(t).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) }
        }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct SystemVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView { let v = MPVolumeView(); v.tintColor = .white; return v }
    func updateUIView(_ v: MPVolumeView, context: Context) {}
}

/// The panel that slides in from the right for details and settings of one thing.
struct SheetFrame<C: View>: View {
    let title: String; var subtitle: String?
    @ViewBuilder var content: () -> C
    @Environment(Nav.self) private var nav
    @State private var drag: CGFloat = 0
    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 2) { Text(title).font(.title2.bold()); if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true) } }; Spacer(); RoundButton(symbol: "xmark", label: "Close", size: 44) { nav.closeSide() } }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 8)
            ScrollView { VStack(alignment: .leading, spacing: 13) { content() }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 22) }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
        }
        .glassEffect(.regular.tint(.black.opacity(0.42)), in: .rect(cornerRadius: 38)).clipShape(.rect(cornerRadius: 38))
        .offset(x: max(0, drag))
        .gesture(DragGesture(minimumDistance: 18).onChanged { if $0.translation.width > abs($0.translation.height) { drag = $0.translation.width } }.onEnded { g in if g.translation.width > 90 { nav.closeSide() }; withAnimation(.snappy) { drag = 0 } })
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
                    BarSlider(value: Binding(get: { d.isOn ? (home.devices.first { $0.id == id }?.level ?? 0) : 0 }, set: { home.send(.level($0), to: id) }), symbol: d.symbol, label: d.kind == .light ? "Brightness" : d.kind == .cover ? "Open" : "Speed", fill: AnyShapeStyle(d.tint.gradient), height: 84)
                }
                if d.warmth != nil {
                    BarSlider(value: Binding(get: { home.devices.first { $0.id == id }?.warmth ?? 0.5 }, set: { home.send(.warmth($0), to: id) }), symbol: "circle.lefthalf.filled", label: "Warm to cool", fill: AnyShapeStyle(LinearGradient(colors: [.orange, Color(red: 1, green: 0.93, blue: 0.8), Color(red: 0.75, green: 0.87, blue: 1)], startPoint: .leading, endPoint: .trailing)), knob: true)
                }
                WideButton(title: action(d), symbol: d.symbol, prominent: !d.isActive) { home.toggle(d, guest: prefs.isGuest) }
                if let m = d.maker { Text("Made by \(m)").font(.footnote).foregroundStyle(.secondary) }
            }
        } else { SheetFrame(title: "Device not found") { Text("It may have been removed.") } }
    }
    private func action(_ d: Device) -> String {
        switch d.kind { case .lock: d.isOn ? "Unlock" : "Lock"; case .cover: d.isOn ? "Close" : "Open"; case .vacuum: d.isOn ? "Send to dock" : "Start cleaning"; default: d.isOn ? "Turn off" : "Turn on" }
    }
    @ViewBuilder private func heat(_ d: Device) -> some View {
        if let t = d.target {
            let lo = 10.0, hi = 30.0
            Text(d.isOn ? Temp.text(t) : "Off").font(.system(size: 72, weight: .medium, design: .rounded)).contentTransition(.numericText()).frame(maxWidth: .infinity).animation(.snappy, value: t)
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
        SheetFrame(title: "Edit screens") {
            VStack(spacing: 2) { ForEach(order) { p in row(p) } }
            Text("Widgets").font(.headline)
            ForEach(0..<5, id: \.self) { i in
                HStack { Text(i == 0 ? "Large" : "Small \(i)"); Spacer(); Menu { ForEach(WidgetKind.allCases) { k in Button(k.title, systemImage: k.symbol) { Touch.shared.play(.on); prefs.s.widgets[i] = k } } } label: { Label(prefs.s.widgets[i].title, systemImage: prefs.s.widgets[i].symbol).font(.headline).padding(.horizontal, 14).frame(height: 44).background(.white.opacity(0.13), in: .capsule) } }
            }
            Text("Clock").font(.headline); Choice(items: ClockStyle.allCases.map { ($0, $0.title) }, value: $prefs.s.clock)
            Text("Background").font(.headline); Choice(items: Backdrop.allCases.map { ($0, $0.title) }, value: $prefs.s.backdrop)
            Text("Color").font(.headline); AccentPicker()
            if !home.devices.isEmpty {
                Text("Show in Controls").font(.headline)
                ForEach(home.devices) { d in
                    Toggle(isOn: Binding(get: { !prefs.s.hidden.contains(d.id) }, set: { on in Touch.shared.play(on ? .on : .off); if on { prefs.s.hidden.remove(d.id) } else { prefs.s.hidden.insert(d.id) } })) { VStack(alignment: .leading) { Text(d.name); Text(d.room).font(.subheadline).foregroundStyle(.secondary) } }
                }
            }
        }
    }
    /// Screens in use first, in their order, then the ones that are off.
    private var order: [Page] { prefs.s.pages + Page.allCases.filter { !prefs.s.pages.contains($0) } }
    private func row(_ p: Page) -> some View {
        let at = prefs.s.pages.firstIndex(of: p)
        return HStack(spacing: 6) {
            Image(systemName: p.symbol).frame(width: 30); Text(p.title).font(.headline); Spacer()
            if let at { Press(kind: .tick) { move(at, -1) } label: { Image(systemName: "chevron.up").frame(width: 40, height: 44).opacity(at == 0 ? 0.25 : 1) }.disabled(at == 0).accessibilityLabel("Move \(p.title) earlier"); Press(kind: .tick) { move(at, 1) } label: { Image(systemName: "chevron.down").frame(width: 40, height: 44).opacity(at == prefs.s.pages.count - 1 ? 0.25 : 1) }.disabled(at == prefs.s.pages.count - 1).accessibilityLabel("Move \(p.title) later") }
            if p != .clock { Toggle(p.title, isOn: Binding(get: { at != nil }, set: { on in Touch.shared.play(on ? .on : .off); withAnimation(.snappy) { if on { prefs.s.pages.append(p) } else { prefs.s.pages.removeAll { $0 == p } } } })).labelsHidden() } else { Text("Always on").font(.subheadline).foregroundStyle(.white.opacity(0.7)) }
        }.frame(minHeight: 48)
    }
    private func move(_ i: Int, _ n: Int) { let j = i + n; guard prefs.s.pages.indices.contains(j) else { return }; withAnimation(.snappy) { prefs.s.pages.swapAt(i, j) } }
}
struct PeopleSheet: View {
    @Environment(Prefs.self) private var prefs
    @Environment(Nav.self) private var nav
    @State private var name = ""
    var body: some View {
        SheetFrame(title: "Who’s here?", subtitle: "Guests can use lights, music and weather. They can’t open doors or see your day.") {
            ForEach(prefs.s.people) { p in row(p, p.id == prefs.s.current).contextMenu { Button("Remove", systemImage: "trash", role: .destructive) { prefs.s.people.removeAll { $0.id == p.id }; if prefs.s.current == p.id { prefs.s.current = nil } } } }
            row(nil, prefs.isGuest)
            if prefs.s.people.count < 6 { NameField(name: $name) }
        }
    }
    private func row(_ p: Person?, _ on: Bool) -> some View {
        Press { prefs.s.current = p?.id; nav.closeSide() } label: { HStack(spacing: 14) { Avatar(person: p, size: 44); Text(p?.name ?? "Guest").font(.title3.weight(.semibold)); Spacer(); if on { Image(systemName: "checkmark").font(.headline) } }.frame(minHeight: 56) }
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
