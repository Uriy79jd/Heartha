import SwiftUI

enum AppKind: String, CaseIterable, Identifiable {
    case library, home, calendar, weather, music, notes, reminders, timers, recipes, photos, cameras, ask, settings
    var id: String { rawValue }
    var name: String { switch self { case .library: "App Library"; case .ask: "Ask Hearth"; default: rawValue.capitalized } }
    var icon: String {
        switch self { case .library: "square.grid.2x2"; case .home: "house.fill"; case .calendar: "calendar"; case .weather: "cloud.sun.fill"; case .music: "music.note"; case .notes: "note.text"; case .reminders: "checklist"; case .timers: "timer"; case .recipes: "fork.knife"; case .photos: "photo.fill"; case .cameras: "web.camera.fill"; case .ask: "sparkle.magnifyingglass"; case .settings: "gearshape.fill" }
    }
    var color: Color {
        switch self { case .home: Color(hex: 0xD9773B); case .calendar: Color(hex: 0xC93F4B); case .weather: Color(hex: 0x3A84C9); case .music: Color(hex: 0x4294F5); case .notes: Color(hex: 0xB98A2F); case .reminders: Color(hex: 0x4A68C8); case .timers: Color(hex: 0x3C3C44); case .recipes: Color(hex: 0x4F8A5B); case .photos: Color(hex: 0x8A5BB0); case .cameras: Color(hex: 0x5E6B78); case .ask: Color(hex: 0x2F9189); default: Color(hex: 0x77777F) }
    }
    /// These fill the display with their own colour, so everything on top turns white.
    var immersive: Bool { self == .weather || self == .music || self == .photos }
}

@MainActor @Observable final class Stage {
    enum Side: Equatable { case device(String), people, edit, plan }
    var face: FaceKind? = .clock
    var app: AppKind?
    var panel = false
    var side: Side?
    var resting = false
    var origin = UnitPoint.center

    var busy: Bool { app != nil || panel || side != nil }
    func open(_ a: AppKind, from: UnitPoint = .center) { origin = from; withAnimation(.settle) { panel = false; side = nil; app = a } }
    func show(_ s: Side) { withAnimation(.settle) { panel = false; side = s } }
    func pullPanel() { guard !panel else { return }; Feel.play(.tap); withAnimation(.settle) { side = nil; panel = true } }
    func go(_ f: FaceKind) { withAnimation(.settle) { app = nil; panel = false; side = nil; face = f } }
    /// One step out: the side panel, the control panel, the app, and last the clock.
    func back() { withAnimation(.settle) { if side != nil { side = nil } else if panel { panel = false } else if app != nil { app = nil } else { face = .clock } } }
}

struct StageView: View {
    @Environment(Hub.self) private var hub
    @State private var travel: CGFloat = 0
    @State private var rightward = true
    @State private var lift: CGFloat = 0
    private var stage: Stage { hub.stage }
    private var white: Bool { stage.face == .weather || (stage.face == .photos && hub.pictures.current != nil && !hub.settings.guest) }

    var body: some View {
        GeometryReader { g in
            let e = g.safeAreaInsets
            ZStack {
                Color.ground
                ZStack(alignment: .top) { faces(e, CGSize(width: g.size.width + e.leading + e.trailing, height: g.size.height + e.top + e.bottom)); corners.padding(.leading, max(28, e.leading)).padding(.trailing, max(24, e.trailing - 8)).padding(.top, e.top + 8).environment(\.colorScheme, white ? .dark : scheme).opacity(stage.resting ? 0 : 1) }
                    .scaleEffect(stage.app == nil ? 1 : 0.94).opacity(stage.app == nil ? 1 : 0).allowsHitTesting(stage.app == nil && !stage.resting).accessibilityHidden(stage.app != nil)
                glow
                if let a = stage.app { AppFrame(app: a).id(a).transition(.asymmetric(insertion: .modifier(active: Grow(open: false, size: a == .library ? 0.92 : 0.1, from: a == .library ? .bottom : stage.origin), identity: Grow(open: true)), removal: .modifier(active: Grow(open: false, size: 0.88), identity: Grow(open: true)))).zIndex(1) }
                if stage.panel || stage.side != nil { Color.black.opacity(0.28).onTapGesture { stage.back() }.accessibilityLabel("Close").accessibilityAddTraits(.isButton).transition(.opacity).zIndex(2) }
                if stage.panel { ControlPanel().frame(maxWidth: 720).padding(.top, e.top + 10).padding(.trailing, max(12, e.trailing - 20)).padding(.leading, max(12, e.leading)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).transition(.scale(scale: 0.8, anchor: .topTrailing).combined(with: .opacity).combined(with: .offset(y: -24))).zIndex(3) }
                if let s = stage.side { SidePanel(side: s).frame(width: min(430, g.size.width * 0.56)).padding(.vertical, 10).padding(.trailing, max(10, e.trailing - 20)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing).transition(.move(edge: .trailing).combined(with: .opacity)).zIndex(4) }
                foot(e).zIndex(5)
                LeftEdge().frame(width: 44).frame(maxWidth: .infinity, alignment: .leading).zIndex(6)
                if let n = hub.house.notice { Text(n).font(.headline).foregroundStyle(Color.paper).padding(.horizontal, 26).frame(minHeight: 50).background(Color.ink, in: .capsule).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, e.bottom + 26).transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(7) }
                if let c = hub.timers.ringing { ringing(c).padding(.bottom, e.bottom + 18).transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(8) }
                if stage.resting { Color.clear.contentShape(.rect).onTapGesture { wake() }.zIndex(9) }
            }
            .environment(\.edges, e)
            .frame(width: g.size.width + e.leading + e.trailing, height: g.size.height + e.top + e.bottom).ignoresSafeArea(.container)
            .animation(.settle, value: hub.house.notice).animation(.settle, value: hub.timers.ringing)
        }
        .task(id: hub.house.notice) { if hub.house.notice != nil { try? await Task.sleep(for: .seconds(2.2)); if !Task.isCancelled { hub.house.notice = nil } } }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if !stage.resting, !stage.busy, Demo.scene == nil, hub.timers.ringing == nil, Date.now.timeIntervalSince(Feel.lastTouch) > 80 { withAnimation(.easeInOut(duration: 1.4)) { if stage.face != .photos { stage.face = .clock }; stage.resting = true } }
            }
        }
        .onChange(of: hub.timers.ringing) { _, c in if c != nil { wake() } }
        .onChange(of: hub.settings.saved.faces) { _, f in if let now = stage.face, !f.contains(now) { stage.face = .clock } }
    }
    @Environment(\.colorScheme) private var scheme
    private func wake() { Feel.lastTouch = .now; withAnimation(.easeOut(duration: 0.4)) { stage.resting = false } }

    private func faces(_ e: EdgeInsets, _ size: CGSize) -> some View {
        @Bindable var stage = hub.stage
        let list = hub.settings.saved.faces, at = Double(list.firstIndex(of: .clock) ?? 0) / Double(max(1, list.count - 1))
        return ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(list, id: \.self) { f in
                    FaceView(face: f, top: e.top + 58).frame(width: size.width, height: size.height).clipped()
                        .scrollTransition(.interactive, axis: .horizontal) { c, p in c.opacity(1 - abs(p.value) * 0.6).scaleEffect(1 - abs(p.value) * 0.05) }.id(f)
                }
            }.scrollTargetLayout()
        }
        .defaultScrollAnchor(UnitPoint(x: at, y: 0.5), for: .initialOffset).scrollTargetBehavior(.paging).scrollIndicators(.hidden).scrollPosition(id: $stage.face)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x / max(1, $0.containerSize.width) } action: { a, b in if abs(b - a) > 0.001 { rightward = b > a; Feel.lastTouch = .now }; travel = b }
    }
    /// Who is here on the left. Apps and controls on the right. The middle pulls down to ask.
    private var corners: some View {
        HStack(spacing: 4) {
            Tap(act: { stage.show(.people) }) { Face(person: hub.settings.person).frame(width: 48, height: 48, alignment: .leading) }.accessibilityLabel(hub.settings.person?.name ?? "Guest")
            if let f = stage.face, f != .clock, f != .photos { Text(f == .home ? hub.settings.homeName : f == .weather ? hub.sky.place : f.name).font(.title3.weight(.semibold)).lineLimit(1).transition(.opacity).id(f) }
            Color.clear.frame(maxWidth: .infinity, maxHeight: 48).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global).onEnded { d in if d.translation.height > 32 { Feel.play(.tap); stage.open(.ask, from: .top) } })
                .accessibilityElement().accessibilityLabel("Screen, \(stage.face?.name ?? "")").accessibilityAction(named: "Ask Hearth") { stage.open(.ask) }
            if let c = hub.timers.first { Tap(act: { stage.open(.timers, from: .topTrailing) }) { TimelineView(.periodic(from: .now, by: 0.5)) { t in Text(countdown(c.left(t.date))).font(.headline.monospacedDigit()).padding(.horizontal, 16).frame(height: 38).background(Color.raised, in: .capsule) } } }
            Tap(act: { stage.open(.library) }) { Image(systemName: "square.grid.2x2").font(.system(size: 20, weight: .medium)).frame(width: 50, height: 50) }.accessibilityLabel("App Library")
            Image(systemName: "switch.2").font(.system(size: 20, weight: .medium)).frame(width: 50, height: 50).contentShape(.rect).onTapGesture { stage.pullPanel() }
                .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global).onChanged { if $0.translation.height > 24 { stage.pullPanel() } })
                .accessibilityElement(children: .ignore).accessibilityLabel("Control panel").accessibilityAddTraits(.isButton)
        }.foregroundStyle(Color.ink).animation(.calm, value: stage.face)
    }
    /// Page dots that double as the handle: swipe up for the apps, or out of the one that is open.
    private func foot(_ e: EdgeInsets) -> some View {
        let light = stage.app.map(\.immersive) ?? white
        return HStack(spacing: 8) {
            if stage.busy { Capsule().fill(Color.ink.opacity(0.35)).frame(width: 130, height: 4) }
            else { ForEach(hub.settings.saved.faces, id: \.self) { f in Circle().fill(Color.ink.opacity(stage.face == f ? 0.9 : 0.22)).frame(width: 6, height: 6) } }
        }
        .environment(\.colorScheme, light ? .dark : scheme).opacity(stage.resting ? 0 : 1).padding(.bottom, 10).offset(y: -lift * 0.3)
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .bottom).contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { lift = min(140, max(0, -$0.translation.height)) }.onEnded { d in
            withAnimation(.settle) { lift = 0 }
            if d.translation.height < -40 { Feel.play(.tap); if stage.busy { stage.back() } else { stage.open(.library) } }
        })
        .frame(maxHeight: .infinity, alignment: .bottom).accessibilityHidden(true)
    }
    /// A soft light on the side you are heading to, brightest halfway there.
    private var glow: some View {
        let part = travel - travel.rounded(.down), power = sin(Double(part) * .pi) * 0.22
        return HStack { LinearGradient(colors: [Color.ink.opacity(rightward ? 0 : power), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 90); Spacer(); LinearGradient(colors: [.clear, Color.ink.opacity(rightward ? power : 0)], startPoint: .leading, endPoint: .trailing).frame(width: 90) }.allowsHitTesting(false)
    }
    private func ringing(_ c: Countdown) -> some View {
        HStack(spacing: 18) {
            Image(systemName: "bell.fill").font(.title2).symbolEffect(.wiggle, options: .repeating)
            VStack(alignment: .leading) { Text(c.name).font(.title3.weight(.semibold)); Text("Time’s up").opacity(0.7) }; Spacer()
            Tap(.off, act: { hub.timers.quiet() }) { Text("Stop").font(.headline).foregroundStyle(Color.ink).padding(.horizontal, 34).frame(height: 54).background(Color.paper, in: .capsule) }
        }.foregroundStyle(Color.paper).padding(.leading, 28).padding(.trailing, 14).padding(.vertical, 14).background(Color.ink, in: .capsule).frame(maxWidth: 560).frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// An app grows out of its icon with round corners, then fills the display.
struct Grow: ViewModifier {
    var open: Bool; var size = 0.9; var from = UnitPoint.center
    func body(content: Content) -> some View { content.clipShape(.rect(cornerRadius: open ? 0 : 70)).scaleEffect(open ? 1 : size, anchor: from).opacity(open ? 1 : 0) }
}

/// In from the left goes back one step. In and hold opens the App Library.
struct LeftEdge: View {
    @Environment(Hub.self) private var hub
    @State private var reach: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var hold: Task<Void, Never>?
    @State private var done = false
    var body: some View {
        Color.clear.contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { d in
                guard !done else { return }
                let before = reach; reach = max(0, d.translation.width); height = d.location.y
                if reach < 52 { hold?.cancel(); hold = nil } else if hold == nil || abs(reach - before) > 5 {
                    hold?.cancel(); hold = Task { try? await Task.sleep(for: .milliseconds(360)); if Task.isCancelled { return }; done = true; Feel.play(.hold); withAnimation(.settle) { reach = 0 }; hub.stage.open(.library) }
                }
            }.onEnded { _ in
                hold?.cancel(); hold = nil
                if !done, reach > 52 { Feel.play(.tap); hub.stage.back() }
                done = false; withAnimation(.settle) { reach = 0 }
            })
            .overlay { GeometryReader { g in let w = min(58, reach * 0.45); UnevenRoundedRectangle(bottomTrailingRadius: 80, topTrailingRadius: 80, style: .continuous).fill(Color.ink).frame(width: w, height: 160).overlay { Image(systemName: "chevron.left").font(.title3.weight(.semibold)).foregroundStyle(Color.paper).opacity(reach > 52 ? 1 : 0) }.position(x: w / 2, y: height - g.frame(in: .global).minY) }.allowsHitTesting(false) }
            .accessibilityHidden(true)
    }
}
