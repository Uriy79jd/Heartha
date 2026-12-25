import SwiftUI

/// Setup: words on the left, one thing to do on the right.
struct Welcome: View {
    @Environment(Hub.self) private var hub
    @State private var step = 0
    @State private var name = ""
    @State private var lit = false
    private let words: [(String, String)] = [("Welcome to Hearth", "A calm place for your home, your day and your people."), ("Name your home", "You’ll see it at the top of Home."), ("Who lives here?", "Add yourself first. Up to six people."), ("Connect your home", "Choose one, or all of them. You can change this later."), ("Your day", "Hearth asks before it reads anything."), ("Choose a clock", "Hold the clock any time to change it."), ("Five moves", "That’s all there is to learn.")]
    var body: some View {
        GeometryReader { g in
            let e = g.safeAreaInsets
            ZStack {
                Wallpaper()
                HStack(spacing: 50) {
                    VStack(alignment: .leading, spacing: 12) {
                        Spacer(minLength: 0)
                        if step == 0 { Image(systemName: "house").font(.system(size: 78, weight: .thin)).padding(.bottom, 10).opacity(lit ? 1 : 0.35).onAppear { withAnimation(.easeInOut(duration: 2.4).repeatForever()) { lit = true } } }
                        VStack(alignment: .leading, spacing: 10) { Text(words[step].0).font(.system(size: step == 0 ? 54 : 44, weight: .semibold)).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true); Text(words[step].1).font(.title2).foregroundStyle(Color.quiet).fixedSize(horizontal: false, vertical: true) }.id(step).transition(.opacity.combined(with: .offset(y: 14)))
                        Spacer(minLength: 0)
                        HStack(spacing: 12) {
                            if step > 0 { Dot(icon: "chevron.left", name: "Back", size: 56) { withAnimation(.settle) { step -= 1 } } }
                            Wide(title: step == 0 ? "Set up" : step == words.count - 1 ? "Open Hearth" : "Continue", strong: true) { advance() }.frame(width: 210).disabled(blocked).opacity(blocked ? 0.35 : 1)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if step > 0 { GeometryReader { r in ScrollView { VStack(alignment: .leading, spacing: 16) { work }.frame(maxWidth: .infinity, minHeight: r.size.height, alignment: .leading) }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize) }.id(step).transition(.opacity.combined(with: .offset(x: 40))).frame(maxWidth: .infinity) }
                }.padding(.top, max(28, e.top)).margins()
            }.environment(\.edges, e).frame(width: g.size.width + e.leading + e.trailing, height: g.size.height + e.top + e.bottom).ignoresSafeArea(.container)
        }.onAppear { if let s = Demo.scene, s.hasPrefix("welcome"), let n = Int(s.dropFirst(7).prefix(1)) { step = n } }
    }
    private var blocked: Bool { step == 2 && hub.settings.saved.people.isEmpty }
    private func advance() { if step < words.count - 1 { withAnimation(.settle) { step += 1 } } else { Feel.play(.hold); Bell.ring(); UIApplication.shared.isIdleTimerDisabled = hub.settings.saved.stayAwake; withAnimation(.easeInOut(duration: 0.8)) { hub.settings.saved.ready = true } } }
    @ViewBuilder private var work: some View {
        @Bindable var s = hub.settings
        switch step {
        case 1: Field(hint: "Home", text: $s.saved.homeName)
        case 2:
            ForEach(s.saved.people) { p in HStack(spacing: 16) { Face(person: p, size: 48); Text(p.name).font(.title3.weight(.medium)); Spacer(); Dot(icon: "xmark", name: "Remove \(p.name)", size: 44, feel: .off) { withAnimation(.calm) { s.remove(p) } } } }
            if s.saved.people.count < 6 { HStack(spacing: 10) { Field(hint: "First name", text: $name, submit: add); Dot(icon: "plus", name: "Add person", size: 56, feel: .on, act: add) } }
        case 3: Links().padding(.horizontal, 22).padding(.vertical, 10).panel(34)
        case 4:
            Wide(title: hub.sky.now == nil ? "Allow location for weather" : "Weather is ready", icon: hub.sky.now == nil ? "location" : "checkmark") { hub.sky.locate() }
            Wide(title: hub.day.calendarOn ? "Calendar is connected" : "Allow Calendar and Reminders", icon: hub.day.calendarOn ? "checkmark" : "calendar") { Task { await hub.day.allow() } }
        case 5:
            TimelineView(.everyMinute) { t in Group { if s.saved.clock == .hands { Hands(date: t.date).frame(height: 150) } else { Text(Clock.time(t.date)).font(.system(size: 120, weight: s.saved.clock == .serif ? .regular : .medium, design: s.saved.clock == .serif ? .serif : .default)).fontWidth(s.saved.clock == .wide ? .expanded : .standard).kerning(-5).lineLimit(1).minimumScaleFactor(0.5) } }.frame(maxWidth: .infinity, minHeight: 150, alignment: .leading) }
            Pick(options: ClockLook.allCases.map { ($0, $0.name) }, value: $s.saved.clock); Pick(options: Appearance.allCases.map { ($0, $0.name) }, value: $s.saved.appearance)
        default:
            VStack(alignment: .leading, spacing: 14) { move("arrow.left.and.right", "Swipe sideways", "Change screens"); move("arrow.up", "Swipe up from the bottom", "All apps, or out of one"); move("arrow.down.right", "Pull down, top right", "Controls"); move("arrow.down", "Pull down, middle", "Ask Hearth"); move("arrow.right.to.line", "In from the left edge", "Back. Hold for all apps") }.padding(24).frame(maxWidth: .infinity, alignment: .leading).panel(34)
        }
    }
    private func add() { Feel.play(.on); withAnimation(.calm) { hub.settings.add(name) }; name = "" }
    private func move(_ i: String, _ t: String, _ u: String) -> some View { HStack(spacing: 20) { Image(systemName: i).font(.title2).frame(width: 34); VStack(alignment: .leading, spacing: 1) { Text(t).font(.headline); Text(u).secondary() } } }
}
