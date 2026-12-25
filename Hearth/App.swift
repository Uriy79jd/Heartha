import SwiftUI

@main struct HearthApp: App {
    @State private var prefs: Prefs
    @State private var home = HomeStore()
    @State private var weather = WeatherStore()
    @State private var day = DayStore()
    @State private var music = MusicStore()
    @State private var timers = TimerStore()
    @State private var photos = PhotoStore()
    @State private var nav = Nav()
    @State private var notes = NotesStore()
    @State private var glass = GlassStore()
    @Environment(\.scenePhase) private var phase
    static let shot: String? = { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-shot").flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }()

    init() {
        let p = Prefs()
        #if DEBUG
        // Pictures for the build check: fixed sample state, nothing saved.
        if let s = Self.shot {
            p.saves = false; p.s = .init()
            let me = Person(name: "Alex", hue: 0.09)
            p.s.people = [me]; p.s.current = me.id; p.s.demo = true; p.s.homeName = "Maple Street"
            p.s.setUp = !s.hasPrefix("setup")
            if s == "cameras" { p.s.pages.append(.cameras) }
            if s == "timers" { p.s.timers = [.init(name: "Pasta", total: 600, end: Date().addingTimeInterval(431))] }
        }
        #endif
        _prefs = State(initialValue: p)
    }
    var body: some Scene {
        WindowGroup {
            Group { if prefs.s.setUp { RootView() } else { SetupView() } }
                .environment(prefs).environment(home).environment(weather).environment(day).environment(music).environment(timers).environment(photos).environment(nav).environment(notes).environment(glass)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .defersSystemGestures(on: .all)
                .tint(prefs.accent)
                .persistentSystemOverlays(.hidden)
                .task {
                    Touch.shared.clicks = prefs.s.clicks; Touch.shared.haptics = prefs.s.haptics
                    home.configure(prefs); weather.attach(prefs); timers.attach(prefs); photos.attach(prefs)
                    if Self.shot != nil { weather.now = .sample; weather.place = "Maple Street" } else { weather.refresh() }
                    day.start(); music.start(); glass.start()
                    #if DEBUG
                    if Self.shot != nil { day.sample() }
                    if Self.shot != nil { notes.saves = false; notes.notes = [Note(title: "Saturday", body: "Pick up the cake at ten.", items: [.init(text: "Candles", done: true), .init(text: "Paper plates"), .init(text: "Ice")], pinned: true), Note(title: "Wi-Fi for guests", body: "Card on the fridge"), Note(title: "", body: "Call the plumber about the upstairs tap")] }
                    #endif
                    while !Task.isCancelled { try? await Task.sleep(for: .seconds(900)); weather.refresh(); day.refresh() }
                }
                .onChange(of: phase) { _, p in if p == .active { UIApplication.shared.isIdleTimerDisabled = prefs.s.awake; day.refresh(); if Self.shot == nil { weather.refresh() } } }
        }
    }
}

enum AppID: String, Identifiable { case library, music, timers, cook, ask, settings, cameras, reminders, notes
    var id: String { rawValue }
    var title: String { switch self { case .library: "App Library"; case .music: "Music"; case .timers: "Timers"; case .cook: "Recipes"; case .ask: "Ask Hearth"; case .settings: "Settings"; case .cameras: "Cameras"; case .reminders: "Reminders"; case .notes: "Notes" } }
}

@MainActor @Observable final class Nav {
    var page: Page? = .clock
    var app: AppID?
    var panel = false
    var device: String?
    var customize = false
    var people = false
    var ambient = false
    /// Where the tapped icon sat, so the app can grow out of it.
    var origin = UnitPoint.center

    var side: Bool { device != nil || customize || people }
    func closeSide() { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { device = nil; customize = false; people = false } }
    func show(_ f: (Nav) -> Void) { withAnimation(.spring(duration: 0.42, bounce: 0.16)) { panel = false; device = nil; customize = false; people = false; f(self) } }
    func open(_ a: AppID) { withAnimation(.spring(duration: 0.42, bounce: 0.18)) { panel = false; app = a } }
    func launch(from r: CGRect, _ f: (Nav) -> Void) {
        let s = UIScreen.main.bounds.size
        origin = r == .zero ? .center : UnitPoint(x: r.midX / max(1, s.width), y: r.midY / max(1, s.height)); f(self)
    }
    func go(_ p: Page) { withAnimation(.spring(duration: 0.42, bounce: 0.12)) { app = nil; panel = false; page = p } }
    /// The left-edge swipe: close what is on top, then return to the clock.
    func back() {
        withAnimation(.spring(duration: 0.42, bounce: 0.16)) {
            if device != nil || customize || people { closeSide() } else if panel { panel = false } else if app != nil { app = nil } else { page = .clock }
        }
    }
}
