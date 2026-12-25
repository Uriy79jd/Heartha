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
                HStack(alignment: .center, spacing: 34) {
                    lead.id(step).transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity)).frame(maxWidth: .infinity, alignment: .leading)
                    if step > 0 {
                        GeometryReader { g in
                            ScrollView { VStack(alignment: .leading, spacing: 12) { content($prefs.s) }.frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .leading) }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).scrollClipDisabled().scrollDismissesKeyboard(.interactively)
                        }.id(step).transition(.push(from: .trailing)).frame(maxWidth: .infinity)
                    }
                }.padding(.horizontal, 26).frame(maxWidth: 1000).frame(maxHeight: .infinity)
                HStack(spacing: 10) {
                    if step > 0 { RoundButton(symbol: "chevron.left", label: "Back", size: 54) { withAnimation(.snappy) { step -= 1 } } }
                    WideButton(title: step == 0 ? "Get started" : step == last ? "Open \(prefs.s.homeName.isEmpty ? "Hearth" : prefs.s.homeName)" : "Continue", prominent: true) { next() }.disabled(step == 2 && prefs.s.people.isEmpty).opacity(step == 2 && prefs.s.people.isEmpty ? 0.45 : 1)
                }.frame(maxWidth: 420).padding(.horizontal, 26).padding(.bottom, 10)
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
    private var lead: some View {
        let t: (String, String, String) = [("house.fill", "Welcome to Hearth", "One calm screen for your lights, your day and the people you live with."), ("signpost.right.fill", "Name your home", "It shows on the clock."), ("person.2.fill", "Who lives here?", "Add yourself first. Up to six people."), ("lightbulb.led.fill", "Connect your home", "Pick one or more. You can change this later in Settings."), ("calendar", "Weather and your day", "Hearth asks for each one, and you can say no."), ("paintpalette.fill", "Make it yours", "Hold the clock any time to change these."), ("hand.draw.fill", "Getting around", "A few moves, and that’s everything.")][step]
        return VStack(alignment: .leading, spacing: 10) {
            Image(systemName: t.0).font(.system(size: step == 0 ? 80 : 48, weight: .semibold)).foregroundStyle(prefs.accent.gradient).shadow(color: prefs.accent.opacity(glow ? 0.8 : 0.2), radius: glow ? 40 : 14).symbolEffect(.bounce, value: step).onAppear { withAnimation(.easeInOut(duration: 2.2).repeatForever()) { glow = true } }
            Text(t.1).font(.system(size: step == 0 ? 46 : 36, weight: .bold)).fixedSize(horizontal: false, vertical: true); Text(t.2).font(.title3).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder private func content(_ s: Binding<Prefs.Saved>) -> some View {
        switch step {
        case 1:
            TextField("Home", text: s.homeName).font(.title2).submitLabel(.done).padding(.horizontal, 20).frame(height: 60).glassEffect(.regular, in: .capsule)
        case 2:
            ForEach(prefs.s.people) { p in HStack(spacing: 14) { Avatar(person: p, size: 44); Text(p.name).font(.title3.weight(.semibold)); Spacer(); RoundButton(symbol: "xmark", label: "Remove \(p.name)", size: 44, kind: .off) { withAnimation { prefs.s.people.removeAll { $0.id == p.id }; if prefs.s.current == p.id { prefs.s.current = prefs.s.people.first?.id } } } } }
            if prefs.s.people.count < 6 { NameField(name: $name) }
        case 3:
            ConnectView().card()
        case 4:
            WideButton(title: weather.now == nil ? "Use my location" : "Weather ready in \(weather.place)", symbol: weather.now == nil ? "location.fill" : "checkmark") { weather.useLocation() }
            WideButton(title: day.calendarOK ? "Calendar connected" : "Connect Calendar and Reminders", symbol: day.calendarOK ? "checkmark" : "calendar") { Task { await day.connect() } }
        case 5:
            Choice(items: ClockStyle.allCases.map { ($0, $0.title) }, value: s.clock); Choice(items: Backdrop.allCases.map { ($0, $0.title) }, value: s.backdrop); AccentPicker()
        default:
            VStack(alignment: .leading, spacing: 7) {
                tip("arrow.left.and.right", "Swipe sideways", "Move between screens"); tip("arrow.down.right", "Pull down, top right", "Control panel")
                tip("arrow.up", "Swipe up from the bottom", "All your apps"); tip("arrow.right.to.line", "Swipe in from the left edge", "Go back. Hold there for apps"); tip("arrow.down", "Pull down from the middle", "Ask Hearth")
            }.card()
        }
    }
    private func tip(_ s: String, _ t: String, _ u: String) -> some View { HStack(spacing: 16) { Image(systemName: s).font(.title2.weight(.semibold)).frame(width: 40); VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(u).font(.subheadline).foregroundStyle(.white.opacity(0.8)) } } }
}
