import SwiftUI

/// Everything the display knows, in one place.
@MainActor @Observable final class Hub {
    let settings = Settings()
    let house = House()
    let sky = Sky()
    let day = Day()
    let songs = Songs()
    let timers = Countdowns()
    let pictures = Pictures()
    let notebook = Notebook()
    let stage = Stage()

    func begin() {
        Feel.sound = settings.saved.sound; Feel.haptics = settings.saved.haptics
        #if DEBUG
        if Demo.scene != nil { Demo.dress(self); house.connect(settings); timers.begin(settings); return }
        #endif
        house.connect(settings); sky.begin(settings); day.begin(); songs.begin(settings); timers.begin(settings); pictures.begin(settings)
        Task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(900)); sky.refresh(); day.refresh() } }
    }
}

@main struct HearthApp: App {
    @State private var hub = Hub()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Group { if hub.settings.saved.ready { StageView().transition(.opacity) } else { Welcome().transition(.opacity) } }
                .environment(hub).foregroundStyle(Color.ink).tint(Color.ink)
                .preferredColorScheme(hub.settings.saved.appearance == .auto ? nil : hub.settings.saved.appearance == .dark ? .dark : .light)
                .statusBarHidden().persistentSystemOverlays(.hidden).defersSystemGestures(on: .all)
                .task { hub.begin() }
                .onChange(of: phase) { _, p in if p == .active { UIApplication.shared.isIdleTimerDisabled = hub.settings.saved.stayAwake; hub.day.refresh(); if Demo.scene == nil { hub.sky.refresh() } } }
        }
    }
}

enum Demo {
    static let scene: String? = { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-scene").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }()
    #if DEBUG
    /// Fixed sample content for build pictures and tests. Nothing here is saved.
    @MainActor static func dress(_ hub: Hub) {
        guard let scene else { return }
        let s = hub.settings; s.keep = false; s.saved = .init(); s.add("Alex"); s.add("Sam"); s.saved.homeName = "Maple Street"; s.saved.samples = true; s.saved.city = "Maple Street"
        s.saved.ready = !scene.hasPrefix("welcome"); if scene.hasSuffix("-light") { s.saved.appearance = .light }; if scene.hasSuffix("-dark") { s.saved.appearance = .dark }
        let start = Calendar.current.startOfDay(for: .now)
        var o = Outlook(); o.degrees = -1.6; o.feels = -6; o.humidity = 82; o.wind = 15; o.code = 71; o.air = 24
        for i in 0..<24 {
            let cold: Double = -1.6 - Double(i % 9) * 0.5
            let at = Date.now.addingTimeInterval(Double(i) * 3600)
            o.hours.append(Outlook.Hour(id: at, degrees: cold, code: i < 5 ? 71 : 3, day: i < 8))
        }
        let codes: [Int] = [71, 3, 0, 2]
        for i in 0..<8 {
            let d = start.addingTimeInterval(Double(i) * 86_400)
            let low: Double = -7 + Double(i % 3)
            let high: Double = 1 + Double(i % 5)
            o.days.append(Outlook.Day(id: d, code: codes[i % 4], low: low, high: high, rise: d.addingTimeInterval(28_860), set: d.addingTimeInterval(61_560)))
        }
        hub.sky.settings = s; hub.sky.now = o
        func plan(_ h: Double, _ l: Double, _ t: String, _ c: Color, _ p: String) -> Plan { Plan(id: t, title: t, start: start.addingTimeInterval(h * 3600), end: start.addingTimeInterval((h + l) * 3600), allDay: l >= 24, color: c, place: p) }
        hub.day.frozen = true; hub.day.calendarOn = true; hub.day.remindersOn = true
        hub.day.plans = [plan(0, 24, "Winter break", .purple, ""), plan(9.5, 1, "Shovel the walk", .green, "Front yard"), plan(13, 1.5, "Lunch at the big table", .orange, "Dining room"), plan(23, 0.9, "Film night", .blue, "Living room"), plan(58, 1, "Dentist", .red, "")]
        hub.day.todos = ["Oat milk", "Birdseed", "Call the plumber"].map { Todo(id: $0, title: $0) }
        hub.notebook.keep = false
        hub.notebook.notes = [Note(title: "Saturday", text: "Pick up the cake at ten.", lines: [.init(text: "Candles", done: true), .init(text: "Paper plates"), .init(text: "Ice")], pinned: true), Note(title: "Guest Wi-Fi", text: "The card is on the fridge."), Note(text: "Ask about the upstairs tap")]
        s.saved.wall = scene.hasPrefix("weather") || scene.hasPrefix("app.calendar") ? .petals : scene.hasPrefix("home") || scene.hasPrefix("library2") ? .ribbons : .dunes
        hub.songs.glass = .init(id: "1", title: "Snow on the Sill", artist: "Sample Artist", artURL: nil, recent: [.init(id: "2", title: "Slow Kettle", artist: "Sample Artist", artURL: nil), .init(id: "3", title: "Porch Light", artist: "Sample Artist", artURL: nil)]); hub.songs.glassHere = true
        if scene.hasPrefix("timers") { s.saved.timers = [Countdown(name: "Pasta", length: 600, end: .now.addingTimeInterval(428))] }
        let name = scene.replacingOccurrences(of: "-light", with: "").replacingOccurrences(of: "-dark", with: "")
        Task {
            try? await Task.sleep(for: .seconds(1)); let g = hub.stage
            if let f = FaceKind(rawValue: name) { if !s.saved.faces.contains(f) { s.saved.faces.append(f) }; g.face = f }
            if name.hasPrefix("app."), let a = AppKind(rawValue: String(name.dropFirst(4))) { g.open(a) }
            if name.hasPrefix("library") { if name == "library" { g.face = .clock } else { g.face = .home }; g.open(.library) }
            if name == "panel" { g.pullPanel() }
            if name == "device" { g.face = .home; g.show(.device("samples/ceiling")) }
            if name == "edit" { g.show(.edit) }
        }
    }
    #endif
}
