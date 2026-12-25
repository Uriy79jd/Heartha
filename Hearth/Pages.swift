import SwiftUI
import PhotosUI

/// Keeps content clear of the camera, the rounded corners and the bottom swipe area.
struct FacePad: ViewModifier {
    @Environment(\.insets) private var i
    func body(content: Content) -> some View { content.padding(.leading, max(22, i.leading)).padding(.trailing, max(22, i.trailing)).padding(.bottom, max(20, i.bottom) + 4) }
}
extension View { func facePad() -> some View { modifier(FacePad()) } }

struct PageScroll<C: View>: View {
    @ViewBuilder var content: () -> C
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) { content() }.frame(maxWidth: 1200, alignment: .leading).frame(maxWidth: .infinity).padding(.top, 8).facePad() }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
    }
}

// MARK: Clock

struct ClockPage: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(WeatherStore.self) private var weather
    @Environment(DayStore.self) private var day
    @Environment(Nav.self) private var nav
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 30) {
                TimelineView(.periodic(from: .now, by: 1)) { t in face(t.date, nav.ambient ? min(g.size.width, g.size.height * 2.1) : min(g.size.width * 0.58, g.size.height * 1.5), g.size.height) }.frame(maxWidth: .infinity)
                if !nav.ambient { glance.frame(width: min(330, g.size.width * 0.37)).transition(.move(edge: .trailing).combined(with: .opacity)) }
            }.frame(width: g.size.width, height: g.size.height)
        }
        .facePad().contentShape(.rect)
        .onLongPressGesture(minimumDuration: 0.5) { Touch.shared.play(.hold); nav.show { $0.customize = true } }
        .accessibilityAction(named: "Edit screens") { nav.show { $0.customize = true } }
    }
    @ViewBuilder private func face(_ d: Date, _ w: CGFloat, _ h: CGFloat) -> some View {
        if prefs.s.clock == .hands { Hands(date: d, accent: prefs.accent).frame(width: min(w, h), height: min(w, h)) } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(d.formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()))
                    .font(.system(size: min(w * (prefs.s.clock == .wide ? 0.34 : 0.42), h * 0.78), weight: prefs.s.clock == .serif ? .medium : .semibold, design: prefs.s.clock == .serif ? .serif : prefs.s.clock == .rounded ? .rounded : .default))
                    .fontWidth(prefs.s.clock == .wide ? .expanded : .standard).monospacedDigit().kerning(-w * 0.012)
                    .foregroundStyle(LinearGradient(colors: [.white, prefs.accent.mix(with: .white, by: 0.45)], startPoint: .top, endPoint: .bottom)).shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .lineLimit(1).minimumScaleFactor(0.4).contentTransition(.numericText())
                Text(d.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.title2.weight(.semibold)).padding(.leading, 6)
            }
        }
    }
    private var glance: some View {
        VStack(spacing: 10) {
            if let e = day.events.first(where: { !$0.allDay }), !prefs.isGuest { Press { nav.go(.today) } label: { line("calendar", e.title, e.start.formatted(.relative(presentation: .named))) } }
            if let w = weather.now { Press { nav.go(.weather) } label: { line(Forecast.symbol(w.code, w.day), "\(Temp.text(w.c)) \(Forecast.text(w.code))", w.days.first.map { "High \(Temp.text($0.hi)), low \(Temp.text($0.lo))" } ?? weather.place) } }
            Press { nav.go(.home) } label: { line("house.fill", prefs.s.homeName, home.summary) }
        }
    }
    private func line(_ s: String, _ t: String, _ u: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: s).symbolRenderingMode(.multicolor).font(.title2).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline).lineLimit(1); Text(u).font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(1) }
            Spacer(minLength: 0)
        }.padding(.horizontal, 16).frame(minHeight: 72).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 26))
    }
}
struct Hands: View {
    let date: Date, accent: Color
    var body: some View {
        Canvas { x, s in
            let r = min(s.width, s.height) / 2, c = CGPoint(x: s.width / 2, y: s.height / 2)
            func ray(_ deg: Double, _ a: Double, _ b: Double) -> Path { let t = (deg - 90) * .pi / 180; var p = Path(); p.move(to: .init(x: c.x + cos(t) * r * a, y: c.y + sin(t) * r * a)); p.addLine(to: .init(x: c.x + cos(t) * r * b, y: c.y + sin(t) * r * b)); return p }
            for i in 0..<60 { x.stroke(ray(Double(i) * 6, i % 5 == 0 ? 0.86 : 0.93, 0.98), with: .color(.white.opacity(i % 5 == 0 ? 1 : 0.4)), style: .init(lineWidth: i % 5 == 0 ? r * 0.028 : r * 0.012, lineCap: .round)) }
            let k = Calendar.current.dateComponents([.hour, .minute, .second], from: date), m = Double(k.minute ?? 0), h = Double((k.hour ?? 0) % 12) + m / 60, sec = Double(k.second ?? 0)
            x.stroke(ray(h * 30, 0, 0.5), with: .color(.white), style: .init(lineWidth: r * 0.075, lineCap: .round))
            x.stroke(ray(m * 6 + sec / 10, 0, 0.76), with: .color(.white), style: .init(lineWidth: r * 0.05, lineCap: .round))
            x.stroke(ray(sec * 6, -0.14, 0.84), with: .color(accent), style: .init(lineWidth: r * 0.016, lineCap: .round))
            x.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.05, y: c.y - r * 0.05, width: r * 0.1, height: r * 0.1)), with: .color(accent))
        }.accessibilityLabel(date.formatted(date: .omitted, time: .shortened))
    }
}

// MARK: Controls

/// The whole house on one wall: heating large on the left, everything else beside it, scenes last.
struct HomePage: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(Nav.self) private var nav
    var body: some View {
        let shown = home.devices.filter { !prefs.s.hidden.contains($0.id) }
        let heat = shown.first { $0.kind == .thermostat }
        Group {
            if shown.isEmpty { empty } else {
                GeometryReader { g in
                    let rowH = max(92, min(130, (g.size.height - 20) / 3))
                    HStack(alignment: .top, spacing: 10) {
                        if let heat { HeatTile(d: heat).frame(width: min(300, max(190, g.size.width * 0.27))) }
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 10)], spacing: 10) {
                                ForEach(Array(shown.filter { $0.id != heat?.id }.enumerated()), id: \.element.id) { k, d in Tile(d: d, height: rowH).modifier(Rise(k)) }
                                ForEach(home.scenes) { s in
                                    Press(kind: .on) { home.run(s) } label: {
                                        HStack(spacing: 12) { Image(systemName: s.symbol).font(.system(size: 21, weight: .semibold)).frame(width: 42, height: 42).background(.white.opacity(0.14), in: .circle); VStack(alignment: .leading, spacing: 1) { Text(s.name).font(.headline).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading); Text("Scene").font(.subheadline).opacity(0.75) }; Spacer(minLength: 0) }
                                            .padding(.horizontal, 14).frame(height: rowH).glassEffect(.regular.tint(prefs.accent.opacity(0.16)).interactive(), in: .rect(cornerRadius: 26))
                                    }
                                }
                            }
                        }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).clipShape(.rect(cornerRadius: 26))
                    }
                }.facePad()
            }
        }
    }
    private var empty: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 14) {
                Text("Connect your home").font(.title.bold())
                Text("Add Apple Home, or Home Assistant for your Xiaomi devices, and they’ll fill this screen.").foregroundStyle(.white.opacity(0.85))
                WideButton(title: "Connect", symbol: "link", prominent: true) { nav.open(.settings) }.frame(maxWidth: 320)
            }.card()
        }
    }
}

struct Tile: View {
    let d: Device; var height: CGFloat = 98
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(Nav.self) private var nav
    var body: some View {
        let on = d.isActive && d.reachable
        let fill = d.kind == .light ? prefs.accent : d.tint.mix(with: .white, by: 0.3)
        HStack(spacing: 12) {
            Image(systemName: d.symbol).font(.system(size: 21, weight: .semibold)).frame(width: 42, height: 42)
                .background(on ? AnyShapeStyle(.white.opacity(0.5)) : AnyShapeStyle(.white.opacity(0.12)), in: .circle)
                .contentTransition(.symbolEffect(.replace)).symbolEffect(.rotate, options: .repeating, isActive: d.kind == .fan && d.isOn)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.name).font(.headline).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
                Text(d.status).font(.subheadline.weight(.medium)).opacity(0.8).lineLimit(1).contentTransition(.numericText())
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(on ? .black : .white).padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: height)
        .background { if on { RoundedRectangle(cornerRadius: 26, style: .continuous).fill(fill.gradient) } }
        .overlay(alignment: .bottomLeading) { if on, let l = d.level, d.kind != .cover { GeometryReader { g in let w = max(8, (g.size.width - 32) * l); Capsule().fill(.black.opacity(0.4)).frame(width: w, height: 4).position(x: 16 + w / 2, y: g.size.height - 8) } } }
        .glassEffect(on ? .identity : .regular.interactive(), in: .rect(cornerRadius: 26))
        .contentShape(.rect(cornerRadius: 26)).opacity(d.reachable ? 1 : 0.55)
        .modifier(Hold(tap: { d.kind == .thermostat ? open() : home.toggle(d, guest: prefs.isGuest) }, hold: open))
        .animation(.spring(duration: 0.35, bounce: 0.25), value: d.isOn)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(d.name), \(d.room)").accessibilityValue(d.status).accessibilityAddTraits(.isButton)
        .accessibilityAction { home.toggle(d, guest: prefs.isGuest) }.accessibilityAction(named: "Details", open)
    }
    private func open() { nav.show { $0.device = d.id } }
}
struct HeatTile: View {
    let d: Device
    @Environment(HomeStore.self) private var home
    @Environment(Nav.self) private var nav
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(d.name, systemImage: d.symbol).font(.headline).lineLimit(1)
            Text(d.status).font(.subheadline).foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 0)
            Text(d.isOn ? (d.target ?? d.current).map(Temp.text) ?? "Auto" : "Off").font(.system(size: 88, weight: .medium, design: .rounded)).kerning(-3).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
            Spacer(minLength: 0)
            if d.target != nil { HStack(spacing: 10) { arrow("minus", "Cooler", -1); arrow("plus", "Warmer", 1) } }
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(LinearGradient(colors: d.isOn ? [Color(red: 0.98, green: 0.5, blue: 0.22), Color(red: 0.78, green: 0.2, blue: 0.24)] : [.white.opacity(0.08), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 32, style: .continuous))
        .contentShape(.rect(cornerRadius: 32)).modifier(Hold(tap: open, hold: open)).animation(.snappy, value: d.target)
    }
    private func open() { Touch.shared.play(.tap); nav.show { $0.device = d.id } }
    private func arrow(_ s: String, _ l: String, _ n: Double) -> some View {
        Press { home.nudge(d, n) } label: { Image(systemName: s).font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 50).background(.black.opacity(0.22), in: .capsule) }.accessibilityLabel(l)
    }
}
/// Tap and hold on one view, without blocking the scroll behind it.
struct Hold: ViewModifier {
    let tap: () -> Void, hold: () -> Void
    @State private var down = false
    func body(content: Content) -> some View {
        content.scaleEffect(down ? 0.955 : 1).animation(.spring(duration: 0.25, bounce: 0.45), value: down)
            .onTapGesture(perform: tap)
            .onLongPressGesture(minimumDuration: 0.42, maximumDistance: 12) { Touch.shared.play(.hold); hold() } onPressingChanged: { down = $0 }
    }
}
struct CameraTile: View {
    let cam: HomeCamera; var live = false
    @Environment(HomeStore.self) private var home
    @State private var img: UIImage?
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black.opacity(0.5)
            if cam.id.hasPrefix("apple|"), let p = (home.backend("apple") as? HomeKitBackend)?.cameraProfiles[String(cam.id.dropFirst(6))] { HomeKitCameraView(profile: p, live: live) }
            else if let img { Color.clear.overlay { Image(uiImage: img).resizable().scaledToFill() } } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            Text(cam.name).font(.headline).padding(14).shadow(radius: 4)
        }
        .aspectRatio(16 / 9, contentMode: .fit).clipShape(.rect(cornerRadius: 28))
        .task {
            guard cam.id.hasPrefix("ha|") else { return }
            while !Task.isCancelled {
                if let d = await (home.backend("ha") as? HomeAssistantBackend)?.snapshot(String(cam.id.dropFirst(3))) { img = UIImage(data: d) }
                try? await Task.sleep(for: .seconds(live ? 1 : 10))
            }
        }
    }
}

// MARK: Widgets

/// Five widgets: one large, four small. Hold any of them to change it.
struct WidgetsPage: View {
    @Environment(Prefs.self) private var prefs
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 10) {
                slot(0, true).frame(width: g.size.width * 0.38)
                VStack(spacing: 10) { HStack(spacing: 10) { slot(1); slot(2) }; HStack(spacing: 10) { slot(3); slot(4) } }
            }
        }.facePad()
    }
    @ViewBuilder private func slot(_ i: Int, _ big: Bool = false) -> some View {
        if prefs.s.widgets.indices.contains(i) {
            WidgetCard(kind: prefs.s.widgets[i], big: big).contextMenu { ForEach(WidgetKind.allCases) { k in Button(k.title, systemImage: k.symbol) { Touch.shared.play(.on); withAnimation(.snappy) { prefs.s.widgets[i] = k } } } }
        }
    }
}
struct WidgetCard: View {
    let kind: WidgetKind; var big = false
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(WeatherStore.self) private var weather
    @Environment(DayStore.self) private var day
    @Environment(MusicStore.self) private var music
    @Environment(GlassStore.self) private var glass
    @Environment(NotesStore.self) private var notes
    @Environment(TimerStore.self) private var timers
    @Environment(PhotoStore.self) private var photos
    @Environment(Nav.self) private var nav
    private var huge: CGFloat { big ? 76 : 44 }
    var body: some View {
        Press { tap() } label: { ZStack(alignment: .leading) { Color.clear; content }.padding(kind == .photo ? 0 : 18).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 30)).clipShape(.rect(cornerRadius: 30)) }
    }
    private func tap() {
        switch kind {
        case .clock: nav.go(.clock)
        case .weather: nav.go(.weather)
        case .lights, .heating: nav.go(.home)
        case .next: nav.go(.today)
        case .reminders: nav.open(.reminders)
        case .notes: nav.open(.notes)
        case .music: nav.open(.music)
        case .timer: nav.open(.timers)
        case .scene: if let s = home.scenes.first { home.run(s) }
        case .photo: withAnimation { photos.next() }
        }
    }
    @ViewBuilder private var content: some View {
        switch kind {
        case .clock: TimelineView(.periodic(from: .now, by: 1)) { t in text(t.date.formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()), t.date.formatted(.dateTime.weekday(big ? .wide : .abbreviated).month(big ? .wide : .abbreviated).day()), nil) }
        case .weather: if let w = weather.now { text(Temp.text(w.c), Forecast.text(w.code), Forecast.symbol(w.code, w.day)) } else { text("--°", "Set a location", "cloud.fill") }
        case .lights: text("\(home.lightsOn)", home.lightsOn == 1 ? "light on" : "lights on", "lightbulb.fill")
        case .heating: if let h = home.devices.first(where: { $0.kind == .thermostat }) { text(h.isOn ? (h.target ?? h.current).map(Temp.text) ?? "Auto" : "Off", h.name, "thermometer.medium") } else { text("--°", "No thermostat", "thermometer.medium") }
        case .next: if prefs.isGuest { words("Hidden", "Guest view", "calendar") } else if let e = day.events.first { words(e.title, e.allDay ? "All day" : e.start.formatted(.relative(presentation: .named)), "calendar") } else { words("Nothing soon", "Calendar", "calendar") }
        case .reminders: if prefs.isGuest { words("Hidden", "Guest view", "checklist") } else if day.todos.isEmpty { words("All clear", "Reminders", "checklist") } else { VStack(alignment: .leading, spacing: 5) { ForEach(day.todos.prefix(big ? 6 : 3)) { Label($0.title, systemImage: "circle").font(.headline).lineLimit(1) } } }
        case .notes: if prefs.isGuest { words("Hidden", "Guest view", "note.text") } else if let n = notes.sorted.first { words(n.name, n.preview, "note.text") } else { words("No notes", "Tap to write one", "note.text") }
        case .music: words(glass.now?.title ?? music.title ?? "Nothing playing", glass.now?.artist ?? music.artist ?? "Music", "music.note")
        case .timer: if let t = timers.soonest { TimelineView(.periodic(from: .now, by: 0.5)) { x in text(clock(t.left(x.date)), t.name, "timer") } } else { words("No timers", "Tap to set one", "timer") }
        case .scene: words(home.scenes.first?.name ?? "No scenes", "Tap to run", "sparkles")
        case .photo: if let i = photos.image, !prefs.isGuest { Color.clear.overlay { Image(uiImage: i).resizable().scaledToFill() }.clipped() } else { words("Add photos", "On the Photos screen", "photo.fill").padding(18) }
        }
    }
    private func text(_ a: String, _ b: String, _ s: String?) -> some View {
        VStack(alignment: .leading, spacing: big ? 4 : 0) {
            if let s { Image(systemName: s).symbolRenderingMode(.multicolor).font(big ? .largeTitle : .title3) }
            Text(a).font(.system(size: huge, weight: .semibold, design: .rounded)).kerning(-1).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
            Text(b).font(big ? .title3.weight(.medium) : .subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.82)).lineLimit(1)
        }
    }
    private func words(_ a: String, _ b: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: s).font(big ? .largeTitle : .title3).foregroundStyle(prefs.accent)
            Text(a).font(big ? .title.bold() : .title3.bold()).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.8)
            Text(b).font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.82)).lineLimit(1)
        }
    }
}

struct CamerasPage: View {
    @Environment(HomeStore.self) private var home
    @Environment(Nav.self) private var nav
    var body: some View {
        PageScroll {
            if home.cameras.isEmpty { VStack(alignment: .leading, spacing: 10) { Text("No cameras yet").font(.title.bold()); Text("Cameras from Apple Home and Home Assistant fill this screen, up to nine at once.").foregroundStyle(.white.opacity(0.85)); WideButton(title: "Connect", symbol: "link") { nav.open(.settings) }.frame(maxWidth: 320) }.card() }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: home.cameras.count > 4 ? 190 : 260), spacing: 10)], spacing: 10) { ForEach(home.cameras.prefix(9)) { c in Press { nav.open(.cameras) } label: { CameraTile(cam: c) } } }
        }
    }
}

// MARK: Weather

struct WeatherPage: View {
    @Environment(WeatherStore.self) private var store
    @Environment(Nav.self) private var nav
    var body: some View {
        if let w = store.now {
            GeometryReader { g in
                HStack(alignment: .top, spacing: 26) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(store.place).font(.title2.weight(.semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(Temp.text(w.c)).font(.system(size: min(170, g.size.height * 0.46), weight: .light)).kerning(-6).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                        Text(Forecast.text(w.code)).font(.title2.weight(.semibold))
                        if let d = w.days.first { Text("High \(Temp.text(d.hi)), low \(Temp.text(d.lo))").font(.headline).foregroundStyle(.white.opacity(0.9)) }
                        Spacer(minLength: 0)
                        Link("Data by Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!).font(.footnote).foregroundStyle(.white.opacity(0.75))
                    }.frame(width: max(200, g.size.width * 0.32), alignment: .leading).frame(maxHeight: .infinity)
                    ScrollView { VStack(spacing: 10) { hours(w); facts(w); days(w) } }.scrollIndicators(.hidden).clipShape(.rect(cornerRadius: 28))
                }
            }.facePad()
        } else {
            PageScroll {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Weather").font(.title.bold()); Text(store.problem ?? "Loading the forecast…").font(.title3)
                    if store.problem != nil { HStack(spacing: 10) { WideButton(title: "Use my location", symbol: "location.fill", prominent: true) { store.useLocation() }; WideButton(title: "Choose a city", symbol: "building.2") { nav.open(.settings) } } }
                }.card()
            }
        }
    }
    private func hours(_ w: Forecast) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 22) { ForEach(Array(w.hours.enumerated()), id: \.element.id) { i, h in
                VStack(spacing: 7) {
                    Text(i == 0 ? "Now" : hour(h.id, w.zone)).font(.subheadline.weight(.semibold))
                    Image(systemName: Forecast.symbol(h.code, h.day)).symbolRenderingMode(.multicolor).font(.title3).frame(height: 26)
                    Text(h.rain >= 20 ? "\(h.rain)%" : " ").font(.caption.bold()).foregroundStyle(.cyan)
                    Text(Temp.text(h.c)).font(.title3.weight(.semibold))
                }
            } }.padding(16)
        }.scrollIndicators(.hidden).glassEffect(.regular, in: .rect(cornerRadius: 28)).clipShape(.rect(cornerRadius: 28))
    }
    private func hour(_ d: Date, _ z: TimeZone) -> String { var f = Date.FormatStyle().hour(); f.timeZone = z; return d.formatted(f) }
    private func time(_ d: Date, _ z: TimeZone) -> String { var f = Date.FormatStyle().hour().minute(); f.timeZone = z; return d.formatted(f) }
    private func name(_ d: Date, _ z: TimeZone) -> String { var f = Date.FormatStyle().weekday(.abbreviated); f.timeZone = z; return d.formatted(f) }
    private func days(_ w: Forecast) -> some View {
        let lo = w.days.map(\.lo).min() ?? 0, hi = w.days.map(\.hi).max() ?? 1, span = max(1, hi - lo)
        return VStack(spacing: 0) {
            ForEach(Array(w.days.enumerated()), id: \.element.id) { i, d in
                if i > 0 { Divider().overlay(.white.opacity(0.2)) }
                HStack(spacing: 12) {
                    Text(i == 0 ? "Today" : name(d.id, w.zone)).font(.headline).frame(width: 58, alignment: .leading)
                    Image(systemName: Forecast.symbol(d.code, true)).symbolRenderingMode(.multicolor).frame(width: 30)
                    Text(Temp.text(d.lo)).foregroundStyle(.white.opacity(0.75)).frame(width: 38, alignment: .trailing)
                    GeometryReader { g in
                        let a = (d.lo - lo) / span * g.size.width, b = (d.hi - lo) / span * g.size.width
                        ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.18)); LinearGradient(colors: [.blue, .cyan, .green, .yellow, .orange], startPoint: .leading, endPoint: .trailing).mask(alignment: .leading) { Capsule().frame(width: max(6, b - a)).offset(x: a) } }
                    }.frame(height: 6)
                    Text(Temp.text(d.hi)).frame(width: 38, alignment: .trailing)
                }.font(.headline).monospacedDigit().frame(height: 46)
            }
        }.padding(.horizontal, 18).padding(.vertical, 6).glassEffect(.regular, in: .rect(cornerRadius: 28))
    }
    private func facts(_ w: Forecast) -> some View {
        var a: [(String, String, String)] = [("thermometer.medium", "Feels like", Temp.text(w.feels)), ("wind", "Wind", w.windText), ("humidity.fill", "Humidity", "\(w.humidity)%")]
        if let q = w.aqi { a.append(("aqi.medium", "Air quality", "\(q)")) }
        if let d = w.days.first { a += [("sunrise.fill", "Sunrise", time(d.rise, w.zone)), ("sunset.fill", "Sunset", time(d.set, w.zone))] }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 10)], spacing: 10) {
            ForEach(a, id: \.1) { f in VStack(alignment: .leading, spacing: 8) { Label(f.1, systemImage: f.0).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8)); Text(f.2).font(.system(size: 26, weight: .medium, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6) }.card() }
        }
    }
}

// MARK: Today

struct TodayPage: View {
    @Environment(Prefs.self) private var prefs
    @Environment(DayStore.self) private var day
    @Environment(Nav.self) private var nav
    @State private var picked = Calendar.current.startOfDay(for: .now)
    private let cal = Calendar.current
    private var week: [Date] { let a = cal.dateInterval(of: .weekOfYear, for: picked)?.start ?? picked; return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: a) } }
    private var greeting: String { switch cal.component(.hour, from: .now) { case 5..<12: "Good morning"; case 12..<18: "Good afternoon"; default: "Good evening" } }
    var body: some View {
        if prefs.isGuest {
            PageScroll { VStack(alignment: .leading, spacing: 14) { Text("Guest view").font(.title.bold()); Text("Calendar, reminders and photos stay hidden.").foregroundStyle(.white.opacity(0.85)); WideButton(title: "Choose a person", symbol: "person.fill") { nav.show { $0.people = true } }.frame(maxWidth: 320) }.card() }
        } else if !day.calendarOK && !day.remindersOK {
            PageScroll { VStack(alignment: .leading, spacing: 14) { Text("\(greeting), \(prefs.person?.name ?? "")").font(.title.bold()); Text("Connect Calendar and Reminders to see your day here.").foregroundStyle(.white.opacity(0.85)); WideButton(title: "Connect", symbol: "calendar", prominent: true) { Task { await day.connect() } }.frame(maxWidth: 320) }.card() }
        } else {
            HStack(alignment: .top, spacing: 22) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack { Text(picked.formatted(.dateTime.month(.wide).year())).font(.title.bold()); Spacer(); RoundButton(symbol: "chevron.left", label: "Previous week", size: 44) { move(-7) }; RoundButton(symbol: "chevron.right", label: "Next week", size: 44) { move(7) } }
                    HStack(spacing: 0) { ForEach(week, id: \.self) { d in dayKey(d) } }
                    ScrollView { VStack(alignment: .leading, spacing: 4) { ReminderList(limit: 8) } }.scrollIndicators(.hidden)
                }.frame(maxWidth: .infinity)
                ScrollView {
                    VStack(spacing: 10) {
                        let list = day.all.filter { $0.start < cal.date(byAdding: .day, value: 1, to: picked)! && $0.end > picked }
                        if list.isEmpty { VStack(spacing: 8) { Image(systemName: "sun.max").font(.system(size: 40)); Text(cal.isDateInToday(picked) ? "Nothing planned today" : "Nothing planned").font(.title3.weight(.semibold)) }.foregroundStyle(.white.opacity(0.85)).frame(maxWidth: .infinity, minHeight: 200) }
                        ForEach(list) { e in
                            HStack(spacing: 14) {
                                Text(e.allDay ? "All day" : e.start.formatted(date: .omitted, time: .shortened)).font(.headline).frame(width: 78, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) { Text(e.title).font(.headline).lineLimit(2); if let p = e.place, !p.isEmpty { Text(p).font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(1) } }
                                Spacer(minLength: 0)
                            }.padding(16).frame(minHeight: 66).background(e.color.opacity(0.42), in: .rect(cornerRadius: 24, style: .continuous))
                        }
                    }
                }.scrollIndicators(.hidden).frame(maxWidth: .infinity)
            }.facePad()
        }
    }
    private func move(_ n: Int) { withAnimation(.snappy) { picked = cal.date(byAdding: .day, value: n, to: picked) ?? picked }; day.load(around: picked) }
    private func dayKey(_ d: Date) -> some View {
        let on = cal.isDate(d, inSameDayAs: picked)
        return Press { withAnimation(.snappy) { picked = d } } label: {
            VStack(spacing: 6) {
                Text(d.formatted(.dateTime.weekday(.narrow))).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.75))
                Text(d.formatted(.dateTime.day())).font(.title3.weight(.semibold)).foregroundStyle(on ? .black : cal.isDateInToday(d) ? prefs.accent : .white).frame(width: 42, height: 42).background(on ? AnyShapeStyle(prefs.accent) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 14))
            }.frame(maxWidth: .infinity)
        }.accessibilityLabel(d.formatted(date: .complete, time: .omitted)).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct ReminderList: View {
    var limit = 20
    @Environment(DayStore.self) private var day
    @State private var text = ""
    var body: some View {
        if day.remindersOK {
            ForEach(day.todos.prefix(limit)) { t in
                Press(kind: t.done ? .off : .on) { withAnimation(.snappy) { day.toggle(t) } } label: {
                    HStack(spacing: 12) { Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title2).contentTransition(.symbolEffect(.replace)); Text(t.title).strikethrough(t.done).opacity(t.done ? 0.6 : 1).multilineTextAlignment(.leading); Spacer(minLength: 0) }.frame(minHeight: 44)
                }
            }
            HStack { Image(systemName: "plus.circle.fill").font(.title2); TextField("New reminder", text: $text, prompt: hint("New reminder")).submitLabel(.done).onSubmit { let t = text.trimmingCharacters(in: .whitespaces); if !t.isEmpty, day.add(t) { Touch.shared.play(.on); text = "" } } }.frame(minHeight: 44)
        } else { Text("Allow Reminders in Settings to see your lists.").foregroundStyle(.white.opacity(0.8)) }
    }
}

// MARK: Photos

struct PhotosPage: View {
    @Environment(Prefs.self) private var prefs
    @Environment(PhotoStore.self) private var photos
    @Environment(Nav.self) private var nav
    @State private var picked: [PhotosPickerItem] = []
    @State private var loading = false
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let i = photos.image, !prefs.isGuest {
                Color.clear.overlay { Image(uiImage: i).resizable().scaledToFill().id(i).transition(.opacity) }.clipped()
                    .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .clear, location: 0.3), .init(color: .clear, location: 0.5), .init(color: .black.opacity(0.5), location: 1)], startPoint: .top, endPoint: .bottom) }
                    .onTapGesture { Touch.shared.play(.tap); withAnimation(.easeInOut(duration: 0.8)) { photos.next() } }
                HStack(alignment: .bottom) {
                    TimelineView(.periodic(from: .now, by: 1)) { t in VStack(alignment: .leading, spacing: 0) { Text(t.date.formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute())).font(.system(size: 104, weight: .semibold, design: .rounded)).kerning(-3); Text(t.date.formatted(.dateTime.weekday(.wide).month().day())).font(.title3.weight(.semibold)) } }.allowsHitTesting(false)
                    Spacer(); picker { Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 48, height: 48).glassEffect(.regular.interactive(), in: .circle) }.opacity(nav.ambient ? 0 : 1)
                }.facePad()
            } else {
                HStack(spacing: 30) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 92, weight: .medium)).foregroundStyle(prefs.accent.gradient)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(prefs.isGuest ? "Photos are hidden" : "Fill this screen with your people").font(.title.bold())
                        Text(prefs.isGuest ? "Choose a person to see them." : "Pick a few photos. They change every half minute and stay on this device.").foregroundStyle(.white.opacity(0.85))
                        if !prefs.isGuest { picker { Text(loading ? "Adding…" : "Choose photos").font(.headline).foregroundStyle(.black).padding(.horizontal, 28).frame(height: 52).glassEffect(.regular.tint(prefs.accent).interactive(), in: .capsule) }.padding(.top, 4) }
                    }.frame(maxWidth: 420, alignment: .leading)
                }.facePad().padding(.top, 50).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: picked) { _, p in guard !p.isEmpty else { return }; loading = true; Task { for i in p { if let d = try? await i.loadTransferable(type: Data.self) { await photos.add(d) } }; picked = []; loading = false } }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(30)); withAnimation(.easeInOut(duration: 1.6)) { photos.next() } } }
    }
    private func picker<L: View>(@ViewBuilder _ l: () -> L) -> some View { let v = l(); return PhotosPicker(selection: $picked, maxSelectionCount: 30, matching: .images) { v }.accessibilityLabel("Choose photos") }
}
