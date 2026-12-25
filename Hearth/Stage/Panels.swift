import SwiftUI

/// Pulled down from the top right: the song, light and sound, four devices, and a row of buttons.
struct ControlPanel: View {
    @Environment(Hub.self) private var hub
    @State private var light = Double(UIScreen.main.brightness)
    @State private var push: CGFloat = 0
    var body: some View {
        let near = Array(hub.house.devices.filter { !hub.settings.saved.hidden.contains($0.id) && $0.kind != .climate }.prefix(4))
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                song
                VStack(spacing: 12) {
                    Track(value: $light, icon: "sun.max", name: "Brightness", height: 58).onChange(of: light) { _, v in UIScreen.main.brightness = v }
                    HStack(spacing: 14) { Image(systemName: "speaker.wave.2").font(.title3.weight(.medium)); Volume().frame(height: 32) }.padding(.horizontal, 22).frame(height: 58).background(Color.raised, in: .capsule)
                }
            }.frame(height: 128).arrive()
            if !near.isEmpty { HStack(spacing: 10) { ForEach(near) { DeviceTile(device: $0, small: true) } }.frame(height: 72).arrive(2) }
            HStack {
                Dot(icon: "moon", name: "Quiet", size: 56, on: !hub.settings.saved.sound) { hub.settings.saved.sound.toggle(); Feel.sound = hub.settings.saved.sound }; Spacer()
                Dot(icon: "lightbulb.slash", name: "Lights off", size: 56, feel: .off) { hub.house.lightsOff() }; Spacer()
                Dot(icon: "sparkle.magnifyingglass", name: "Ask", size: 56) { hub.stage.open(.ask, from: .topTrailing) }; Spacer()
                Dot(icon: "rectangle.inset.filled", name: "Rest the display", size: 56) { withAnimation(.easeInOut(duration: 1)) { hub.stage.panel = false; hub.stage.app = nil; hub.stage.face = .clock; hub.stage.resting = true } }; Spacer()
                Dot(icon: "slider.horizontal.3", name: "Edit screens", size: 56) { hub.stage.show(.edit) }; Spacer()
                Dot(icon: "gearshape", name: "Settings", size: 56) { hub.stage.open(.settings, from: .topTrailing) }
            }.padding(.horizontal, 6).arrive(4)
        }
        .padding(20).background { RoundedRectangle(cornerRadius: 46, style: .continuous).fill(Color.surface).shadow(color: .black.opacity(0.28), radius: 40, y: 16) }
        .offset(y: min(0, push)).gesture(DragGesture(minimumDistance: 12).onChanged { push = $0.translation.height }.onEnded { d in if d.translation.height < -50 { hub.stage.back() }; withAnimation(.settle) { push = 0 } })
    }
    private var song: some View {
        let s = hub.songs.song
        return Tap(act: { hub.stage.open(.music, from: .topTrailing) }) {
            HStack(spacing: 16) {
                Cover(song: s, radius: 18).frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 4) { Text(s?.title ?? "Music").font(.title3.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.8); Text(s?.artist ?? "Nothing playing").secondary().lineLimit(1) }; Spacer(minLength: 0)
                if s != nil { Dot(icon: hub.songs.playing && hub.songs.glass == nil ? "pause.fill" : "play.fill", name: "Play or pause", size: 54, on: true) { hub.songs.toggle() } }
            }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).panel(30, .raised)
        }
    }
}

struct SidePanel: View {
    let side: Stage.Side
    @Environment(Hub.self) private var hub
    @State private var push: CGFloat = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 3) { Text(title.0).font(.title.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7); if !title.1.isEmpty { Text(title.1).secondary().fixedSize(horizontal: false, vertical: true) } }; Spacer(); Dot(icon: "xmark", name: "Close", size: 46) { hub.stage.back() } }.padding(28).padding(.bottom, -10)
            ScrollView { VStack(alignment: .leading, spacing: 18) { content }.padding(.horizontal, 28).padding(.vertical, 6).padding(.bottom, 24) }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }
        .clipShape(.rect(cornerRadius: 42)).background { RoundedRectangle(cornerRadius: 42, style: .continuous).fill(Color.surface).shadow(color: .black.opacity(0.28), radius: 40, y: 10) }.offset(x: max(0, push))
        .gesture(DragGesture(minimumDistance: 20).onChanged { if $0.translation.width > abs($0.translation.height) { push = $0.translation.width } }.onEnded { d in if d.translation.width > 90 { hub.stage.back() }; withAnimation(.settle) { push = 0 } })
    }
    private var device: Device? { if case .device(let id) = side { hub.house.devices.first { $0.id == id } } else { nil } }
    private var title: (String, String) {
        switch side {
        case .device: (device?.name ?? "Device", device.map { "\($0.room), \($0.state.lowercased())" } ?? "It may have been removed")
        case .people: ("Who’s here?", "Guests can use lights, music and weather.")
        case .edit: ("Edit screens", "")
        case .plan: ("New event", "")
        }
    }
    @ViewBuilder private var content: some View {
        switch side { case .device: if let device { DeviceDetail(device: device) }; case .people: PeopleList(); case .edit: ScreenEditor(); case .plan: NewPlan() }
    }
}

struct DeviceDetail: View {
    let device: Device
    @Environment(Hub.self) private var hub
    private func bind(_ get: @escaping (Device) -> Double, _ order: @escaping (Double) -> Order) -> Binding<Double> { let id = device.id; return Binding(get: { hub.house.devices.first { $0.id == id }.map(get) ?? 0 }, set: { hub.house.send(order($0), to: id) }) }
    var body: some View {
        if device.kind == .climate {
            if let g = device.goal {
                Text(device.on ? Degrees.text(g) : "Off").font(.numeral(110, .thin)).kerning(-6).contentTransition(.numericText()).frame(maxWidth: .infinity).animation(.calm, value: g)
                Track(value: bind({ min(1, max(0, (($0.goal ?? 20) - 10) / 20)) }, { .goal(10 + $0 * 20) }), icon: "thermometer.medium", name: "Temperature", height: 72, steps: Degrees.fahrenheit ? 36 : 40, paint: LinearGradient(colors: [Color(hex: 0x5AA0D8), Color(hex: 0xE9B06A), Color(hex: 0xD9593D)], startPoint: .leading, endPoint: .trailing))
            }
        } else if device.level != nil { Track(value: bind({ $0.on ? $0.level ?? 0 : 0 }, { .level($0) }), icon: device.icon, name: device.kind == .light ? "Brightness" : device.kind == .cover ? "Open" : "Speed", height: 92) }
        if device.warmth != nil { Track(value: bind({ $0.warmth ?? 0.5 }, { .warmth($0) }), icon: "", name: "Warm to cool", height: 72, paint: LinearGradient(colors: [Color(hex: 0xF0A552), Color(hex: 0xFBE6C4), Color(hex: 0xBDD6F2)], startPoint: .leading, endPoint: .trailing)) }
        Wide(title: device.verb, icon: device.icon, strong: true) { hub.house.press(device, guest: hub.settings.guest) }
        if let m = device.maker { Text("Made by \(m)").secondary() }
    }
}

struct PeopleList: View {
    @Environment(Hub.self) private var hub
    @State private var name = ""
    var body: some View {
        VStack(spacing: 6) {
            ForEach(hub.settings.saved.people) { p in row(p).contextMenu { Button("Remove \(p.name)", systemImage: "trash", role: .destructive) { withAnimation(.calm) { hub.settings.remove(p) } } } }
            row(nil)
        }
        if hub.settings.saved.people.count < 6 { Field(hint: "Add a name", text: $name) { Feel.play(.on); withAnimation(.calm) { hub.settings.add(name) }; name = "" } }
    }
    private func row(_ p: Person?) -> some View { Tap(act: { hub.settings.saved.here = p?.id; hub.stage.back() }) { HStack(spacing: 16) { Face(person: p, size: 46); Text(p?.name ?? "Guest").font(.title3.weight(.medium)); Spacer(); if hub.settings.saved.here == p?.id { Image(systemName: "checkmark").font(.headline) } }.frame(minHeight: 60) } }
}

struct ScreenEditor: View {
    @Environment(Hub.self) private var hub
    var body: some View {
        @Bindable var s = hub.settings
        Text("Clock").font(.headline); Pick(options: ClockLook.allCases.map { ($0, $0.name) }, value: $s.saved.clock)
        Text("Appearance").font(.headline); Pick(options: Appearance.allCases.map { ($0, $0.name) }, value: $s.saved.appearance)
        Text("Screens").font(.headline)
        VStack(spacing: 2) { ForEach(s.saved.faces + FaceKind.allCases.filter { !s.saved.faces.contains($0) }) { f in row(f) } }
        Text("Widgets").font(.headline)
        ForEach(0..<3, id: \.self) { i in HStack { Text(["Large", "Top", "Bottom"][i]); Spacer(); Menu { ForEach(WidgetKind.allCases) { k in Button(k.name) { Feel.play(.on); s.saved.widgets[i] = k } } } label: { Text(s.saved.widgets[i].name).font(.headline).padding(.horizontal, 20).frame(height: 46).background(Color.raised, in: .capsule) } } }
        if !hub.house.devices.isEmpty { Text("In Home").font(.headline); ForEach(hub.house.devices) { d in Toggle(isOn: Binding(get: { !s.saved.hidden.contains(d.id) }, set: { on in Feel.play(on ? .on : .off); if on { s.saved.hidden.remove(d.id) } else { s.saved.hidden.insert(d.id) } })) { Text(d.name) }.tint(.green).frame(minHeight: 44) } }
    }
    private func row(_ f: FaceKind) -> some View {
        let at = hub.settings.saved.faces.firstIndex(of: f), last = hub.settings.saved.faces.count - 1
        return HStack(spacing: 4) {
            Image(systemName: f.icon).frame(width: 34, alignment: .leading); Text(f.name).lineLimit(1); Spacer()
            if let at { step("chevron.up", "Move \(f.name) earlier", at > 0) { swap(at, at - 1) }; step("chevron.down", "Move \(f.name) later", at < last) { swap(at, at + 1) } }
            if f != .clock { Toggle(f.name, isOn: Binding(get: { at != nil }, set: { on in Feel.play(on ? .on : .off); withAnimation(.calm) { if on { hub.settings.saved.faces.append(f) } else { hub.settings.saved.faces.removeAll { $0 == f } } } })).labelsHidden().tint(.green) } else { Color.clear.frame(width: 52, height: 1) }
        }.frame(minHeight: 50)
    }
    private func step(_ icon: String, _ name: String, _ can: Bool, _ act: @escaping () -> Void) -> some View { Tap(.tick, act: act) { Image(systemName: icon).font(.subheadline.weight(.semibold)).frame(width: 42, height: 46).opacity(can ? 1 : 0.2) }.disabled(!can).accessibilityLabel(name) }
    private func swap(_ a: Int, _ b: Int) { withAnimation(.calm) { hub.settings.saved.faces.swapAt(a, b) } }
}

struct NewPlan: View {
    @Environment(Hub.self) private var hub
    @State private var title = ""
    @State private var when = Calendar.current.date(bySetting: .minute, value: 0, of: .now.addingTimeInterval(3600)) ?? .now
    var body: some View {
        Field(hint: "What’s happening?", text: $title)
        DatePicker("Starts", selection: $when).font(.title3).tint(.red).frame(minHeight: 50)
        Wide(title: "Add", strong: true) { let t = title.trimmingCharacters(in: .whitespaces); guard !t.isEmpty else { return }; hub.house.notice = hub.day.addPlan(t, at: when) ? "Added to Calendar" : "Connect Calendar first"; hub.stage.back() }
    }
}
