import SwiftUI

struct RemindersApp: View {
    @Environment(Hub.self) private var hub
    @State private var text = ""
    var body: some View {
        if hub.settings.guest { Empty(icon: "lock", title: "Hidden from guests", text: "Choose who you are to see reminders.") { Wide(title: "Choose person", strong: true) { hub.stage.show(.people) }.frame(width: 220) } }
        else if !hub.day.remindersOn { Empty(icon: "checklist", title: "Your reminders go here", text: "Check things off from across the kitchen.") { Wide(title: "Connect", strong: true) { Task { await hub.day.allow() } }.frame(width: 200) } }
        else {
            Page(width: 760) {
                Field(hint: "Add a reminder", text: $text) { let t = text.trimmingCharacters(in: .whitespaces); if !t.isEmpty, hub.day.addTodo(t) { Feel.play(.on); text = "" } }
                VStack(spacing: 0) { ForEach(hub.day.todos) { t in Tap(t.done ? .off : .on, act: { withAnimation(.calm) { hub.day.flip(t) } }) { HStack(spacing: 18) { Image(systemName: t.done ? "checkmark.circle.fill" : "circle").font(.title).foregroundStyle(t.done ? Color.quiet : .ink).contentTransition(.symbolEffect(.replace)); Text(t.title).font(.title3).strikethrough(t.done).foregroundStyle(t.done ? Color.quiet : .ink).multilineTextAlignment(.leading); Spacer(minLength: 0) }.frame(minHeight: 60) } } }
            }
        }
    }
}

struct TimersApp: View {
    @Environment(Hub.self) private var hub
    @State private var spot = 5.0 / 60
    private var minutes: Int { max(1, Int((spot * 60).rounded())) }
    var body: some View {
        HStack(spacing: 48) {
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(minutes)").font(.numeral(130, .thin)).kerning(-6).contentTransition(.numericText()); Text(minutes == 1 ? "minute" : "minutes").font(.title2).foregroundStyle(Color.quiet) }.frame(height: 116)
                Track(value: $spot, icon: "", name: "Minutes", height: 60, steps: 60)
                Wide(title: "Start", strong: true) { withAnimation(.settle) { hub.timers.start(Double(minutes)) } }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity)
            Group {
                if hub.timers.all.isEmpty { VStack(spacing: 14) { ForEach([1, 5, 10, 20], id: \.self) { m in Tap(.on, act: { withAnimation(.settle) { hub.timers.start(Double(m)) } }) { HStack { Text(m == 1 ? "1 minute" : "\(m) minutes").font(.title3.weight(.medium)); Spacer(); Image(systemName: "play.fill") }.padding(.horizontal, 26).frame(minHeight: 60).panel(30, press: true) } } } }
                else { ScrollView { VStack(spacing: 14) { ForEach(hub.timers.all) { c in row(c) } } }.scrollIndicators(.hidden) }
            }.frame(maxWidth: .infinity)
        }.margins()
    }
    private func row(_ c: Countdown) -> some View {
        HStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 0.25)) { t in VStack(alignment: .leading, spacing: 0) { Text(countdown(c.left(t.date))).font(.numeral(58, .thin)).monospacedDigit().kerning(-2).lineLimit(1).minimumScaleFactor(0.6); Text(c.name).secondary(); Capsule().fill(Color.raised).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(Color.ink).frame(width: g.size.width * c.left(t.date) / max(1, c.length)) } }.frame(height: 4).padding(.top, 12) } }
            Dot(icon: c.held == nil ? "pause.fill" : "play.fill", name: "Pause or resume") { hub.timers.hold(c) }; Dot(icon: "xmark", name: "Cancel timer", feel: .off) { withAnimation(.settle) { hub.timers.stop(c) } }
        }.padding(22).panel()
    }
}

struct Recipe: Identifiable {
    let id: String; let time: String; let shade: UInt32; let icon: String; let needs: [String]; let steps: [(String, Double)]
    static let all = [
        Recipe(id: "Lemony white bean soup", time: "35 minutes, serves 4", shade: 0xE9B23C, icon: "cup.and.heat.waves", needs: ["2 tbsp olive oil", "1 onion, diced", "3 garlic cloves, sliced", "2 cans white beans, drained", "4 cups vegetable stock", "4 handfuls of kale", "1 lemon", "Salt and pepper"], steps: [("Warm the oil over medium heat. Cook the onion with a pinch of salt until soft.", 8), ("Stir in the garlic until it smells good.", 1), ("Add the beans and stock. Simmer gently.", 15), ("Mash a third of the beans against the pot, then add the kale.", 4), ("Squeeze in the lemon, season and serve.", 0)]),
        Recipe(id: "Buttermilk pancakes", time: "25 minutes, serves 3", shade: 0xD9824A, icon: "frying.pan", needs: ["1½ cups flour", "2 tbsp sugar", "1½ tsp baking powder", "½ tsp baking soda", "½ tsp salt", "1½ cups buttermilk", "1 egg", "3 tbsp melted butter"], steps: [("Whisk the dry ingredients in a wide bowl.", 0), ("Whisk the buttermilk, egg and butter, then fold into the dry mix. Lumps are fine.", 0), ("Rest the batter while the pan heats over medium.", 5), ("Pour ¼ cup rounds. Flip when the bubbles pop and stay open.", 2), ("Cook the second side until golden and set in the middle.", 1)]),
        Recipe(id: "Tomato butter pasta", time: "30 minutes, serves 4", shade: 0xE2543F, icon: "fork.knife", needs: ["1 lb spaghetti", "28 oz can whole tomatoes", "4 tbsp butter", "3 garlic cloves, smashed", "Parmesan", "Salt"], steps: [("Simmer the tomatoes, butter and garlic in a wide pan. Crush the tomatoes as they soften.", 20), ("Boil the spaghetti in salted water until just firm. Save a cup of the water.", 9), ("Toss the pasta in the sauce with a splash of the water until glossy.", 2), ("Season and finish with Parmesan.", 0)]),
    ]
}
struct RecipesApp: View {
    @Environment(Hub.self) private var hub
    @State private var open: Recipe?
    @State private var step: Int?
    @State private var got: Set<String> = []
    var body: some View {
        Group { if let r = open { if let s = step { cooking(r, s) } else { detail(r) } } else { HStack(spacing: 16) { ForEach(Array(Recipe.all.enumerated()), id: \.element.id) { i, r in Tap(act: { withAnimation(.settle) { open = r } }) { card(r) }.accessibilityLabel(r.id).arrive(i) } }.margins() } }
    }
    private func card(_ r: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 4) { Image(systemName: r.icon).font(.system(size: 54, weight: .thin)); Spacer(minLength: 0); Text(r.id).font(.title.weight(.semibold)).multilineTextAlignment(.leading).minimumScaleFactor(0.7); Text(r.time).font(.subheadline).opacity(0.75) }
            .foregroundStyle(.white).padding(26).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background { RoundedRectangle(cornerRadius: 34, style: .continuous).fill(LinearGradient(colors: [Color(hex: r.shade), Color(hex: r.shade).mix(with: .black, by: 0.38)], startPoint: .topTrailing, endPoint: .bottomLeading)).overlay(alignment: .topTrailing) { Circle().fill(.white.opacity(0.13)).frame(width: 190, height: 190).offset(x: 46, y: -40) }.clipShape(.rect(cornerRadius: 34, style: .continuous)) }.overlay { RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05), .white.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1) }
    }
    private func detail(_ r: Recipe) -> some View {
        HStack(alignment: .top, spacing: 34) {
            VStack(spacing: 14) { card(r); HStack(spacing: 10) { Dot(icon: "chevron.left", name: "All recipes", size: 54) { withAnimation(.settle) { open = nil } }; Wide(title: "Start cooking", strong: true) { withAnimation(.settle) { step = 0 } } } }.frame(maxWidth: 330)
            ScrollView { VStack(spacing: 0) { ForEach(r.needs, id: \.self) { n in let k = r.id + n, on = got.contains(k); HStack { Tap(on ? .off : .on, act: { withAnimation(.calm) { if on { got.remove(k) } else { got.insert(k) } } }) { HStack(spacing: 16) { Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).contentTransition(.symbolEffect(.replace)); Text(n).font(.title3).multilineTextAlignment(.leading); Spacer(minLength: 0) }.foregroundStyle(on ? Color.quiet : .ink).frame(minHeight: 54) }; Tap(act: { hub.house.notice = hub.day.addTodo(n) ? "Added to Reminders" : "Connect Reminders first" }) { Image(systemName: "text.badge.plus").foregroundStyle(Color.quiet).frame(width: 48, height: 48) }.accessibilityLabel("Add \(n) to Reminders") } } } }.scrollIndicators(.hidden)
        }.margins()
    }
    private func cooking(_ r: Recipe, _ s: Int) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Step \(s + 1) of \(r.steps.count)").font(.title3).foregroundStyle(Color.quiet)
            Text(r.steps[s].0).font(.system(size: 40, weight: .medium)).minimumScaleFactor(0.55).frame(maxWidth: 760, alignment: .leading).id(s).transition(.push(from: .trailing))
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                Dot(icon: "chevron.left", name: "Back", size: 58) { withAnimation(.settle) { step = s == 0 ? nil : s - 1 } }
                if r.steps[s].1 > 0 { Wide(title: "\(Int(r.steps[s].1)) minute timer", icon: "timer") { hub.timers.start(r.steps[s].1, r.id); hub.house.notice = "Timer started" }.frame(width: 240) }
                Spacer(); Wide(title: s == r.steps.count - 1 ? "Done" : "Next", strong: true) { withAnimation(.settle) { if s == r.steps.count - 1 { step = nil; open = nil } else { step = s + 1 } } }.frame(width: 170)
            }
        }.margins()
    }
}

struct AskApp: View {
    @Environment(Hub.self) private var hub
    @State private var text = ""
    @State private var question = ""
    @State private var reply = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) { if !question.isEmpty { Text(question).font(.title3).foregroundStyle(Color.quiet).transition(.opacity) }; Text(reply.isEmpty ? "What does the house need?" : reply).font(.system(size: 42, weight: .medium)).minimumScaleFactor(0.5).id(reply).transition(.opacity.combined(with: .offset(y: 16))) }.frame(maxWidth: 780, maxHeight: .infinity, alignment: .leading)
            ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(["Turn off the lights", "Is the door locked?", "Timer for 10 minutes", "What’s the weather?"], id: \.self) { q in Tap(act: { ask(q) }) { Text(q).font(.headline).padding(.horizontal, 20).frame(height: 48).pane(Capsule(), press: true) } } }.padding(.vertical, 6) }.scrollIndicators(.hidden).scrollClipDisabled()
            Field(hint: "Dim the kitchen to 30%", text: $text) { ask(text); text = "" }
        }.margins()
    }
    private func ask(_ q: String) { let t = q.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; withAnimation(.settle) { question = t; reply = Assistant(hub: hub).answer(t) } }
}

/// Plain rules, no cloud. It does what it says or says that it can't.
@MainActor struct Assistant {
    let hub: Hub
    func answer(_ question: String) -> String {
        let q = question.lowercased(), number = q.split { !$0.isNumber }.first.flatMap { Double($0) }, house = hub.house
        func any(_ words: String...) -> Bool { words.contains { q.contains($0) } }
        if let m = house.moods.first(where: { q.contains($0.name.lowercased()) }) { house.start(m); return "\(m.name) is on." }
        if any("timer") { let m = any("hour") ? (number ?? 1) * 60 : any("second") ? (number ?? 30) / 60 : number ?? 5; hub.timers.start(m); return "Your timer is running." }
        if any("weather", "outside", "forecast", "rain", "snow") { guard let w = hub.sky.now else { return "Open Weather once to set your location." }; return "\(Degrees.text(w.degrees)) and \(w.words.lowercased())." + (w.days.first.map { " High \(Degrees.text($0.high)), low \(Degrees.text($0.low))." } ?? "") }
        if any("time is it", "the time") { return Date.now.formatted(date: .omitted, time: .shortened) }
        if any("remind me to ", "add "), let r = question.range(of: any("remind me to ") ? "remind me to " : "add ", options: .caseInsensitive) { let t = String(question[r.upperBound...]).replacingOccurrences(of: " to (my |the )?(list|reminders)$", with: "", options: [.regularExpression, .caseInsensitive]); return !hub.settings.guest && hub.day.addTodo(t) ? "Added “\(t)”." : "Connect Reminders first." }
        if any("unlock", "garage", "open the door") { return "For doors, use the tile in Home. Face ID comes first." }
        if any("lock") {
            let locks = house.devices.filter { $0.kind == .lock }; if locks.isEmpty { return "I don’t see a lock." }
            if any("is ", "are ", "?") { let open = locks.filter { !$0.on }.map(\.name); return open.isEmpty ? "Yes, it’s locked." : "\(open.joined(separator: " and ")) is unlocked." }
            locks.forEach { house.send(.on(true), to: $0.id) }; return "Locking up."
        }
        if any("heat", "thermostat", "warmer", "cooler", "degrees") { guard let c = house.climate, let g = c.goal else { return "I don’t see a thermostat." }; let goal = min(32, max(7, Degrees.celsius(number ?? Double(Degrees.local(g)) + (any("cooler") ? -2 : 2)))); if !c.on { house.send(.on(true), to: c.id) }; house.send(.goal(goal), to: c.id); return "Set to \(Degrees.text(goal))." }
        let off = any(" off", "dark"), room = house.rooms.first { q.contains($0.lowercased()) }
        if let d = house.devices.first(where: { q.contains($0.name.lowercased()) && $0.kind != .lock && $0.kind != .door }) { return change([d], d.name, off, number, q) }
        if any("light", "lamp", "dim", "bright") || room != nil { let l = house.lights.filter { room == nil || $0.room == room }; return l.isEmpty ? "I don’t see a light there." : change(l, room ?? "The lights", off, number, q) }
        return "I can do lights, heating, locks, scenes, timers, reminders and weather."
    }
    private func change(_ list: [Device], _ name: String, _ off: Bool, _ n: Double?, _ q: String) -> String {
        if off || n == 0 { list.forEach { hub.house.send(.on(false), to: $0.id) }; return "\(name): off." }
        if let v = n ?? (q.contains("dim") ? 25 : nil) { let k = min(1, v / 100); list.forEach { hub.house.send($0.level == nil ? .on(true) : .level(k), to: $0.id) }; return "\(name): \(Int(k * 100))%." }
        list.forEach { hub.house.send(.on(true), to: $0.id) }; return "\(name): on."
    }
}

struct SettingsApp: View {
    @Environment(Hub.self) private var hub
    @State private var search = ""
    @State private var cities: [City] = []
    @State private var sure = false
    var body: some View {
        @Bindable var s = hub.settings
        Page {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Home").font(.title3.weight(.semibold)); Field(hint: "Home name", text: $s.saved.homeName); Links()
                }.padding(24).panel(34).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 16) {
                    Text("Weather").font(.title3.weight(.semibold))
                    Field(hint: s.saved.city.isEmpty ? "Search for a city" : s.saved.city, text: $search) { Task { cities = await Sky.find(search) } }
                    ForEach(cities) { c in Tap(act: { hub.sky.choose(c); cities = []; search = "" }) { Text(c.title).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading) } }
                    Wide(title: "Use my location", icon: "location") { hub.sky.locate() }
                    Text("Display").font(.title3.weight(.semibold)).padding(.top, 8)
                    Pick(options: Appearance.allCases.map { ($0, $0.name) }, value: $s.saved.appearance)
                    flip("Click sounds", $s.saved.sound) { Feel.sound = $0 }; flip("Haptics", $s.saved.haptics) { Feel.haptics = $0 }; flip("Keep the display on", $s.saved.stayAwake) { UIApplication.shared.isIdleTimerDisabled = $0 }
                    Wide(title: "Edit screens", icon: "slider.horizontal.3") { hub.stage.show(.edit) }
                    if hub.pictures.count > 0 { Wide(title: "Remove photos", icon: "photo") { hub.pictures.clear() } }
                    Wide(title: "Set up again", icon: "arrow.counterclockwise") { sure = true }
                }.padding(24).panel(34).frame(maxWidth: .infinity)
            }
        }.confirmationDialog("Set up Hearth again?", isPresented: $sure, titleVisibility: .visible) { Button("Set up again") { hub.stage.app = nil; withAnimation { s.saved.ready = false } } } message: { Text("People, devices, notes and photos stay.") }
    }
    private func flip(_ t: String, _ b: Binding<Bool>, _ f: @escaping (Bool) -> Void) -> some View { Toggle(t, isOn: Binding(get: { b.wrappedValue }, set: { b.wrappedValue = $0; f($0); Feel.play($0 ? .on : .off) })).font(.title3).tint(.green).frame(minHeight: 46) }
}

/// Where devices come from. Used in setup and in Settings.
struct Links: View {
    @Environment(Hub.self) private var hub
    @State private var typing = false
    @State private var address = ""
    @State private var token = ""
    var body: some View {
        let s = hub.settings
        VStack(spacing: 6) {
            row("homekit", "Apple Home", hub.house.notes[.apple] ?? "Lights, locks, cameras and scenes", s.saved.appleHome) { s.saved.appleHome.toggle(); hub.house.connect(s) }
            row("dot.radiowaves.left.and.right", "Xiaomi Home", hub.house.notes[.assistant] ?? "Through Home Assistant on your Wi-Fi", !s.saved.assistant.isEmpty) { if s.saved.assistant.isEmpty { withAnimation(.calm) { typing.toggle() } } else { s.saved.assistant = ""; Vault.write(nil); hub.house.connect(s) } }
            if typing {
                VStack(alignment: .leading, spacing: 10) {
                    Text("In Home Assistant, add the Xiaomi Home integration. Then open your profile, Security, and create a long-lived access token.").secondary().fixedSize(horizontal: false, vertical: true)
                    Field(hint: "homeassistant.local:8123", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL); Field(hint: "Access token", text: $token, secret: true)
                    Wide(title: "Connect", strong: true) { let t = token.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; Vault.write(t); s.saved.assistant = address.isEmpty ? "homeassistant.local:8123" : address; token = ""; withAnimation(.calm) { typing = false }; hub.house.connect(s) }
                }.padding(.vertical, 8)
            }
            row("wand.and.sparkles", "Sample devices", "Try Hearth without a smart home", s.saved.samples) { s.saved.samples.toggle(); hub.house.connect(s) }
        }
    }
    private func row(_ i: String, _ t: String, _ u: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Tap(on ? .off : .on, act: f) { HStack(spacing: 18) { Image(systemName: i).font(.title2).frame(width: 34); VStack(alignment: .leading, spacing: 2) { Text(t).font(.headline); Text(u).secondary().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0); Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? Color.ink : .quiet).contentTransition(.symbolEffect(.replace)) }.frame(minHeight: 66) }.accessibilityAddTraits(on ? .isSelected : [])
    }
}
