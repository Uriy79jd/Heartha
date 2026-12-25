import PhotosUI
import SwiftUI

struct FaceView: View {
    let face: FaceKind; let top: CGFloat
    var body: some View {
        switch face {
        case .clock: ClockFace()
        case .home: HomeView().padding(.top, top)
        case .calendar: CalendarView().padding(.top, top)
        case .weather: WeatherView(top: top)
        case .widgets: WidgetsFace().padding(.top, top)
        case .photos: PhotosView(top: top)
        case .cameras: CamerasView().padding(.top, top)
        }
    }
}

// MARK: Clock

struct ClockFace: View {
    @Environment(Hub.self) private var hub
    var body: some View {
        let resting = hub.stage.resting
        GeometryReader { g in
            HStack(spacing: 44) {
                TimelineView(.periodic(from: .now, by: 1)) { t in dial(t.date, CGSize(width: resting ? g.size.width : g.size.width * 0.62, height: g.size.height)) }.frame(maxWidth: .infinity, alignment: resting ? .center : .leading)
                if !resting { lines.frame(width: g.size.width * 0.33).transition(.opacity.combined(with: .offset(x: 30))) }
            }.frame(maxHeight: .infinity)
        }
        .padding(.top, 40).margins().contentShape(.rect)
        .onLongPressGesture(minimumDuration: 0.5) { Feel.play(.hold); hub.stage.show(.edit) }.accessibilityAction(named: "Edit screens") { hub.stage.show(.edit) }
    }
    @ViewBuilder private func dial(_ d: Date, _ room: CGSize) -> some View {
        let look = hub.settings.saved.clock
        if look == .hands { Hands(date: d).frame(width: min(room.width, room.height), height: min(room.width, room.height)) } else {
            let size = min(room.width * (look == .wide ? 0.31 : 0.4), room.height * 0.72)
            VStack(alignment: .leading, spacing: 0) {
                Text(Clock.time(d)).font(.system(size: size, weight: look == .serif ? .regular : .medium, design: look == .serif ? .serif : .default)).fontWidth(look == .wide ? .expanded : .standard).monospacedDigit().kerning(-size * 0.045).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                Text(Clock.date(d)).font(.title2).foregroundStyle(Color.quiet).padding(.leading, size * 0.05)
            }
        }
    }
    private var lines: some View {
        VStack(alignment: .leading, spacing: 28) {
            if let w = hub.sky.now { line(w.icon, "\(Degrees.text(w.degrees)), \(w.words.lowercased())", w.days.first.map { "High \(Degrees.text($0.high)), low \(Degrees.text($0.low))" } ?? "") { hub.stage.go(.weather) } }
            if let p = hub.day.next, !hub.settings.guest { line("calendar", p.title, p.start.formatted(date: .omitted, time: .shortened)) { hub.stage.go(.calendar) } }
            line("house", hub.house.summary, hub.settings.homeName) { hub.stage.go(.home) }
        }
    }
    private func line(_ icon: String, _ title: String, _ under: String, _ act: @escaping () -> Void) -> some View {
        Tap(act: act) { HStack(alignment: .firstTextBaseline, spacing: 16) { Image(systemName: icon).font(.title3).frame(width: 30); VStack(alignment: .leading, spacing: 3) { Text(title).font(.title3.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75); Text(under).secondary().lineLimit(1) }; Spacer(minLength: 0) } }
    }
}
struct Hands: View {
    let date: Date
    var body: some View {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date), m = Double(c.minute ?? 0), h = Double((c.hour ?? 0) % 12) + m / 60, s = Double(c.second ?? 0)
        GeometryReader { g in
            let r = min(g.size.width, g.size.height) / 2
            ZStack {
                ForEach(0..<12, id: \.self) { i in Capsule().fill(Color.ink.opacity(i % 3 == 0 ? 1 : 0.3)).frame(width: r * 0.022, height: r * (i % 3 == 0 ? 0.13 : 0.07)).offset(y: -r * 0.9).rotationEffect(.degrees(Double(i) * 30)) }
                hand(r * 0.05, r * 0.5, h * 30); hand(r * 0.032, r * 0.78, m * 6)
                Capsule().fill(.orange).frame(width: r * 0.012, height: r * 0.95).offset(y: -r * 0.36).rotationEffect(.degrees(s * 6)); Circle().fill(.orange).frame(width: r * 0.07)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityElement().accessibilityLabel(date.formatted(date: .omitted, time: .shortened))
    }
    private func hand(_ w: CGFloat, _ l: CGFloat, _ a: Double) -> some View { Capsule().fill(Color.ink).frame(width: w, height: l).offset(y: -l / 2).rotationEffect(.degrees(a)) }
}

// MARK: Home

/// The climate on its own, then the house in two calm rows. Scroll for the rest.
struct HomeView: View {
    @Environment(Hub.self) private var hub
    var body: some View {
        let all = hub.house.devices.filter { !hub.settings.saved.hidden.contains($0.id) }, climate = all.first { $0.kind == .climate }
        if all.isEmpty {
            Empty(icon: "house", title: "Connect your home", text: "Add Apple Home, or your Xiaomi devices through Home Assistant.") { Wide(title: "Connect", strong: true) { hub.stage.open(.settings) }.frame(width: 200) }
        } else {
            GeometryReader { g in
                let row = max(126, min(200, (g.size.height - 14) / 2))
                HStack(alignment: .top, spacing: 14) {
                    if let climate { ClimateTile(device: climate).frame(width: max(212, g.size.width * 0.3)).arrive() }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 14)], spacing: 14) {
                            ForEach(Array(all.filter { $0.id != climate?.id }.enumerated()), id: \.element.id) { i, d in DeviceTile(device: d).frame(height: row).arrive(i + 1) }
                            ForEach(hub.house.moods) { m in Tap(.on, act: { hub.house.start(m) }) { TileFace(icon: m.icon, title: m.name, under: "Scene") }.frame(height: row) }
                        }
                    }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).clipShape(.rect(cornerRadius: 30))
                }
            }.margins()
        }
    }
}
struct TileFace: View {
    let icon: String; let title: String; let under: String; var lit = false; var tint: Color = .ink; var small = false
    var body: some View {
        Group {
            if small { HStack(spacing: 12) { picture; words; Spacer(minLength: 0) }.padding(.horizontal, 16).frame(maxHeight: .infinity) }
            else { VStack(alignment: .leading, spacing: 0) { picture; Spacer(minLength: 0); words }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) }
        }.foregroundStyle(lit ? Color.paper : .ink).panel(small ? 24 : 30, lit ? .ink : small ? .raised : .surface)
    }
    private var picture: some View { Image(systemName: icon).font(.system(size: small ? 19 : 26, weight: .regular)).foregroundStyle(lit ? tint : .ink).contentTransition(.symbolEffect(.replace)).frame(height: small ? 24 : 30) }
    private var words: some View { VStack(alignment: .leading, spacing: 2) { Text(title).font(small ? .subheadline.weight(.semibold) : .headline).lineLimit(1).minimumScaleFactor(0.75); Text(under).font(small ? .footnote : .subheadline).opacity(0.62).lineLimit(1).contentTransition(.numericText()) } }
}
struct DeviceTile: View {
    let device: Device; var small = false
    @Environment(Hub.self) private var hub
    var body: some View {
        TileFace(icon: device.icon, title: device.name, under: device.state, lit: device.lit && device.answering, tint: device.tint, small: small).opacity(device.answering ? 1 : 0.5)
            .modifier(TapHold(tap: press, hold: details)).animation(.calm, value: device.on)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(device.name), \(device.room)").accessibilityValue(device.state).accessibilityAddTraits(.isButton).accessibilityAction(.default, press).accessibilityAction(named: "Details", details)
    }
    private func press() { if device.kind == .climate { details() } else { hub.house.press(device, guest: hub.settings.guest) } }
    private func details() { hub.stage.show(.device(device.id)) }
}
struct ClimateTile: View {
    let device: Device
    @Environment(Hub.self) private var hub
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(device.name).font(.headline).lineLimit(1); Text(device.state).secondary()
            Spacer(minLength: 0)
            Text(device.on ? (device.goal ?? device.inside).map(Degrees.text) ?? "Auto" : "Off").font(.numeral(104, .thin)).kerning(-6).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
            Spacer(minLength: 0)
            if device.goal != nil { HStack { Dot(icon: "minus", name: "Cooler") { hub.house.nudge(device, by: -1) }; Spacer(); Dot(icon: "plus", name: "Warmer") { hub.house.nudge(device, by: 1) } } }
        }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).panel().modifier(TapHold(tap: { Feel.play(.tap); details() }, hold: details)).animation(.calm, value: device.goal)
    }
    private func details() { hub.stage.show(.device(device.id)) }
}

// MARK: Calendar

struct CalendarView: View {
    @Environment(Hub.self) private var hub
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var month = Calendar.current.startOfDay(for: .now)
    private let cal = Calendar.current
    private var grid: [Date] {
        guard let m = cal.dateInterval(of: .month, for: month), let first = cal.dateInterval(of: .weekOfYear, for: m.start)?.start else { return [] }
        let days = cal.dateComponents([.day], from: first, to: m.end).day ?? 35, weeks = (days + 6) / 7
        return (0..<weeks * 7).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
    }
    var body: some View {
        if hub.settings.guest { Empty(icon: "lock", title: "Hidden from guests", text: "Choose who you are to see the calendar.") { Wide(title: "Choose person", strong: true) { hub.stage.show(.people) }.frame(width: 220) } }
        else if !hub.day.calendarOn { Empty(icon: "calendar", title: "Your calendar goes here", text: "Hearth reads Calendar and Reminders on this device. Nothing leaves it.") { Wide(title: "Connect", strong: true) { Task { await hub.day.allow() } }.frame(width: 200) } }
        else {
            HStack(alignment: .top, spacing: 40) {
                VStack(spacing: 8) {
                    HStack(spacing: 8) { Text(month.formatted(.dateTime.month(.wide))).font(.title.weight(.semibold)).contentTransition(.numericText()); Spacer(); Dot(icon: "chevron.left", name: "Previous month", size: 44) { turn(-1) }; Dot(icon: "chevron.right", name: "Next month", size: 44) { turn(1) } }
                    HStack(spacing: 0) { ForEach(0..<7, id: \.self) { i in Text(cal.veryShortStandaloneWeekdaySymbols[(i + cal.firstWeekday - 1) % 7]).font(.footnote.weight(.semibold)).foregroundStyle(Color.quiet).frame(maxWidth: .infinity) } }.accessibilityHidden(true)
                    GeometryReader { g in
                        let rows = CGFloat(max(1, grid.count / 7)), h = g.size.height / rows
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) { ForEach(grid, id: \.self) { cell($0, h) } }
                    }
                }.frame(maxWidth: .infinity)
                agenda.frame(maxWidth: .infinity)
            }.margins()
        }
    }
    private func turn(_ n: Int) { withAnimation(.calm) { month = cal.date(byAdding: .month, value: n, to: month) ?? month }; hub.day.look(at: month) }
    private func cell(_ d: Date, _ h: CGFloat) -> some View {
        let picked = cal.isDate(d, inSameDayAs: day), today = cal.isDateInToday(d), inside = cal.isDate(d, equalTo: month, toGranularity: .month), busy = !hub.day.on(d).isEmpty
        return Tap(.tick, act: { withAnimation(.calm) { day = d } }) {
            Text(d.formatted(.dateTime.day())).font(.body.weight(today || picked ? .bold : .regular)).foregroundStyle(picked ? Color.paper : today ? .red : inside ? .ink : .quiet.opacity(0.5)).frame(width: min(h, 40), height: min(h, 40)).background(picked ? Color.ink : .clear, in: .circle)
                .overlay(alignment: .bottom) { if busy && !picked { Circle().fill(Color.quiet).frame(width: 4, height: 4).offset(y: -2) } }.frame(maxWidth: .infinity).frame(height: h)
        }.accessibilityLabel(d.formatted(date: .complete, time: .omitted)).accessibilityAddTraits(picked ? .isSelected : [])
    }
    private var agenda: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text(cal.isDateInToday(day) ? "Today" : day.formatted(.dateTime.weekday(.wide).day())).font(.title3.weight(.semibold)); Spacer(); Dot(icon: "plus", name: "New event", size: 44) { hub.stage.show(.plan) } }
            let list = hub.day.on(day)
            if list.isEmpty { Text("Nothing planned").font(.title3).foregroundStyle(Color.quiet).padding(.top, 20) }
            ScrollView { VStack(spacing: 10) { ForEach(list) { p in PlanRow(plan: p) } } }.scrollIndicators(.hidden).clipShape(.rect(cornerRadius: 24))
        }
    }
}
struct PlanRow: View {
    let plan: Plan
    var body: some View {
        HStack(spacing: 16) {
            Capsule().fill(plan.color).frame(width: 4, height: 38)
            VStack(alignment: .leading, spacing: 2) { Text(plan.title).font(.headline).lineLimit(1); Text(plan.allDay ? "All day" : plan.start.formatted(date: .omitted, time: .shortened) + (plan.place.isEmpty ? "" : ", " + plan.place)).secondary().lineLimit(1) }; Spacer(minLength: 0)
        }.padding(.horizontal, 18).frame(minHeight: 70).panel(24)
    }
}

// MARK: Weather

struct WeatherView: View {
    var top: CGFloat = 0
    @Environment(Hub.self) private var hub
    var body: some View {
        let w = hub.sky.now
        ZStack {
            LinearGradient(colors: w?.sky ?? [Color(hex: 0x33475C), Color(hex: 0x84969F)], startPoint: .top, endPoint: .bottom)
            if let w { content(w).padding(.top, top) } else { Empty(icon: "cloud.sun", title: "Weather", text: hub.sky.trouble ?? "Getting the forecast") { if hub.sky.trouble != nil { Wide(title: "Use my location", strong: true) { hub.sky.locate() }.frame(width: 230); Wide(title: "Choose a city") { hub.stage.open(.settings) }.frame(width: 190) } } }
        }.environment(\.colorScheme, .dark).foregroundStyle(.white)
    }
    private func content(_ w: Outlook) -> some View {
        GeometryReader { g in
            HStack(alignment: .top, spacing: 36) {
                VStack(alignment: .leading, spacing: 2) {
                    Spacer(minLength: 0)
                    Text(Degrees.text(w.degrees)).font(.numeral(min(210, g.size.height * 0.62), .thin)).kerning(-10).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                    Text(w.words).font(.title.weight(.medium)); if let d = w.days.first { Text("High \(Degrees.text(d.high)), low \(Degrees.text(d.low))").font(.title3).opacity(0.75) }
                    Spacer(minLength: 0)
                    Link("Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!).font(.footnote).foregroundStyle(.white.opacity(0.7))
                }.frame(width: g.size.width * 0.38, alignment: .leading)
                ScrollView { VStack(alignment: .leading, spacing: 30) { hours(w); days(w); facts(w) }.padding(.vertical, 6) }.scrollIndicators(.hidden)
            }
        }.margins()
    }
    private func label(_ d: Date, _ z: TimeZone, _ f: Date.FormatStyle) -> String { var x = f; x.timeZone = z; return d.formatted(x) }
    private func hours(_ w: Outlook) -> some View {
        ScrollView(.horizontal) { HStack(spacing: 32) { ForEach(Array(w.hours.enumerated()), id: \.element.id) { i, h in VStack(spacing: 14) { Text(i == 0 ? "Now" : label(h.id, w.zone, .init().hour())).font(.subheadline).opacity(0.75); Image(systemName: Outlook.icon(h.code, h.day)).font(.title2).frame(height: 28); Text(Degrees.text(h.degrees)).font(.title3.weight(.medium)) } } } }.scrollIndicators(.hidden)
    }
    private func days(_ w: Outlook) -> some View {
        let low = w.days.map(\.low).min() ?? 0, high = w.days.map(\.high).max() ?? 1
        return VStack(spacing: 0) {
            ForEach(Array(w.days.enumerated()), id: \.element.id) { i, d in
                HStack(spacing: 16) {
                    Text(i == 0 ? "Today" : label(d.id, w.zone, .init().weekday(.abbreviated))).frame(width: 56, alignment: .leading); Image(systemName: Outlook.icon(d.code, true)).frame(width: 30)
                    Text(Degrees.text(d.low)).opacity(0.65).frame(width: 40, alignment: .trailing)
                    GeometryReader { g in let k = g.size.width / max(1, high - low); Capsule().fill(.white.opacity(0.2)).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: max(8, (d.high - d.low) * k)).offset(x: (d.low - low) * k) } }.frame(height: 5)
                    Text(Degrees.text(d.high)).frame(width: 40, alignment: .trailing)
                }.font(.title3).monospacedDigit().frame(height: 48)
            }
        }
    }
    private func facts(_ w: Outlook) -> some View {
        var f = [("Feels like", Degrees.text(w.feels)), ("Wind", w.breeze), ("Humidity", "\(w.humidity)%")]
        if let a = w.air { f.append(("Air quality", "\(a)")) }
        if let d = w.days.first { f += [("Sunrise", label(d.rise, w.zone, .init().hour().minute())), ("Sunset", label(d.set, w.zone, .init().hour().minute()))] }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 24) { ForEach(f, id: \.0) { x in VStack(alignment: .leading, spacing: 4) { Text(x.0).font(.subheadline).opacity(0.7); Text(x.1).font(.title2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8) } } }
    }
}

// MARK: Widgets

/// One large widget and two beside it. Hold one to change it.
struct WidgetsFace: View {
    @Environment(Hub.self) private var hub
    var body: some View { GeometryReader { g in HStack(spacing: 14) { slot(0).frame(width: (g.size.width - 14) * 0.55); VStack(spacing: 14) { slot(1); slot(2) } } }.margins() }
    @ViewBuilder private func slot(_ i: Int) -> some View {
        if hub.settings.saved.widgets.indices.contains(i) { WidgetView(kind: hub.settings.saved.widgets[i], large: i == 0).contextMenu { ForEach(WidgetKind.allCases) { k in Button(k.name) { Feel.play(.on); withAnimation(.calm) { hub.settings.saved.widgets[i] = k } } } }.arrive(i) }
    }
}
struct WidgetView: View {
    let kind: WidgetKind; let large: Bool
    @Environment(Hub.self) private var hub
    var body: some View {
        Tap(act: open) {
            VStack(alignment: .leading, spacing: large ? 6 : 2) {
                let c = facts
                Text(c.top).font(large ? .title3 : .subheadline).foregroundStyle(Color.quiet).lineLimit(1); Spacer(minLength: 0)
                Text(c.main).font(c.number ? .numeral(large ? 150 : 68, .thin) : large ? .system(size: 46, weight: .medium) : .title2.weight(.semibold)).kerning(c.number ? (large ? -8 : -3) : 0).lineLimit(c.number ? 1 : 2).minimumScaleFactor(0.5).multilineTextAlignment(.leading).contentTransition(.numericText())
                if !c.under.isEmpty { Text(c.under).font(large ? .title3 : .subheadline).foregroundStyle(Color.quiet).lineLimit(1) }
            }.padding(large ? 30 : 22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).panel(34)
        }
    }
    private func open() { hub.stage.open([.weather: .weather, .event: .calendar, .lights: .home, .climate: .home, .reminders: .reminders, .note: .notes, .song: .music, .timer: .timers][kind] ?? .calendar) }
    private var facts: (top: String, main: String, under: String, number: Bool) {
        let hide = hub.settings.guest
        switch kind {
        case .weather: if let w = hub.sky.now { return (hub.sky.place, Degrees.text(w.degrees), w.words, true) }; return ("Weather", "Set your location", "", false)
        case .event: if hide { return ("Next", "Hidden from guests", "", false) }; if let p = hub.day.next { return ("Next", p.title, p.start.formatted(date: .omitted, time: .shortened), false) }; return ("Next", "Nothing planned", "", false)
        case .lights: return ("Lights on", "\(hub.house.lightsOn)", large ? hub.settings.homeName : "", true)
        case .climate: if let c = hub.house.climate { return (c.name, c.on ? (c.goal ?? c.inside).map(Degrees.text) ?? "Auto" : "Off", large ? c.state : "", true) }; return ("Climate", "No thermostat", "", false)
        case .reminders: if hide { return ("Reminders", "Hidden from guests", "", false) }; let n = hub.day.todos.filter { !$0.done }.count; return ("Reminders", hub.day.todos.first { !$0.done }?.title ?? "All done", n > 1 ? "and \(n - 1) more" : "", false)
        case .note: if hide { return ("Notes", "Hidden from guests", "", false) }; let n = hub.notebook.ordered.first; return ("Notes", n?.heading ?? "Write the first one", n?.summary ?? "", false)
        case .song: return ("Music", hub.songs.song?.title ?? "Nothing playing", hub.songs.song?.artist ?? "", false)
        case .timer: if let c = hub.timers.first { return (c.name, countdown(c.left()), "", true) }; return ("Timers", "None running", "", false)
        case .clock: return (Clock.date(.now), Clock.time(.now), "", true)
        }
    }
}

// MARK: Photos and cameras

struct PhotosView: View {
    var top: CGFloat = 0
    @Environment(Hub.self) private var hub
    @State private var chosen: [PhotosPickerItem] = []
    @State private var adding = false
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let p = hub.pictures.current, !hub.settings.guest {
                Color.black.overlay { Image(uiImage: p).resizable().scaledToFill().id(p).transition(.opacity) }.clipped().overlay { LinearGradient(colors: [.black.opacity(0.25), .clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom) }.onTapGesture { Feel.play(.tap); withAnimation(.easeInOut(duration: 0.9)) { hub.pictures.next() } }
                HStack(alignment: .bottom) {
                    TimelineView(.periodic(from: .now, by: 1)) { t in VStack(alignment: .leading, spacing: 0) { Text(Clock.time(t.date)).font(.system(size: 120, weight: .medium)).kerning(-5).monospacedDigit(); Text(Clock.date(t.date)).font(.title2) } }.allowsHitTesting(false)
                    Spacer(); if !hub.stage.resting { picker { Image(systemName: "plus").font(.title3.weight(.medium)).frame(width: 52, height: 52).glassEffect(.regular.interactive(), in: .circle) } }
                }.margins().environment(\.colorScheme, .dark).foregroundStyle(.white)
            } else if hub.settings.guest { Empty(icon: "lock", title: "Hidden from guests", text: "Choose who you are to see photos.") { Wide(title: "Choose person", strong: true) { hub.stage.show(.people) }.frame(width: 220) }.padding(.top, top) }
            else { Empty(icon: "photo.on.rectangle", title: "Fill the display with a photo", text: "Pick a few you love. They change every half minute and stay on this device.") { picker { Text(adding ? "Adding" : "Choose photos").font(.headline).foregroundStyle(Color.paper).padding(.horizontal, 30).frame(height: 54).background(Color.ink, in: .capsule) } }.padding(.top, top) }
        }
        .onChange(of: chosen) { _, list in guard !list.isEmpty else { return }; adding = true; Task { for i in list { if let d = try? await i.loadTransferable(type: Data.self) { await hub.pictures.add(d) } }; chosen = []; adding = false } }
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(30)); if !Task.isCancelled { withAnimation(.easeInOut(duration: 1.8)) { hub.pictures.next() } } } }
    }
    private func picker<L: View>(@ViewBuilder _ label: () -> L) -> some View { let l = label(); return PhotosPicker(selection: $chosen, maxSelectionCount: 40, matching: .images) { l }.accessibilityLabel("Choose photos") }
}

struct CamerasView: View {
    @Environment(Hub.self) private var hub
    @State private var open: Lens?
    var body: some View {
        if hub.house.lenses.isEmpty { Empty(icon: "web.camera", title: "No cameras yet", text: "Cameras from Apple Home and Home Assistant appear here.") { Wide(title: "Connect", strong: true) { hub.stage.open(.settings) }.frame(width: 200) } }
        else if let o = open { CameraView(lens: o, live: true).margins().onTapGesture { Feel.play(.tap); withAnimation(.settle) { open = nil } } }
        else { Page { LazyVGrid(columns: [GridItem(.adaptive(minimum: hub.house.lenses.count > 4 ? 200 : 290), spacing: 14)], spacing: 14) { ForEach(hub.house.lenses.prefix(9)) { l in Tap(act: { withAnimation(.settle) { open = l } }) { CameraView(lens: l) } } } } }
    }
}
struct CameraView: View {
    let lens: Lens; var live = false
    @Environment(Hub.self) private var hub
    @State private var frame: UIImage?
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            if let (link, id) = House.split(lens.id), link == .apple, let c = (hub.house.source(.apple) as? AppleHome)?.cameras[id] { AppleCamera(camera: c, live: live) }
            else if let frame { Color.clear.overlay { Image(uiImage: frame).resizable().scaledToFill() } } else { ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity) }
            Text(lens.name).font(.headline).foregroundStyle(.white).shadow(radius: 5).padding(18)
        }.aspectRatio(16 / 9, contentMode: .fit).clipShape(.rect(cornerRadius: 30, style: .continuous)).frame(maxWidth: .infinity)
        .task { guard let (link, id) = House.split(lens.id), link == .assistant else { return }; while !Task.isCancelled { if let d = await (hub.house.source(.assistant) as? HomeAssistant)?.picture(id) { frame = UIImage(data: d) }; try? await Task.sleep(for: .seconds(live ? 1 : 10)) } }
    }
}
