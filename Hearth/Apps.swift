import SwiftUI

struct AppHost: View {
    let app: AppID
    @Environment(Nav.self) private var nav
    @Environment(MusicStore.self) private var music
    var body: some View {
        ZStack {
            if app == .music, let a = music.art { Color.black.overlay { Image(uiImage: a).resizable().scaledToFill().blur(radius: 70).opacity(0.7) }.clipped().ignoresSafeArea() }
            else { Rectangle().fill(.ultraThinMaterial).overlay(Color.black.opacity(0.3)).ignoresSafeArea() }
            VStack(spacing: 0) {
                HStack { Text(app.title).font(.largeTitle.bold()); Spacer(); RoundButton(symbol: "xmark", label: "Close") { nav.back() } }.padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 4)
                switch app {
                case .library: LibraryApp()
                case .music: MusicApp()
                case .timers: TimersApp()
                case .cook: CookApp()
                case .ask: AskApp()
                case .settings: SettingsApp()
                case .cameras: CamerasApp()
                case .reminders: PageScroll { VStack(alignment: .leading, spacing: 6) { ReminderList() }.card() }
                }
            }
        }
    }
}

struct LibraryApp: View {
    @Environment(Nav.self) private var nav
    @State private var q = ""
    private struct Item: Identifiable { let id: String; let symbol: String; let color: Color; let go: @MainActor (Nav) -> Void }
    private var groups: [(String, [Item])] {
        [("Home", [.init(id: "Controls", symbol: "house.fill", color: .orange) { $0.go(.home) }, .init(id: "Cameras", symbol: "web.camera.fill", color: .gray) { $0.open(.cameras) }, .init(id: "Ask", symbol: "sparkle.magnifyingglass", color: .indigo) { $0.open(.ask) }]),
         ("Listen and cook", [.init(id: "Music", symbol: "music.note", color: Color(red: 0.26, green: 0.58, blue: 0.96)) { $0.open(.music) }, .init(id: "Recipes", symbol: "frying.pan.fill", color: .red) { $0.open(.cook) }, .init(id: "Timers", symbol: "timer", color: .yellow) { $0.open(.timers) }]),
         ("Your day", [.init(id: "Today", symbol: "calendar", color: .pink) { $0.go(.today) }, .init(id: "Reminders", symbol: "checklist", color: .blue) { $0.open(.reminders) }, .init(id: "Weather", symbol: "cloud.sun.fill", color: .cyan) { $0.go(.weather) }, .init(id: "Photos", symbol: "photo.fill", color: .green) { $0.go(.photos) }, .init(id: "Settings", symbol: "gear", color: Color(white: 0.45)) { $0.open(.settings) }])]
    }
    var body: some View {
        PageScroll {
            HStack { Image(systemName: "magnifyingglass"); TextField("Search", text: $q, prompt: hint("Search")).autocorrectionDisabled() }.padding(.horizontal, 18).frame(height: 50).glassEffect(.regular, in: .capsule)
            ForEach(groups, id: \.0) { g in
                let a = g.1.filter { q.isEmpty || $0.id.localizedCaseInsensitiveContains(q) }
                if !a.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(g.0).font(.title3.bold())
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 16) { ForEach(a) { i in
                            Press { i.go(nav) } label: { VStack(spacing: 7) { Image(systemName: i.symbol).font(.system(size: 28, weight: .semibold)).foregroundStyle(.white).frame(width: 64, height: 64).background(i.color.gradient, in: .rect(cornerRadius: 17)).glassEffect(.clear, in: .rect(cornerRadius: 17)); Text(i.id).font(.footnote.weight(.medium)).lineLimit(1) } }
                        } }
                    }.card()
                }
            }
        }
    }
}

struct MusicApp: View {
    @Environment(MusicStore.self) private var m
    @State private var scrub: Double?
    var body: some View {
        PageScroll {
            if !m.allowed {
                VStack(alignment: .leading, spacing: 14) { Text("See what’s playing").font(.title3.bold()); Text("Hearth can show and control the Music app on this device.").foregroundStyle(.white.opacity(0.85)); WideButton(title: "Connect Music", symbol: "music.note", prominent: true) { Task { await m.connect() } } }.card()
            } else {
                VStack(spacing: 18) {
                    Group { if let a = m.art { Image(uiImage: a).resizable().scaledToFit() } else { RoundedRectangle(cornerRadius: 22).fill(.white.opacity(0.12)).aspectRatio(1, contentMode: .fit).overlay { Image(systemName: "music.note").font(.system(size: 80)).opacity(0.6) } } }
                        .clipShape(.rect(cornerRadius: 22)).frame(maxWidth: 380).scaleEffect(m.playing ? 1 : 0.86).shadow(color: .black.opacity(0.35), radius: 26, y: 16).animation(.spring(duration: 0.5, bounce: 0.3), value: m.playing)
                    VStack(spacing: 4) { Text(m.title ?? "Nothing playing").font(.title2.bold()).lineLimit(1); Text(m.artist ?? "Start something in Music").font(.title3).foregroundStyle(.white.opacity(0.75)).lineLimit(1) }
                    if m.length > 0 {
                        VStack(spacing: 4) {
                            Slider(value: Binding(get: { scrub ?? min(m.time, m.length) }, set: { scrub = $0 }), in: 0...m.length) { e in if !e, let s = scrub { m.seek(s); scrub = nil } }.tint(.white).accessibilityLabel("Song position")
                            HStack { Text(clock(scrub ?? m.time)); Spacer(); Text("-" + clock(m.length - (scrub ?? m.time))) }.font(.footnote.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    HStack { key("backward.fill", "Previous", 30) { m.back() }; key(m.playing ? "pause.fill" : "play.fill", "Play or pause", 46) { m.toggle() }; key("forward.fill", "Next", 30) { m.next() } }
                    HStack(spacing: 12) { Image(systemName: "speaker.fill"); SystemVolume().frame(height: 34) }.foregroundStyle(.white.opacity(0.75))
                }.frame(maxWidth: 440).frame(maxWidth: .infinity)
            }
            if m.hasGlassMusic { WideButton(title: "Open Glass Music", symbol: "arrow.up.forward.app.fill") { m.openGlassMusic() }.frame(maxWidth: 440).frame(maxWidth: .infinity) }
        }
        .task { while !Task.isCancelled { m.tick(); try? await Task.sleep(for: .seconds(0.5)) } }
    }
    private func key(_ s: String, _ l: String, _ z: CGFloat, _ f: @escaping () -> Void) -> some View { Press(action: f) { Image(systemName: s).font(.system(size: z)).contentTransition(.symbolEffect(.replace)).frame(maxWidth: .infinity, minHeight: 72) }.accessibilityLabel(l) }
}

struct TimersApp: View {
    @Environment(TimerStore.self) private var timers
    @Environment(Prefs.self) private var prefs
    @State private var v = 5.0 / 60
    private var minutes: Int { max(1, Int((v * 60).rounded())) }
    var body: some View {
        PageScroll {
            ForEach(timers.list) { t in
                HStack(spacing: 12) {
                    TimelineView(.periodic(from: .now, by: 0.25)) { x in
                        HStack(spacing: 16) {
                            Circle().trim(from: 0, to: t.left(x.date) / max(1, t.total)).stroke(prefs.accent, style: .init(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).background(Circle().stroke(.white.opacity(0.15), lineWidth: 6)).frame(width: 52, height: 52)
                            VStack(alignment: .leading, spacing: 0) { Text(clock(t.left(x.date))).font(.system(size: 42, weight: .medium, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(t.name).foregroundStyle(.white.opacity(0.8)) }
                        }
                    }
                    Spacer(minLength: 0)
                    RoundButton(symbol: t.pausedLeft == nil ? "pause.fill" : "play.fill", label: "Pause or resume") { timers.pause(t) }
                    RoundButton(symbol: "xmark", label: "Cancel", kind: .off) { withAnimation(.snappy) { timers.remove(t) } }
                }.card()
            }
            VStack(spacing: 14) {
                Text("\(minutes) min").font(.system(size: 76, weight: .medium, design: .rounded)).contentTransition(.numericText()).frame(maxWidth: .infinity)
                BarSlider(value: $v, symbol: "timer", label: "Slide to set", fill: AnyShapeStyle(prefs.accent.gradient), steps: 60)
                Choice(items: [1, 3, 5, 10, 15, 20, 30, 45].map { ($0, "\($0) min") }, value: Binding(get: { minutes }, set: { v = Double($0) / 60 }))
                WideButton(title: "Start", prominent: true) { withAnimation(.snappy) { timers.add(Double(minutes) * 60) } }
            }.card(34)
        }
    }
}

struct Recipe: Identifiable { let id: String; let meta: String; let symbol: String; let color: Color; let items: [String]; let steps: [(String, Int)] }
struct CookApp: View {
    @Environment(TimerStore.self) private var timers
    @Environment(DayStore.self) private var day
    @Environment(HomeStore.self) private var home
    @Environment(Prefs.self) private var prefs
    @State private var open: Recipe?
    @State private var step: Int?
    @State private var have = Set<String>()
    static let all: [Recipe] = [
        .init(id: "Lemony White Bean Soup", meta: "35 min, serves 4", symbol: "fork.knife", color: .orange, items: ["2 tbsp olive oil", "1 onion, diced", "3 garlic cloves, sliced", "2 cans white beans, drained", "4 cups vegetable stock", "4 handfuls of kale", "1 lemon", "Salt and pepper"], steps: [("Warm the oil in a pot over medium heat. Cook the onion with a pinch of salt until soft.", 8), ("Stir in the garlic until it smells good.", 1), ("Add the beans and stock. Simmer gently.", 15), ("Mash a third of the beans against the pot, then add the kale.", 4), ("Squeeze in the lemon, season, and serve.", 0)]),
        .init(id: "Buttermilk Pancakes", meta: "25 min, serves 3", symbol: "frying.pan.fill", color: .brown, items: ["1½ cups flour", "2 tbsp sugar", "1½ tsp baking powder", "½ tsp baking soda", "½ tsp salt", "1½ cups buttermilk", "1 egg", "3 tbsp melted butter"], steps: [("Whisk the dry ingredients in a wide bowl.", 0), ("Whisk the buttermilk, egg and butter, then fold them into the dry mix. Lumps are fine.", 0), ("Rest the batter while the pan heats over medium.", 5), ("Pour ¼ cup rounds. Flip when bubbles pop and stay open.", 2), ("Cook the second side until golden and set in the middle.", 1)]),
        .init(id: "Tomato Butter Pasta", meta: "30 min, serves 4", symbol: "flame.fill", color: .red, items: ["1 lb spaghetti", "28 oz can whole tomatoes", "4 tbsp butter", "3 garlic cloves, smashed", "Parmesan", "Salt"], steps: [("Put the tomatoes, butter and garlic in a wide pan. Simmer and crush the tomatoes as they soften.", 20), ("Boil the spaghetti in salted water until just firm. Save a cup of the water.", 9), ("Toss the pasta in the sauce with a splash of the water until glossy.", 2), ("Season and finish with Parmesan.", 0)]),
    ]
    var body: some View {
        if let r = open, let s = step { cooking(r, s) } else if let r = open { detail(r) } else {
            PageScroll { LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 14)], spacing: 14) { ForEach(Self.all) { r in Press { withAnimation(.snappy) { open = r } } label: { cover(r) } } } }
        }
    }
    private func cover(_ r: Recipe) -> some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 30, style: .continuous).fill(r.color.gradient)
            Image(systemName: r.symbol).font(.system(size: 110, weight: .bold)).foregroundStyle(.white.opacity(0.22)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(16)
            VStack(alignment: .leading, spacing: 2) { Text(r.id).font(.title2.bold()).multilineTextAlignment(.leading); Text(r.meta).font(.headline).opacity(0.9) }.padding(18)
        }.frame(height: 180).clipShape(.rect(cornerRadius: 30))
    }
    private func detail(_ r: Recipe) -> some View {
        PageScroll {
            cover(r)
            HStack(spacing: 10) { WideButton(title: "Start cooking", symbol: "play.fill", prominent: true) { withAnimation(.snappy) { step = 0 } }; WideButton(title: "All recipes") { withAnimation(.snappy) { open = nil } } }
            VStack(alignment: .leading, spacing: 4) {
                Text("Ingredients").font(.title3.bold())
                ForEach(r.items, id: \.self) { i in
                    let on = have.contains(r.id + i)
                    HStack {
                        Press(kind: on ? .off : .on) { if on { have.remove(r.id + i) } else { have.insert(r.id + i) } } label: { HStack(spacing: 12) { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2); Text(i).multilineTextAlignment(.leading).opacity(on ? 0.6 : 1); Spacer(minLength: 0) }.frame(minHeight: 46) }
                        Press { home.message = day.add(i) ? "Added to Reminders" : "Connect Reminders in Today first" } label: { Image(systemName: "text.badge.plus").font(.title3).frame(width: 44, height: 44) }.accessibilityLabel("Add \(i) to Reminders")
                    }
                }
            }.card()
        }
    }
    private func cooking(_ r: Recipe, _ s: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 6) { ForEach(r.steps.indices, id: \.self) { Capsule().fill(.white.opacity($0 <= s ? 1 : 0.25)).frame(height: 6) } }
            Text("Step \(s + 1) of \(r.steps.count)").font(.headline).foregroundStyle(.white.opacity(0.75))
            Text(r.steps[s].0).font(.system(size: 32, weight: .semibold)).minimumScaleFactor(0.6).id(s).transition(.push(from: .trailing))
            if r.steps[s].1 > 0 { WideButton(title: "Start \(r.steps[s].1) min timer", symbol: "timer") { timers.add(Double(r.steps[s].1) * 60, r.id) } }
            Spacer()
            HStack(spacing: 10) { WideButton(title: s == 0 ? "Ingredients" : "Back") { withAnimation(.snappy) { step = s == 0 ? nil : s - 1 } }; WideButton(title: s == r.steps.count - 1 ? "Finish" : "Next", prominent: true) { withAnimation(.snappy) { if s == r.steps.count - 1 { step = nil; open = nil } else { step = s + 1 } } } }
        }.padding(22).frame(maxWidth: 760)
    }
}

struct CamerasApp: View {
    @Environment(HomeStore.self) private var home
    @State private var open: HomeCamera?
    var body: some View {
        PageScroll {
            if home.cameras.isEmpty { VStack(alignment: .leading, spacing: 8) { Text("No cameras yet").font(.title3.bold()); Text("Cameras from Apple Home and Home Assistant show up here.").foregroundStyle(.white.opacity(0.85)) }.card() }
            if let o = open { CameraTile(cam: o, live: true).id(o.id); WideButton(title: "All cameras") { withAnimation { open = nil } } }
            else { LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12)], spacing: 12) { ForEach(home.cameras) { c in Press { withAnimation { open = c } } label: { CameraTile(cam: c) } } } }
        }
    }
}

struct AskApp: View {
    @Environment(HomeStore.self) private var home
    @Environment(TimerStore.self) private var timers
    @Environment(WeatherStore.self) private var weather
    @Environment(DayStore.self) private var day
    @Environment(Prefs.self) private var prefs
    @State private var text = ""
    @State private var log: [(Bool, String)] = []
    @FocusState private var typing: Bool
    var body: some View {
        VStack(spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if log.isEmpty { Text("What does the house need?").font(.title.bold()).padding(.top, 14) }
                    ForEach(log.indices, id: \.self) { i in
                        Text(log[i].1).font(.title3).foregroundStyle(log[i].0 ? .black : .white).padding(.horizontal, 18).padding(.vertical, 12)
                            .glassEffect(log[i].0 ? .regular.tint(prefs.accent) : .regular, in: .rect(cornerRadius: 24)).frame(maxWidth: .infinity, alignment: log[i].0 ? .trailing : .leading)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22)
            }.defaultScrollAnchor(.bottom, for: .sizeChanges)
            ScrollView(.horizontal) { HStack(spacing: 8) { ForEach(["Turn off all lights", "Timer for 10 minutes", "Is the door locked?", "What’s the weather?"], id: \.self) { q in Press { ask(q) } label: { Text(q).font(.headline).padding(.horizontal, 16).frame(height: 44).glassEffect(.regular.interactive(), in: .capsule) } } }.padding(.horizontal, 22) }.scrollIndicators(.hidden)
            HStack { TextField("Ask", text: $text, prompt: hint("Dim the kitchen to 30%")).focused($typing).submitLabel(.send).onSubmit { ask(text); text = "" }; Press { ask(text); text = "" } label: { Image(systemName: "arrow.up").font(.headline).foregroundStyle(.black).frame(width: 42, height: 42).background(prefs.accent, in: .circle) }.accessibilityLabel("Send") }
                .padding(.leading, 20).padding(.trailing, 7).frame(height: 56).glassEffect(.regular, in: .capsule).padding(.horizontal, 22).padding(.bottom, 10)
        }.frame(maxWidth: 760)
    }
    private func ask(_ s: String) {
        let q = s.trimmingCharacters(in: .whitespacesAndNewlines); guard !q.isEmpty else { return }
        log.append((true, q)); let a = answer(q); withAnimation(.snappy) { log.append((false, a)) }
    }
    private func answer(_ q: String) -> String {
        let s = q.lowercased(), n = s.split { !$0.isNumber }.first.flatMap { Double($0) }
        func has(_ w: String...) -> Bool { w.contains { s.contains($0) } }
        if let sc = home.scenes.first(where: { s.contains($0.name.lowercased()) }) { home.run(sc); return "Running \(sc.name)." }
        if has("timer") { let m = has("hour") ? (n ?? 1) * 60 : has("second") ? (n ?? 30) / 60 : (n ?? 5); timers.add(max(1, m * 60)); return "Timer set." }
        if has("weather", "outside", "rain", "snow", "cold out") { guard let w = weather.now else { return "The forecast isn’t loaded yet. Open Weather to set your location." }; return "It’s \(Temp.text(w.c)) and \(Forecast.text(w.code).lowercased())." + (w.days.first.map { " High \(Temp.text($0.hi)), low \(Temp.text($0.lo))." } ?? "") }
        if has("time is it", "the time") { return "It’s \(Date().formatted(date: .omitted, time: .shortened))." }
        if has("remind me to ", "add ") {
            var t = s.contains("remind me to ") ? String(q[q.range(of: "remind me to ", options: .caseInsensitive)!.upperBound...]) : String(q[q.range(of: "add ", options: .caseInsensitive)!.upperBound...])
            for e in [" to my list", " to the list", " to my reminders", " to reminders"] { if let r = t.range(of: e, options: .caseInsensitive) { t = String(t[..<r.lowerBound]) } }
            return !prefs.isGuest && day.add(t) ? "Added “\(t)” to Reminders." : "Connect Reminders on the Today screen first."
        }
        let locks = home.devices.filter { $0.kind == .lock }
        if has("unlock", "open the door", "garage") { return "For doors, tap the tile in Controls. Hearth checks Face ID first." }
        if has("lock") {
            if locks.isEmpty { return "I don’t see any locks." }
            if has("is ", "?") { let o = locks.filter { !$0.isOn }; return o.isEmpty ? "Yes, everything is locked." : "\(o.map(\.name).joined(separator: " and ")) unlocked." }
            locks.forEach { home.send(.on(true), to: $0.id) }; return "Locking up."
        }
        if has("heat", "thermostat", "warmer", "cooler", "degrees") {
            guard let t = home.devices.first(where: { $0.kind == .thermostat }), let g = t.target else { return "I don’t see a thermostat." }
            let v = n ?? Double(Temp.shown(g)) + (has("cooler") ? -2 : 2), c = min(32, max(7, Temp.celsius(v))); if !t.isOn { home.send(.on(true), to: t.id) }; home.send(.target(c), to: t.id); return "Set to \(Temp.text(c))."
        }
        let room = home.rooms.first { s.contains($0.lowercased()) }, off = has(" off", "dark")
        if let d = home.devices.first(where: { s.contains($0.name.lowercased()) && $0.kind != .lock && !$0.secure }) { return apply([d], off, n, s, d.name) }
        if has("light", "lamp", "dim", "bright") || room != nil {
            let l = home.devices.filter { $0.kind == .light && (room == nil || $0.room == room) }
            return l.isEmpty ? "I don’t see any lights there." : apply(l, off, n, s, room.map { "\($0) lights" } ?? "All lights")
        }
        return "I can handle lights, heating, locks, scenes, timers, reminders and weather. Try “dim the kitchen to 30%”."
    }
    private func apply(_ l: [Device], _ off: Bool, _ n: Double?, _ s: String, _ name: String) -> String {
        if off || n == 0 { l.forEach { home.send(.on(false), to: $0.id) }; return "\(name) off." }
        if let v = n ?? (s.contains("dim") ? 25 : nil) { let k = min(1, v / 100); l.forEach { $0.level == nil ? home.send(.on(true), to: $0.id) : home.send(.level(k), to: $0.id) }; return "\(name) at \(Int(k * 100))%." }
        l.forEach { home.send(.on(true), to: $0.id) }; return "\(name) on."
    }
}

struct SettingsApp: View {
    @Environment(Prefs.self) private var prefs
    @Environment(WeatherStore.self) private var weather
    @Environment(PhotoStore.self) private var photos
    @Environment(Nav.self) private var nav
    @State private var city = ""
    @State private var found: [WeatherStore.City] = []
    @State private var confirm = false
    var body: some View {
        @Bindable var prefs = prefs
        PageScroll {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 14, alignment: .top)], alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) { Text("Your home").font(.title3.bold()); TextField("Home name", text: $prefs.s.homeName).padding(.horizontal, 16).frame(height: 50).background(.white.opacity(0.12), in: .capsule); ConnectView() }.card()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Touch").font(.title3.bold())
                    flip("Click sounds", $prefs.s.clicks) { Touch.shared.clicks = $0 }
                    flip("Haptics", $prefs.s.haptics) { Touch.shared.haptics = $0 }
                    flip("Keep the screen on", $prefs.s.awake) { UIApplication.shared.isIdleTimerDisabled = $0 }
                }.card()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Weather location").font(.title3.bold()); Text(prefs.s.city ?? "Not set").foregroundStyle(.white.opacity(0.8))
                    TextField("Search a city", text: $city, prompt: hint("Search a city")).submitLabel(.search).onSubmit { Task { found = await WeatherStore.search(city) } }.padding(.horizontal, 16).frame(height: 50).background(.white.opacity(0.12), in: .capsule)
                    ForEach(found) { c in Press { weather.choose(c); found = []; city = "" } label: { Text([c.name, c.admin1, c.country].compactMap { $0 }.joined(separator: ", ")).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading) } }
                    WideButton(title: "Use my location", symbol: "location.fill") { weather.useLocation() }
                }.card()
                VStack(alignment: .leading, spacing: 12) {
                    Text("This display").font(.title3.bold())
                    WideButton(title: "Customize", symbol: "paintpalette.fill") { nav.customize = true }
                    if photos.count > 0 { WideButton(title: "Remove \(photos.count) photos", symbol: "photo") { photos.removeAll() } }
                    WideButton(title: "Set up again", symbol: "arrow.counterclockwise") { confirm = true }
                }.card()
            }
        }
        .confirmationDialog("Set up Hearth again?", isPresented: $confirm, titleVisibility: .visible) { Button("Set up again", role: .destructive) { nav.app = nil; nav.page = .clock; prefs.s.setUp = false } } message: { Text("Your people, devices and photos stay.") }
    }
    private func flip(_ t: String, _ b: Binding<Bool>, _ f: @escaping (Bool) -> Void) -> some View { Toggle(t, isOn: Binding(get: { b.wrappedValue }, set: { b.wrappedValue = $0; f($0); Touch.shared.play($0 ? .on : .off) })).frame(minHeight: 40) }
}

/// Apple Home, Home Assistant for Xiaomi, or samples. Used in setup and in Settings.
struct ConnectView: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @State private var url = ""
    @State private var token = ""
    @State private var editing = false
    var body: some View {
        VStack(spacing: 10) {
            row("homekit", .orange, "Apple Home", home.status["apple"] ?? "Lights, locks, cameras and scenes", prefs.s.useHomeKit) { prefs.s.useHomeKit.toggle(); home.configure(prefs) }
            row("point.3.connected.trianglepath.dotted", .blue, "Xiaomi Home", home.status["ha"] ?? "Through Home Assistant on your Wi-Fi", !prefs.s.haURL.isEmpty) {
                if prefs.s.haURL.isEmpty { withAnimation(.snappy) { editing.toggle() } } else { prefs.s.haURL = ""; Keychain.token = nil; home.configure(prefs) }
            }
            if editing {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add the Xiaomi Home integration in Home Assistant, then create a long-lived access token at the bottom of your Home Assistant profile’s Security tab.").font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    TextField("Address", text: $url, prompt: hint("homeassistant.local:8123")).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL).padding(.horizontal, 16).frame(height: 50).background(.white.opacity(0.12), in: .capsule)
                    SecureField("Access token", text: $token, prompt: hint("Access token")).padding(.horizontal, 16).frame(height: 50).background(.white.opacity(0.12), in: .capsule)
                    WideButton(title: "Connect", prominent: true) {
                        let t = token.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
                        prefs.s.haURL = url.isEmpty ? "homeassistant.local:8123" : url; Keychain.token = t; token = ""; withAnimation { editing = false }; home.configure(prefs)
                    }
                }.padding(.vertical, 6)
            }
            row("wand.and.stars", .purple, "Sample devices", "Try Hearth without a smart home", prefs.s.demo) { prefs.s.demo.toggle(); home.configure(prefs) }
        }
    }
    private func row(_ s: String, _ c: Color, _ t: String, _ u: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Press(kind: on ? .off : .on, action: f) {
            HStack(spacing: 14) {
                Image(systemName: s).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 46, height: 46).background(c.gradient, in: .rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(u).font(.subheadline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 0); Image(systemName: on ? "checkmark.circle.fill" : "plus.circle").font(.title2).contentTransition(.symbolEffect(.replace))
            }.frame(minHeight: 58)
        }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
