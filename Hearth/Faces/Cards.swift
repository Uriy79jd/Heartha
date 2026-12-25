import SwiftUI

/// A widget. Wide sits in a row of apps, big takes two rows. The same ones stand beside the clock.
struct Card: View {
    let kind: WidgetKind; var big = false
    @Environment(Hub.self) private var hub
    private var hide: Bool { hub.settings.guest && [.event, .reminders, .note].contains(kind) }
    var body: some View {
        Group { if hide { line("lock.fill", .gray, kind.name, "Hidden from guests") } else if big { tall } else { wide } }
            .padding(big ? 16 : 14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background { if kind == .weather, let w = hub.sky.now { LinearGradient(colors: w.sky, startPoint: .top, endPoint: .bottom).clipShape(.rect(cornerRadius: 26, style: .continuous)) } }
            .foregroundStyle(kind == .weather && hub.sky.now != nil ? .white : Color.ink).environment(\.colorScheme, kind == .weather && hub.sky.now != nil ? .dark : scheme)
            .panel(26, press: true)
    }
    @Environment(\.colorScheme) private var scheme
    static func app(_ k: WidgetKind) -> AppKind { [.weather: .weather, .event: .calendar, .lights: .home, .climate: .home, .reminders: .reminders, .note: .notes, .song: .music, .timer: .timers][k] ?? .calendar }

    private func line(_ icon: String, _ tint: Color, _ title: String, _ under: String) -> some View {
        HStack(spacing: 12) { Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: 42, height: 42).background(tint.gradient, in: .circle); words(title, under); Spacer(minLength: 0) }
    }
    private func words(_ t: String, _ u: String) -> some View { VStack(alignment: .leading, spacing: 1) { Text(t).font(.headline).lineLimit(1).minimumScaleFactor(0.8); if !u.isEmpty { Text(u).font(.subheadline).opacity(0.75).lineLimit(1) } } }
    private var lit: [Device] { hub.house.lights.filter(\.on) }
    private var open: [Todo] { hub.day.todos.filter { !$0.done } }
    private var plans: [Plan] { hub.day.on(.now).filter { $0.allDay || $0.end > .now } }

    @ViewBuilder private var wide: some View {
        switch kind {
        case .weather: if let w = hub.sky.now { HStack(spacing: 12) { Text(Degrees.text(w.degrees)).font(.system(size: 42, weight: .light)).kerning(-1).fixedSize(); words(w.words, w.days.first.map { "H \(Degrees.text($0.high))  L \(Degrees.text($0.low))" } ?? hub.sky.place); Spacer(minLength: 0); Image(systemName: Outlook.icon(w.code, w.day)).font(.title2) } } else { line("cloud.sun.fill", .blue, "Weather", "Set your location") }
        case .event: if let p = hub.day.next { HStack(spacing: 12) { Capsule().fill(p.color).frame(width: 5, height: 42); words(p.title, p.allDay ? "All day" : p.start.formatted(date: .omitted, time: .shortened)); Spacer(minLength: 0) } } else { line("calendar", .red, "Nothing planned", Clock.date(.now)) }
        case .lights: HStack(spacing: 12) { Image(systemName: lit.isEmpty ? "lightbulb" : "lightbulb.fill").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: 42, height: 42).background((lit.isEmpty ? Color.gray : .orange).gradient, in: .circle); words(lit.isEmpty ? "Lights are off" : lit.count == 1 ? "1 light on" : "\(lit.count) lights on", lit.isEmpty ? hub.settings.homeName : lit.map(\.name).joined(separator: ", ")); Spacer(minLength: 0) }
        case .climate: if let c = hub.house.climate { HStack(spacing: 12) { Text(c.on ? (c.goal ?? c.inside).map(Degrees.text) ?? "Auto" : "Off").font(.system(size: 40, weight: .light)).fixedSize(); words(c.name, c.state); Spacer(minLength: 0) } } else { line("thermometer.medium", .orange, "Climate", "No thermostat") }
        case .reminders: line("checklist", .indigo, open.first?.title ?? "All done", open.count > 1 ? "and \(open.count - 1) more" : "Reminders")
        case .note: line("note.text", .yellow, hub.notebook.ordered.first?.heading ?? "Notes", hub.notebook.ordered.first?.summary ?? "Write the first one")
        case .song: HStack(spacing: 12) { Cover(song: hub.songs.song, radius: 12).frame(width: 52, height: 52); words(hub.songs.song?.title ?? "Glass Music", hub.songs.song?.artist ?? "Tap to play"); Spacer(minLength: 0) }
        case .timer: if let c = hub.timers.first { TimelineView(.periodic(from: .now, by: 0.5)) { t in HStack(spacing: 12) { ring(c, t.date, 44, 5); words(countdown(c.left(t.date)), c.name); Spacer(minLength: 0) }.monospacedDigit() } } else { line("timer", .orange, "Timers", "None running") }
        case .clock: TimelineView(.periodic(from: .now, by: 1)) { t in HStack(spacing: 14) { Text(Clock.time(t.date)).font(.system(size: 40, weight: .medium)).monospacedDigit().fixedSize(); Text(Clock.date(t.date)).font(.subheadline).opacity(0.75).lineLimit(2); Spacer(minLength: 0) } }
        }
    }
    private func ring(_ c: Countdown, _ d: Date, _ size: CGFloat, _ w: CGFloat) -> some View { Circle().stroke(Color.ink.opacity(0.15), lineWidth: w).overlay { Circle().trim(from: 0, to: c.left(d) / max(1, c.length)).stroke(.orange, style: StrokeStyle(lineWidth: w, lineCap: .round)).rotationEffect(.degrees(-90)) }.frame(width: size, height: size) }

    @ViewBuilder private var tall: some View {
        switch kind {
        case .weather:
            if let w = hub.sky.now {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) { VStack(alignment: .leading, spacing: -4) { Text(hub.sky.place).font(.headline).lineLimit(1); Text(Degrees.text(w.degrees)).font(.system(size: 60, weight: .light)).kerning(-2) }; Spacer(); Image(systemName: Outlook.icon(w.code, w.day)).font(.title) }
                    Text(w.words).font(.subheadline.weight(.medium)); Spacer(minLength: 4)
                    HStack { ForEach(Array(w.hours.prefix(5).enumerated()), id: \.element.id) { i, h in VStack(spacing: 5) { Text(i == 0 ? "Now" : hour(h.id, w.zone)).font(.caption2).opacity(0.8).fixedSize(); Image(systemName: Outlook.icon(h.code, h.day)).font(.footnote).frame(height: 15); Text(Degrees.text(h.degrees)).font(.footnote.weight(.semibold)) }.frame(maxWidth: .infinity) } }
                }
            } else { wide }
        case .event:
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text(Date.now.formatted(.dateTime.day())).font(.system(size: 44, weight: .medium)); Text(Date.now.formatted(.dateTime.weekday(.wide))).font(.headline).foregroundStyle(.red) }.frame(height: 42); Spacer(minLength: 0)
                if plans.isEmpty { Text("Nothing else today").font(.subheadline).opacity(0.75) }
                ForEach(plans.prefix(3)) { p in HStack(spacing: 9) { Capsule().fill(p.color).frame(width: 4, height: 28); VStack(alignment: .leading, spacing: 0) { Text(p.title).font(.subheadline.weight(.semibold)).lineLimit(1); Text(p.allDay ? "All day" : p.start.formatted(date: .omitted, time: .shortened)).font(.caption).opacity(0.7) } } }
            }
        case .lights:
            VStack(alignment: .leading, spacing: 8) {
                wide.frame(height: 44); Spacer(minLength: 0)
                HStack(spacing: 10) { ForEach(hub.house.lights.prefix(3)) { d in VStack(spacing: 5) { Dot(icon: d.icon, name: d.name, size: 52, on: d.on, feel: d.on ? .off : .on) { hub.house.press(d, guest: hub.settings.guest) }; Text(d.name).font(.caption2).lineLimit(1) }.frame(maxWidth: .infinity) } }
            }
        case .climate:
            VStack(alignment: .leading, spacing: 0) {
                if let c = hub.house.climate {
                    Text(c.name).font(.headline).lineLimit(1); Text(c.state).font(.subheadline).opacity(0.75); Spacer(minLength: 0); Text(c.on ? (c.goal ?? c.inside).map(Degrees.text) ?? "Auto" : "Off").font(.system(size: 58, weight: .light)).kerning(-2).contentTransition(.numericText()); Spacer(minLength: 0)
                    if c.goal != nil { HStack { Dot(icon: "minus", name: "Cooler", size: 42) { hub.house.nudge(c, by: -1) }; Dot(icon: "plus", name: "Warmer", size: 42) { hub.house.nudge(c, by: 1) } } }
                } else { wide }
            }
        case .reminders:
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("Reminders").font(.headline); Spacer(); Text("\(open.count)").font(.title2.weight(.semibold)) }; Spacer(minLength: 0); if open.isEmpty { Text("All done").opacity(0.75) }
                ForEach(open.prefix(3)) { t in Tap(.on, act: { withAnimation(.calm) { hub.day.flip(t) } }) { HStack(spacing: 10) { Image(systemName: "circle").font(.title3); Text(t.title).font(.subheadline.weight(.medium)).lineLimit(1); Spacer(minLength: 0) }.frame(minHeight: 34) } }
            }
        case .note:
            VStack(alignment: .leading, spacing: 6) {
                if let n = hub.notebook.ordered.first { Text(n.heading).font(.headline).lineLimit(1); if !n.text.isEmpty { Text(n.text).font(.subheadline).opacity(0.85).lineLimit(n.lines.isEmpty ? 7 : 2) }; ForEach(n.lines.prefix(4)) { l in HStack(spacing: 8) { Image(systemName: l.done ? "checkmark.circle.fill" : "circle"); Text(l.text).lineLimit(1).strikethrough(l.done) }.font(.subheadline).opacity(l.done ? 0.6 : 1) }; Spacer(minLength: 0) } else { wide }
            }
        case .song: VStack(alignment: .leading, spacing: 10) { Cover(song: hub.songs.song, radius: 16).frame(maxHeight: .infinity); words(hub.songs.song?.title ?? "Glass Music", hub.songs.song?.artist ?? "Tap to play") }
        case .timer:
            if let c = hub.timers.first { TimelineView(.periodic(from: .now, by: 0.5)) { t in ring(c, t.date, 130, 11).overlay { VStack(spacing: 0) { Text(countdown(c.left(t.date))).font(.title.weight(.medium)).monospacedDigit(); Text(c.name).font(.caption).opacity(0.7) } }.frame(maxWidth: .infinity, maxHeight: .infinity) } }
            else { VStack(alignment: .leading, spacing: 8) { Text("Start a timer").font(.headline); Spacer(minLength: 0); ForEach([5, 10], id: \.self) { m in Wide(title: "\(m) minutes") { withAnimation(.settle) { hub.timers.start(Double(m)) } } } } }
        case .clock: TimelineView(.periodic(from: .now, by: 1)) { t in Hands(date: t.date).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
    }
    private func hour(_ d: Date, _ z: TimeZone) -> String { var f = Date.FormatStyle().hour(); f.timeZone = z; return d.formatted(f) }
}
