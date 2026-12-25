import SwiftUI
import PhotosUI

struct PageScroll<C: View>: View {
    @ViewBuilder var content: () -> C
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) { content() }.frame(maxWidth: 1080, alignment: .leading).frame(maxWidth: .infinity).padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 24) }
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
            let wide = g.size.width > g.size.height
            let lay = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: 28)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
            lay {
                TimelineView(.periodic(from: .now, by: 1)) { t in face(t.date, wide ? min(g.size.width * 0.5, g.size.height * 1.15) : g.size.width - 44) }
                    .frame(maxWidth: .infinity, maxHeight: wide ? .infinity : nil, alignment: wide ? .center : .leading)
                if !wide { Spacer(minLength: 0) }
                glance.frame(maxWidth: wide ? g.size.width * 0.4 : .infinity).opacity(nav.ambient ? 0 : 1)
            }
            .padding(.horizontal, 22).padding(.vertical, 14).frame(width: g.size.width, height: g.size.height)
        }
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: 0.5) { Touch.shared.play(.hold); nav.customize = true }
        .accessibilityAction(named: "Customize") { nav.customize = true }
    }
    @ViewBuilder private func face(_ d: Date, _ w: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if prefs.s.clock == .hands { Hands(date: d, accent: prefs.accent).frame(width: min(w, 330), height: min(w, 330)).frame(maxWidth: .infinity) }
            else {
                Text(d.formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()))
                    .font(.system(size: w * (prefs.s.clock == .wide ? 0.33 : 0.4), weight: prefs.s.clock == .serif ? .medium : .semibold, design: prefs.s.clock == .serif ? .serif : prefs.s.clock == .rounded ? .rounded : .default))
                    .fontWidth(prefs.s.clock == .wide ? .expanded : .standard).monospacedDigit().kerning(-w * 0.012)
                    .foregroundStyle(LinearGradient(colors: [.white, prefs.accent.mix(with: .white, by: 0.45)], startPoint: .top, endPoint: .bottom)).shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .lineLimit(1).minimumScaleFactor(0.4).contentTransition(.numericText())
            }
            Text(d.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.title2.weight(.semibold)).padding(.leading, 4)
        }
    }
    private var glance: some View {
        VStack(spacing: 10) {
            if let e = day.events.first(where: { !$0.allDay }), !prefs.isGuest {
                Press { nav.go(.today) } label: { line("calendar", e.title, e.start.formatted(.relative(presentation: .named))) }
            }
            if let w = weather.now { Press { nav.go(.weather) } label: { line(Forecast.symbol(w.code, w.day), "\(Temp.text(w.c)) \(Forecast.text(w.code))", w.days.first.map { "High \(Temp.text($0.hi)), low \(Temp.text($0.lo))" } ?? weather.place) } }
            Press { nav.go(.home) } label: { line("house.fill", prefs.s.homeName, home.summary) }
        }
    }
    private func line(_ s: String, _ t: String, _ u: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: s).symbolRenderingMode(.multicolor).font(.title2).frame(width: 34)
            VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline).lineLimit(1); Text(u).font(.subheadline).foregroundStyle(.white.opacity(0.8)).lineLimit(1) }
            Spacer(minLength: 0)
        }.padding(.horizontal, 16).frame(minHeight: 66).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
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

struct HomePage: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(Nav.self) private var nav
    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 2) { Text(prefs.s.homeName).font(.largeTitle.bold()); Text(home.summary).foregroundStyle(.white.opacity(0.85)) }
            if !home.scenes.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 10) { ForEach(home.scenes) { s in
                        Press(kind: .on) { home.run(s) } label: { Label(s.name, systemImage: s.symbol).font(.headline).padding(.horizontal, 18).frame(height: 50).glassEffect(.regular.interactive(), in: .capsule) }
                    } }.padding(.horizontal, 22)
                }.scrollIndicators(.hidden).padding(.horizontal, -22).scrollClipDisabled()
            }
            let shown = home.devices.filter { !prefs.s.hidden.contains($0.id) }
            if shown.isEmpty { empty }
            ForEach(home.rooms, id: \.self) { r in
                let list = shown.filter { $0.room == r }
                if !list.isEmpty {
                    Text(r).font(.title3.bold()).padding(.top, 6)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 152), spacing: 10)], spacing: 10) { ForEach(list) { Tile(d: $0) } }
                }
            }
            if !home.cameras.isEmpty {
                Text("Cameras").font(.title3.bold()).padding(.top, 6)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 10)], spacing: 10) { ForEach(home.cameras) { CameraTile(cam: $0) } }
            }
        }
    }
    private var empty: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Connect your home").font(.title2.bold())
            Text("Add Apple Home, or Home Assistant for your Xiaomi devices, and they’ll show up here.").foregroundStyle(.white.opacity(0.85))
            WideButton(title: "Connect", symbol: "link", prominent: true) { nav.open(.settings) }
        }.card()
    }
}

struct Tile: View {
    let d: Device
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(Nav.self) private var nav
    var body: some View {
        if d.kind == .thermostat { thermostat } else { plain }
    }
    private var plain: some View {
        let on = d.isActive && d.reachable
        return VStack(alignment: .leading) {
            HStack(alignment: .top) {
                Image(systemName: d.symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(on ? .white : .white.opacity(0.85))
                    .frame(width: 44, height: 44).background(on ? AnyShapeStyle(d.tint.mix(with: .black, by: 0.12).gradient) : AnyShapeStyle(.white.opacity(0.12)), in: .circle)
                    .contentTransition(.symbolEffect(.replace)).symbolEffect(.rotate, options: .repeating, isActive: d.kind == .fan && d.isOn)
                Spacer()
            }
            Spacer(minLength: 10)
            Text(d.name).font(.headline).lineLimit(2, reservesSpace: false).multilineTextAlignment(.leading)
            Text(d.status).font(.subheadline).opacity(0.75).contentTransition(.numericText())
        }
        .foregroundStyle(on ? .black : .white).padding(14).frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .background { if on { RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.white.opacity(0.94)) } }
        .overlay(alignment: .bottomLeading) { if on, let l = d.level, d.kind != .cover { GeometryReader { g in Capsule().fill(d.tint.mix(with: .black, by: 0.12)).frame(width: max(6, (g.size.width - 28) * l), height: 4).position(x: 14 + max(6, (g.size.width - 28) * l) / 2, y: g.size.height - 7) } } }
        .glassEffect(on ? .identity : .regular.interactive(), in: .rect(cornerRadius: 28))
        .contentShape(.rect(cornerRadius: 28)).opacity(d.reachable ? 1 : 0.55)
        .modifier(Hold(tap: { home.toggle(d, guest: prefs.isGuest) }, hold: { nav.device = d.id }))
        .animation(.spring(duration: 0.35, bounce: 0.25), value: d.isOn)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(d.name), \(d.room)").accessibilityValue(d.status).accessibilityAddTraits(.isButton)
        .accessibilityAction { home.toggle(d, guest: prefs.isGuest) }.accessibilityAction(named: "Details") { nav.device = d.id }
    }
    private var thermostat: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text(d.isOn ? (d.target ?? d.current).map(Temp.text) ?? "Auto" : "Off").font(.system(size: 50, weight: .medium, design: .rounded)).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                Text(d.name).font(.headline).lineLimit(1); Text(d.status).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect).modifier(Hold(tap: { Touch.shared.play(.tap); nav.device = d.id }, hold: { nav.device = d.id }))
            if d.target != nil { VStack(spacing: 8) { RoundButton(symbol: "chevron.up", label: "Warmer", size: 44) { step(1) }; RoundButton(symbol: "chevron.down", label: "Cooler", size: 44) { step(-1) } } }
        }.padding(14).frame(minHeight: 132).glassEffect(.regular.tint(d.isOn ? Color.orange.opacity(0.35) : nil), in: .rect(cornerRadius: 28)).animation(.snappy, value: d.target)
    }
    private func step(_ n: Double) {
        guard let t = d.target else { return }
        if !d.isOn { home.send(.on(true), to: d.id) }
        home.send(.target(min(32, max(7, Temp.celsius(Double(Temp.shown(t)) + n)))), to: d.id)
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

// MARK: Weather

struct WeatherPage: View {
    @Environment(WeatherStore.self) private var store
    @Environment(Nav.self) private var nav
    var body: some View {
        PageScroll {
            if let w = store.now {
                VStack(alignment: .leading, spacing: 0) {
                    Text(store.place).font(.title2.weight(.semibold))
                    Text(Temp.text(w.c)).font(.system(size: 124, weight: .thin)).kerning(-5).contentTransition(.numericText()).padding(.vertical, -10)
                    Text(Forecast.text(w.code)).font(.title2.weight(.semibold))
                    if let d = w.days.first { Text("H:\(Temp.text(d.hi))  L:\(Temp.text(d.lo))").font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.9)) }
                }
                ScrollView(.horizontal) {
                    HStack(spacing: 22) { ForEach(Array(w.hours.enumerated()), id: \.element.id) { i, h in
                        VStack(spacing: 9) {
                            Text(i == 0 ? "Now" : hour(h.id, w.zone)).font(.subheadline.weight(.semibold))
                            Image(systemName: Forecast.symbol(h.code, h.day)).symbolRenderingMode(.multicolor).font(.title3).frame(height: 26)
                            Text(h.rain >= 20 ? "\(h.rain)%" : " ").font(.caption.bold()).foregroundStyle(.cyan)
                            Text(Temp.text(h.c)).font(.title3.weight(.semibold))
                        }
                    } }.padding(18)
                }.scrollIndicators(.hidden).glassEffect(.regular, in: .rect(cornerRadius: 28)).clipShape(.rect(cornerRadius: 28))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) { days(w); facts(w) }
                Link("Weather data by Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!).font(.footnote).foregroundStyle(.white.opacity(0.75))
            } else {
                Text("Weather").font(.largeTitle.bold())
                VStack(alignment: .leading, spacing: 14) {
                    Text(store.problem ?? "Loading the forecast…").font(.title3)
                    if store.problem != nil { WideButton(title: "Use my location", symbol: "location.fill", prominent: true) { store.useLocation() }; WideButton(title: "Choose a city", symbol: "building.2") { nav.open(.settings) } }
                }.card()
            }
        }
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
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible())], spacing: 14) {
            ForEach(a, id: \.1) { f in VStack(alignment: .leading, spacing: 8) { Label(f.1, systemImage: f.0).font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8)); Text(f.2).font(.system(size: 28, weight: .medium, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6) }.card() }
        }
    }
}

// MARK: Today

struct TodayPage: View {
    @Environment(Prefs.self) private var prefs
    @Environment(DayStore.self) private var day
    @Environment(Nav.self) private var nav
    private var greeting: String { switch Calendar.current.component(.hour, from: .now) { case 5..<12: "Good morning"; case 12..<18: "Good afternoon"; default: "Good evening" } }
    var body: some View {
        PageScroll {
            Text(prefs.person.map { "\(greeting), \($0.name)" } ?? greeting).font(.largeTitle.bold())
            if prefs.isGuest {
                VStack(alignment: .leading, spacing: 14) { Text("Guest view").font(.title3.bold()); Text("Calendar, reminders and photos stay hidden.").foregroundStyle(.white.opacity(0.85)); WideButton(title: "Choose a person", symbol: "person.fill") { nav.people = true } }.card()
            } else if !day.calendarOK && !day.remindersOK {
                VStack(alignment: .leading, spacing: 14) { Text("See your day here").font(.title3.bold()); Text("Hearth reads your Calendar and Reminders on this device.").foregroundStyle(.white.opacity(0.85)); WideButton(title: "Connect", symbol: "calendar", prominent: true) { Task { await day.connect() } } }.card()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Up next").font(.title3.bold())
                        if day.events.isEmpty { Text("Nothing on the calendar today or tomorrow.").foregroundStyle(.white.opacity(0.8)) }
                        ForEach(day.events) { e in
                            HStack(spacing: 12) {
                                Capsule().fill(e.color).frame(width: 5, height: 42)
                                VStack(alignment: .leading, spacing: 2) { Text(e.title).font(.headline).lineLimit(1); Text(when(e)).font(.subheadline).foregroundStyle(.white.opacity(0.8)) }
                            }
                        }
                    }.card()
                    VStack(alignment: .leading, spacing: 8) { Text("Reminders").font(.title3.bold()); ReminderList(limit: 6) }.card()
                }
            }
        }
    }
    private func when(_ e: DayStore.Event) -> String {
        let d = Calendar.current.isDateInToday(e.start) || e.start < .now ? "Today" : "Tomorrow"
        return e.allDay ? "\(d), all day" : "\(d), \(e.start.formatted(date: .omitted, time: .shortened)) to \(e.end.formatted(date: .omitted, time: .shortened))"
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
                Color.clear.overlay { Image(uiImage: i).resizable().scaledToFill().id(i).transition(.opacity) }.clipShape(.rect(cornerRadius: 40)).overlay { LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .center, endPoint: .bottom).clipShape(.rect(cornerRadius: 40)) }
                    .onTapGesture { Touch.shared.play(.tap); withAnimation(.easeInOut(duration: 0.8)) { photos.next() } }
                HStack(alignment: .bottom) {
                    TimelineView(.periodic(from: .now, by: 1)) { t in VStack(alignment: .leading, spacing: 0) { Text(t.date.formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute())).font(.system(size: 66, weight: .semibold, design: .rounded)); Text(t.date.formatted(.dateTime.weekday(.wide).month().day())).font(.headline) } }.allowsHitTesting(false)
                    Spacer(); picker { Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 48, height: 48).glassEffect(.regular.interactive(), in: .circle) }.opacity(nav.ambient ? 0 : 1)
                }.padding(24)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "photo.on.rectangle.angled").font(.system(size: 54, weight: .medium)).padding(.bottom, 4)
                    Text(prefs.isGuest ? "Photos are hidden" : "Fill this screen with your people").font(.title2.bold()).multilineTextAlignment(.center)
                    Text(prefs.isGuest ? "Choose a person to see them." : "Pick a few photos. They change every half minute and stay on this device.").multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.85))
                    if !prefs.isGuest { picker { Text(loading ? "Adding…" : "Choose photos").font(.headline).foregroundStyle(.black).padding(.horizontal, 28).frame(height: 52).glassEffect(.regular.tint(prefs.accent).interactive(), in: .capsule) }.padding(.top, 6) }
                }.padding(30).frame(maxWidth: 460).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .onChange(of: picked) { _, p in guard !p.isEmpty else { return }; loading = true; Task { for i in p { if let d = try? await i.loadTransferable(type: Data.self) { await photos.add(d) } }; picked = []; loading = false } }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(30)); withAnimation(.easeInOut(duration: 1.6)) { photos.next() } } }
    }
    private func picker<L: View>(@ViewBuilder _ l: () -> L) -> some View { let v = l(); return PhotosPicker(selection: $picked, maxSelectionCount: 30, matching: .images) { v }.accessibilityLabel("Choose photos") }
}
