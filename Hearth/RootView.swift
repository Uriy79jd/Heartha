import SwiftUI

struct RootView: View {
    @Environment(Prefs.self) private var prefs
    @Environment(HomeStore.self) private var home
    @Environment(WeatherStore.self) private var weather
    @Environment(TimerStore.self) private var timers
    @Environment(Nav.self) private var nav
    @State private var offset: CGFloat = 0
    @State private var forward = true
    @State private var pull: CGFloat = 0

    var body: some View {
        @Bindable var nav = nav
        GeometryReader { g in
            ZStack {
                BackdropView(style: prefs.s.backdrop, weather: weather.now, calm: nav.app != nil || nav.ambient)
                VStack(spacing: 0) {
                    topBar.opacity(nav.ambient ? 0 : 1)
                    ScrollView(.horizontal) {
                        HStack(spacing: 0) {
                            ForEach(Page.allCases) { p in
                                page(p).containerRelativeFrame(.horizontal)
                                    .scrollTransition(.interactive, axis: .horizontal) { c, ph in c.opacity(1 - abs(ph.value) * 0.55).scaleEffect(1 - abs(ph.value) * 0.09).blur(radius: abs(ph.value) * 6) }
                                    .id(p)
                            }
                        }.scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging).scrollIndicators(.hidden).scrollPosition(id: $nav.page).defaultScrollAnchor(.center)
                    .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x / max(1, $0.containerSize.width) } action: { a, b in if abs(b - a) > 0.001 { forward = b > a }; offset = b }
                    bottomBar.opacity(nav.ambient ? 0 : 1)
                }
                .scaleEffect(nav.app != nil ? 0.92 : 1).opacity(nav.app != nil ? 0 : 1).allowsHitTesting(nav.app == nil && !nav.ambient)
                .accessibilityHidden(nav.app != nil)
                edgeGlow
                if let a = nav.app { AppHost(app: a).transition(.scale(scale: 0.86).combined(with: .opacity)).zIndex(2) }
                if nav.panel {
                    Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { nav.back() }.zIndex(3)
                    ControlPanel().frame(maxWidth: 400).padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .transition(.scale(scale: 0.7, anchor: .topTrailing).combined(with: .opacity).combined(with: .offset(y: -30))).zIndex(4)
                }
                if let t = timers.ringing { ringing(t).zIndex(6).transition(.move(edge: .bottom).combined(with: .opacity)) }
                if let m = home.message { Text(m).font(.headline).padding(.horizontal, 20).padding(.vertical, 13).glassEffect(.regular, in: .capsule).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 96).zIndex(5).transition(.move(edge: .bottom).combined(with: .opacity)) }
                EdgeSwipe().frame(width: 24).frame(maxWidth: .infinity, alignment: .leading).ignoresSafeArea().zIndex(7)
                if nav.ambient { Color.clear.contentShape(.rect).ignoresSafeArea().onTapGesture { wake() }.zIndex(8) }
            }
            .animation(.spring(duration: 0.45, bounce: 0.2), value: timers.ringing)
            .animation(.snappy, value: home.message)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in if Date().timeIntervalSince(nav.lastTouch) > 1 { nav.lastTouch = Date() } })
        .sheet(isPresented: Binding(get: { nav.device != nil }, set: { if !$0 { nav.device = nil } })) { if let d = nav.device { DeviceSheet(id: d) } }
        .sheet(isPresented: $nav.customize) { CustomizeSheet() }
        .sheet(isPresented: $nav.people) { PeopleSheet() }
        .task(id: home.message) { if home.message != nil { try? await Task.sleep(for: .seconds(2.4)); if !Task.isCancelled { home.message = nil } } }
        .task {
            shot()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if !nav.ambient, HearthApp.shot == nil, nav.app == nil, !nav.panel, nav.device == nil, !nav.customize, !nav.people, timers.ringing == nil, Date().timeIntervalSince(nav.lastTouch) > 75 {
                    withAnimation(.easeInOut(duration: 1.2)) { if nav.page != .photos { nav.page = .clock }; nav.ambient = true }
                }
            }
        }
        .onChange(of: timers.ringing) { _, t in if t != nil { wake() } }
    }
    private func wake() { nav.lastTouch = Date(); withAnimation(.easeOut(duration: 0.4)) { nav.ambient = false } }

    @ViewBuilder private func page(_ p: Page) -> some View {
        switch p { case .weather: WeatherPage(); case .today: TodayPage(); case .clock: ClockPage(); case .home: HomePage(); case .photos: PhotosPage() }
    }
    private var topBar: some View {
        HStack(spacing: 10) {
            Press { nav.people = true } label: { HStack(spacing: 9) { Avatar(person: prefs.person); Text(prefs.person?.name ?? "Guest").font(.headline) }.frame(minHeight: 44) }
            Spacer()
            if let t = timers.soonest {
                Press { nav.open(.timers) } label: {
                    TimelineView(.periodic(from: .now, by: 0.5)) { x in Label(clock(t.left(x.date)), systemImage: "timer").font(.headline.monospacedDigit()).foregroundStyle(.black).padding(.horizontal, 13).frame(height: 36).background(prefs.accent, in: .capsule) }
                }
            }
            HStack(spacing: 10) {
                if let w = weather.now { Label(Temp.text(w.c), systemImage: Forecast.symbol(w.code, w.day)).font(.headline).symbolRenderingMode(.multicolor) }
                Image(systemName: "switch.2").font(.headline)
            }
            .padding(.leading, 26).frame(minHeight: 44).contentShape(.rect)
            .onTapGesture { Touch.shared.play(.tap); withAnimation(.spring(duration: 0.4, bounce: 0.2)) { nav.panel = true } }
            .gesture(DragGesture(minimumDistance: 8).onChanged { d in if d.translation.height > 26, !nav.panel { Touch.shared.play(.tap); withAnimation(.spring(duration: 0.4, bounce: 0.2)) { nav.panel = true } } })
            .accessibilityElement(children: .combine).accessibilityLabel("Control panel").accessibilityAddTraits(.isButton)
        }
        .padding(.horizontal, 22).padding(.top, 8)
    }
    private var bottomBar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 7) { ForEach(Page.allCases) { p in Capsule().fill(.white.opacity(nav.page == p ? 1 : 0.4)).frame(width: nav.page == p ? 20 : 7, height: 7) } }.animation(.snappy, value: nav.page).accessibilityHidden(true)
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Press { nav.open(.ask) } label: { HStack { Image(systemName: "sparkle.magnifyingglass"); Text("Ask Hearth"); Spacer() }.foregroundStyle(.white.opacity(0.85)).font(.body.weight(.medium)).padding(.horizontal, 18).frame(height: 54).glassEffect(.regular.interactive(), in: .capsule) }
                    RoundButton(symbol: "square.grid.2x2.fill", label: "App Library", size: 54) { nav.open(.library) }
                }
            }.frame(maxWidth: 560)
        }
        .padding(.horizontal, 22).padding(.bottom, 8).padding(.top, 6)
    }
    /// Light at the side you are moving toward, strongest halfway between two screens.
    private var edgeGlow: some View {
        let f = offset - offset.rounded(.down), k = sin(Double(f) * .pi)
        return HStack {
            LinearGradient(colors: [prefs.accent.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 110).opacity(forward ? 0 : k)
            Spacer()
            LinearGradient(colors: [.clear, prefs.accent.opacity(0.75)], startPoint: .leading, endPoint: .trailing).frame(width: 110).opacity(forward ? k : 0)
        }.ignoresSafeArea().blendMode(.plusLighter).allowsHitTesting(false)
    }
    private func ringing(_ t: KitchenTimer) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "timer").font(.title2.weight(.bold)).symbolEffect(.wiggle, options: .repeating)
            VStack(alignment: .leading) { Text(t.name).font(.title3.bold()); Text("Time’s up").opacity(0.8) }
            Spacer()
            Press(kind: .off) { timers.silence() } label: { Text("Stop").font(.headline).foregroundStyle(.black).padding(.horizontal, 24).frame(height: 50).background(prefs.accent, in: .capsule) }
        }.padding(18).glassEffect(.regular, in: .rect(cornerRadius: 34)).frame(maxWidth: 560).padding(14).frame(maxHeight: .infinity, alignment: .bottom)
    }
    private func shot() {
        guard let s = HearthApp.shot else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            if let p = Page(rawValue: s) { nav.page = p }
            if let a = AppID(rawValue: s) { nav.app = a }
            if s == "panel" { nav.panel = true }
            if s == "device" { nav.page = .home; nav.device = "demo|1" }
            if s == "customize" { nav.customize = true }
        }
    }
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
