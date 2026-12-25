import SwiftUI

struct RootView: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(WeatherStore.self) private var weather
    @Environment(TimerStore.self) private var timers
    @Environment(Nav.self) private var nav
    @State private var offset: CGFloat = 0
    @State private var forward = true
    @State private var lift: CGFloat = 0

    var body: some View {
        @Bindable var nav = nav
        GeometryReader { g in
            let i = g.safeAreaInsets
            ZStack {
                BackdropView(style: prefs.s.backdrop, weather: weather.now, calm: nav.ambient, paused: nav.app != nil || nav.panel || nav.side)
                ZStack(alignment: .top) {
                    faces(i)
                    bar.padding(.leading, max(22, i.leading)).padding(.trailing, max(22, i.trailing)).padding(.top, i.top + 8).opacity(nav.ambient ? 0 : 1)
                }
                .scaleEffect(nav.app != nil ? 0.92 : 1 - lift * 0.0006).opacity(nav.app != nil ? 0 : 1).allowsHitTesting(nav.app == nil && !nav.ambient)
                .accessibilityHidden(nav.app != nil)
                edgeGlow
                if let a = nav.app { AppHost(app: a).id(a).transition(.asymmetric(insertion: .modifier(active: Grow(open: false, size: a == .library ? 0.9 : 0.12, anchor: a == .library ? .bottom : nav.origin), identity: Grow(open: true)), removal: .modifier(active: Grow(open: false, size: 0.84), identity: Grow(open: true)))).zIndex(2) }
                if nav.panel || nav.side { Color.black.opacity(0.3).onTapGesture { nav.back() }.accessibilityLabel("Close").zIndex(3) }
                if nav.panel {
                    ControlPanel().frame(maxWidth: 660).padding(.top, i.top + 10).padding(.trailing, max(12, i.trailing)).padding(.leading, max(12, i.leading)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .transition(.scale(scale: 0.7, anchor: .topTrailing).combined(with: .opacity).combined(with: .offset(y: -30))).zIndex(4)
                }
                if nav.side {
                    side.frame(width: min(420, g.size.width * 0.56)).padding(.vertical, 10).padding(.trailing, max(10, i.trailing - 12)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                        .transition(.move(edge: .trailing).combined(with: .opacity)).zIndex(5)
                }
                if let t = timers.ringing { ringing(t).padding(.bottom, i.bottom).zIndex(8).transition(.move(edge: .bottom).combined(with: .opacity)) }
                if let m = home.message { Text(m).font(.headline).padding(.horizontal, 20).padding(.vertical, 13).glassEffect(.regular.tint(.black.opacity(0.3)), in: .capsule).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, i.bottom + 24).zIndex(7).transition(.move(edge: .bottom).combined(with: .opacity)) }
                EdgeSwipe().frame(width: 40).frame(maxWidth: .infinity, alignment: .leading).zIndex(9)
                bottomEdge.frame(maxHeight: .infinity, alignment: .bottom).zIndex(6)
                if nav.ambient { Color.clear.contentShape(.rect).onTapGesture { wake() }.zIndex(10) }
            }
            .environment(\.insets, i)
            .frame(width: g.size.width + i.leading + i.trailing, height: g.size.height + i.top + i.bottom)
            .ignoresSafeArea(.container)
            .animation(.spring(duration: 0.45, bounce: 0.2), value: timers.ringing)
            .animation(.snappy, value: home.message)
        }
        .task(id: home.message) { if home.message != nil { try? await Task.sleep(for: .seconds(2.4)); if !Task.isCancelled { home.message = nil } } }
        .task {
            shot()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if !nav.ambient, HearthApp.shot == nil, nav.app == nil, !nav.panel, !nav.side, timers.ringing == nil, Date().timeIntervalSince(Touch.shared.last) > 75 {
                    withAnimation(.easeInOut(duration: 1.2)) { if nav.page != .photos { nav.page = .clock }; nav.ambient = true }
                }
            }
        }
        .onChange(of: timers.ringing) { _, t in if t != nil { wake() } }
        .onChange(of: prefs.s.pages) { _, p in if let c = nav.page, !p.contains(c) { nav.page = .clock } }
    }
    private func wake() { Touch.shared.last = Date(); withAnimation(.easeOut(duration: 0.4)) { nav.ambient = false } }

    private func faces(_ i: EdgeInsets) -> some View {
        @Bindable var nav = nav
        return ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(prefs.s.pages, id: \.self) { p in
                    page(p).padding(.top, p == .photos ? 0 : i.top + 56).containerRelativeFrame([.horizontal, .vertical])
                        .scrollTransition(.interactive, axis: .horizontal) { c, ph in c.opacity(1 - abs(ph.value) * 0.55).scaleEffect(1 - abs(ph.value) * 0.07).blur(radius: abs(ph.value) * 5) }
                        .id(p)
                }
            }.scrollTargetLayout()
        }
        // The fraction that lands exactly on the clock, wherever it sits in the order.
        .defaultScrollAnchor(UnitPoint(x: Double(prefs.s.pages.firstIndex(of: .clock) ?? 0) / Double(max(1, prefs.s.pages.count - 1)), y: 0.5), for: .initialOffset)
        .scrollTargetBehavior(.paging).scrollIndicators(.hidden).scrollPosition(id: $nav.page)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x / max(1, $0.containerSize.width) } action: { a, b in if abs(b - a) > 0.001 { forward = b > a; Touch.shared.last = Date() }; offset = b }
    }
    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p { case .weather: WeatherPage(); case .today: TodayPage(); case .clock: ClockPage(); case .home: HomePage(); case .widgets: WidgetsPage(); case .cameras: CamerasPage(); case .photos: PhotosPage() }
    }
    @ViewBuilder private var side: some View {
        if let d = nav.device { DeviceSheet(id: d) } else if nav.customize { CustomizeSheet() } else { PeopleSheet() }
    }

    /// One slim row: who is here, which screen, and the way into everything else.
    private var bar: some View {
        ZStack {
            HStack(spacing: 7) { ForEach(prefs.s.pages, id: \.self) { p in Capsule().fill(.white.opacity(nav.page == p ? 1 : 0.4)).frame(width: nav.page == p ? 20 : 7, height: 7) } }
                .animation(.snappy, value: nav.page).frame(maxWidth: 260, minHeight: 44).contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global).onEnded { d in if d.translation.height > 34 { Touch.shared.play(.tap); nav.open(.ask) } })
                .accessibilityElement().accessibilityLabel("Screen, \(nav.page?.title ?? "")").accessibilityAction(named: "Ask Hearth") { nav.open(.ask) }
            HStack(spacing: 8) {
                Press { nav.show { $0.people = true } } label: { HStack(spacing: 9) { Avatar(person: prefs.person, size: 32); Text(prefs.person?.name ?? "Guest").font(.headline) }.frame(minHeight: 44) }
                Spacer()
                if let t = timers.soonest {
                    Press { nav.open(.timers) } label: {
                        TimelineView(.periodic(from: .now, by: 0.5)) { x in Label(clock(t.left(x.date)), systemImage: "timer").font(.headline.monospacedDigit()).foregroundStyle(.black).padding(.horizontal, 12).frame(height: 34).background(prefs.accent, in: .capsule) }
                    }
                }
                Press { nav.open(.ask) } label: { Image(systemName: "sparkle.magnifyingglass").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel("Ask Hearth")
                Press { nav.open(.library) } label: { Image(systemName: "square.grid.2x2.fill").font(.headline).frame(width: 44, height: 44) }.accessibilityLabel("App Library")
                HStack(spacing: 10) {
                    if let w = weather.now { Label(Temp.text(w.c), systemImage: Forecast.symbol(w.code, w.day)).font(.headline).symbolRenderingMode(.multicolor) }
                    Image(systemName: "switch.2").font(.headline)
                }
                .padding(.horizontal, 10).frame(minHeight: 44).contentShape(.rect)
                .onTapGesture { Touch.shared.play(.tap); nav.show { $0.panel = true } }
                .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global).onChanged { d in if d.translation.height > 26, !nav.panel { Touch.shared.play(.tap); nav.show { $0.panel = true } } })
                .accessibilityElement(children: .combine).accessibilityLabel("Control panel").accessibilityAddTraits(.isButton)
            }
        }
    }
    /// Swipe up from the bottom: all apps, or out of the app that is open.
    private var bottomEdge: some View {
        Capsule().fill(.white.opacity(nav.ambient ? 0 : 0.35)).frame(width: 130, height: 4).padding(.bottom, 7).offset(y: -lift * 0.35)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .bottom).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { lift = min(120, max(0, -$0.translation.height)) }.onEnded { d in
                withAnimation(.spring(duration: 0.35, bounce: 0.25)) { lift = 0 }
                guard d.translation.height < -44 else { return }
                Touch.shared.play(.tap)
                if nav.panel || nav.side || nav.app != nil { nav.back() } else { nav.open(.library) }
            }).accessibilityHidden(true)
    }
    /// Light at the side you are moving toward, strongest halfway between two screens.
    private var edgeGlow: some View {
        let f = offset - offset.rounded(.down), k = sin(Double(f) * .pi)
        return HStack {
            LinearGradient(colors: [prefs.accent.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 150).opacity(forward ? 0 : k)
            Spacer()
            LinearGradient(colors: [.clear, prefs.accent.opacity(0.75)], startPoint: .leading, endPoint: .trailing).frame(width: 150).opacity(forward ? k : 0)
        }.blendMode(.plusLighter).allowsHitTesting(false)
    }
    private func ringing(_ t: KitchenTimer) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "timer").font(.title2.weight(.bold)).symbolEffect(.wiggle, options: .repeating)
            VStack(alignment: .leading) { Text(t.name).font(.title3.bold()); Text("Time’s up").opacity(0.8) }
            Spacer()
            Press(kind: .off) { timers.silence() } label: { Text("Stop").font(.headline).foregroundStyle(.black).padding(.horizontal, 24).frame(height: 50).background(prefs.accent, in: .capsule) }
        }.padding(18).glassEffect(.regular.tint(.black.opacity(0.3)), in: .rect(cornerRadius: 34)).frame(maxWidth: 560).padding(14).frame(maxHeight: .infinity, alignment: .bottom)
    }
    private func shot() {
        guard let s = HearthApp.shot else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            if let p = Page(rawValue: s), prefs.s.pages.contains(p) { nav.page = p }
            if s != "cameras", let a = AppID(rawValue: s) { nav.app = a }
            if s == "panel" { nav.panel = true }
            if s == "device" { nav.page = .home; nav.device = "demo|1" }
            if s == "customize" { nav.customize = true }
        }
    }
}

/// Apps grow out of their icon with rounded corners, then fill the display edge to edge.
struct Grow: ViewModifier {
    var open: Bool; var size = 0.84; var anchor = UnitPoint.center
    func body(content: Content) -> some View { content.clipShape(.rect(cornerRadius: open ? 0 : 60)).scaleEffect(open ? 1 : size, anchor: anchor).opacity(open ? 1 : 0) }
}

/// Swipe in from the left edge to go back. Swipe and hold for the App Library.
struct EdgeSwipe: View {
    @Environment(Nav.self) private var nav
    @Environment(Prefs.self) private var prefs
    @State private var d: CGFloat = 0
    @State private var y: CGFloat = 0
    @State private var wait: Task<Void, Never>?
    @State private var held = false
    var body: some View {
        Color.clear.contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { g in
                y = g.location.y
                if held { return }
                let was = d; d = max(0, g.translation.width)
                if d > 54 { if wait == nil || abs(d - was) > 5 { arm() } } else { wait?.cancel(); wait = nil }
            }.onEnded { _ in
                wait?.cancel(); wait = nil
                if !held, d > 54 { Touch.shared.play(.tap); nav.back() }
                held = false; withAnimation(.spring(duration: 0.35, bounce: 0.3)) { d = 0 }
            })
            .overlay(alignment: .topLeading) {
                GeometryReader { g in
                    let w = min(64, d * 0.5)
                    UnevenRoundedRectangle(bottomTrailingRadius: 90, topTrailingRadius: 90, style: .continuous).fill(prefs.accent.gradient)
                        .frame(width: w, height: 180).overlay(alignment: .trailing) { Image(systemName: d > 54 ? "chevron.left" : "circle.fill").font(.system(size: d > 54 ? 20 : 6, weight: .bold)).foregroundStyle(.black.opacity(0.7)).padding(.trailing, 10).opacity(w > 26 ? 1 : 0) }
                        .position(x: w / 2, y: y - g.frame(in: .global).minY)
                }.allowsHitTesting(false)
            }
            .accessibilityHidden(true)
    }
    private func arm() {
        wait?.cancel()
        wait = Task {
            try? await Task.sleep(for: .milliseconds(380))
            if Task.isCancelled { return }
            held = true; Touch.shared.play(.hold); withAnimation(.spring(duration: 0.35)) { d = 0 }; nav.open(.library)
        }
    }
}
