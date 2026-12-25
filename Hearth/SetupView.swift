import SwiftUI

struct SetupView: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(WeatherStore.self) private var weather
    @Environment(DayStore.self) private var day
    @State private var step = 0
    @State private var name = ""
    @State private var glow = false
    private let last = 6
    var body: some View {
        @Bindable var prefs = prefs
        ZStack {
            BackdropView(style: prefs.s.backdrop, weather: weather.now)
            VStack(spacing: 0) {
                HStack(spacing: 6) { ForEach(0...last, id: \.self) { Capsule().fill(.white.opacity($0 <= step ? 1 : 0.25)).frame(height: 5) } }.frame(maxWidth: 420).padding(.top, 16).padding(.horizontal, 26).opacity(step == 0 ? 0 : 1)
                GeometryReader { g in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) { content($prefs.s) }.frame(maxWidth: 520, alignment: .leading).padding(26).frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .center).id(step).transition(.push(from: .trailing))
                    }.scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
                }
                HStack(spacing: 10) {
                    if step > 0 { RoundButton(symbol: "chevron.left", label: "Back", size: 54) { withAnimation(.snappy) { step -= 1 } } }
                    WideButton(title: step == 0 ? "Get started" : step == last ? "Open \(prefs.s.homeName.isEmpty ? "Hearth" : prefs.s.homeName)" : "Continue", prominent: true) { next() }.disabled(step == 2 && prefs.s.people.isEmpty).opacity(step == 2 && prefs.s.people.isEmpty ? 0.45 : 1)
                }.frame(maxWidth: 520).padding(.horizontal, 26).padding(.bottom, 14)
            }
        }
        .onAppear { if let s = HearthApp.shot, s.hasPrefix("setup"), let n = Int(s.dropFirst(5)) { step = n } }
    }
    private func next() {
        if step == last {
            if prefs.s.homeName.isEmpty { prefs.s.homeName = "Home" }
            Touch.shared.play(.hold); Chime.shared.play(); UIApplication.shared.isIdleTimerDisabled = prefs.s.awake
            withAnimation(.easeInOut(duration: 0.6)) { prefs.s.setUp = true }
        } else { withAnimation(.snappy(duration: 0.45)) { step += 1 } }
    }
    private func head(_ s: String, _ t: String, _ u: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: s).font(.system(size: 50, weight: .semibold)).foregroundStyle(prefs.accent.gradient).frame(height: 62)
            Text(t).font(.system(size: 38, weight: .bold)); Text(u).font(.title3).foregroundStyle(.white.opacity(0.88))
        }
    }
    @ViewBuilder private func content(_ s: Binding<Prefs.Saved>) -> some View {
        switch step {
        case 0:
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "house.fill").font(.system(size: 96)).foregroundStyle(prefs.accent.gradient).shadow(color: prefs.accent.opacity(glow ? 0.9 : 0.25), radius: glow ? 50 : 18).onAppear { withAnimation(.easeInOut(duration: 2.2).repeatForever()) { glow = true } }
                Text("Welcome to Hearth").font(.system(size: 46, weight: .bold)); Text("One calm screen for your lights, your day and the people you live with.").font(.title3).foregroundStyle(.white.opacity(0.88))
            }
        case 1:
            head("signpost.right.fill", "Name your home", "It shows at the top of Controls.")
            TextField("Home", text: s.homeName).font(.title2).submitLabel(.done).padding(.horizontal, 20).frame(height: 60).glassEffect(.regular, in: .capsule)
        case 2:
            head("person.2.fill", "Who lives here?", "Add yourself first. Up to six people.")
            ForEach(prefs.s.people) { p in HStack(spacing: 14) { Avatar(person: p, size: 44); Text(p.name).font(.title3.weight(.semibold)); Spacer(); RoundButton(symbol: "xmark", label: "Remove \(p.name)", size: 44, kind: .off) { withAnimation { prefs.s.people.removeAll { $0.id == p.id }; if prefs.s.current == p.id { prefs.s.current = prefs.s.people.first?.id } } } } }
            if prefs.s.people.count < 6 { NameField(name: $name) }
        case 3:
            head("lightbulb.led.fill", "Connect your home", "Pick one or more. You can change this later in Settings.")
            ConnectView().card()
        case 4:
            head("calendar", "Weather and your day", "Hearth asks for each one, and you can say no.")
            WideButton(title: weather.now == nil ? "Use my location" : "Weather ready in \(weather.place)", symbol: weather.now == nil ? "location.fill" : "checkmark") { weather.useLocation() }
            WideButton(title: day.calendarOK ? "Calendar connected" : "Connect Calendar and Reminders", symbol: day.calendarOK ? "checkmark" : "calendar") { Task { await day.connect() } }
        case 5:
            head("paintpalette.fill", "Make it yours", "Hold the clock any time to change these.")
            Choice(items: ClockStyle.allCases.map { ($0, $0.title) }, value: s.clock); Choice(items: Backdrop.allCases.map { ($0, $0.title) }, value: s.backdrop); AccentPicker()
        default:
            head("hand.draw.fill", "Getting around", "Four moves, and that’s everything.")
            VStack(alignment: .leading, spacing: 18) {
                tip("arrow.left.and.right", "Swipe sideways", "Move between screens"); tip("arrow.down.right", "Pull down, top right", "Control panel")
                tip("arrow.right.to.line", "Swipe in from the left edge", "Go back, then to the clock"); tip("hand.tap.fill", "Swipe in and hold", "App Library")
            }.card()
        }
    }
    private func tip(_ s: String, _ t: String, _ u: String) -> some View { HStack(spacing: 16) { Image(systemName: s).font(.title2.weight(.semibold)).frame(width: 40); VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(u).foregroundStyle(.white.opacity(0.8)) } } }
}
