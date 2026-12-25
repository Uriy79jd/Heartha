import SwiftUI

/// One place on the shelf: an app, or a widget in one of two sizes.
struct Slot: Codable, Identifiable, Equatable {
    var app: AppKind?
    var card: WidgetKind?
    var big = false
    var id: String { app?.rawValue ?? "card." + (card?.rawValue ?? "") }
    var name: String { app.map { $0 == .ask ? "Ask" : $0.name } ?? (card?.name ?? "") + " widget" }
    var wide: Int { card == nil ? 1 : 2 }
    var tall: Int { card != nil && big ? 2 : 1 }
    static let first: [Slot] = [Slot(card: .weather, big: true), Slot(app: .calendar), Slot(app: .timers), Slot(card: .song), Slot(app: .photos), Slot(app: .recipes), Slot(card: .event), Slot(app: .weather), Slot(app: .reminders), Slot(app: .cameras), Slot(app: .settings), Slot(card: .lights), Slot(card: .reminders)]

    /// Fills rows from the top left, each slot in the first gap it fits.
    static func pack(_ slots: [Slot], _ columns: Int) -> (spots: [String: (x: Int, y: Int)], rows: Int) {
        var taken = Set<Int>(), spots: [String: (x: Int, y: Int)] = [:], rows = 0
        for s in slots {
            var y = 0, done = false
            while !done {
                for x in 0...max(0, columns - s.wide) {
                    let cells = (0..<s.tall).flatMap { r in (0..<s.wide).map { (y + r) * 100 + x + $0 } }
                    if taken.isDisjoint(with: cells) { taken.formUnion(cells); spots[s.id] = (x, y); rows = max(rows, y + s.tall); done = true; break }
                }
                y += 1
            }
        }
        return (spots, rows)
    }
}

/// A sheet of glass over whatever is on the display, with apps and widgets on it. Hold anything to rearrange it.
struct Library: View {
    @Environment(Hub.self) private var hub
    @Environment(\.edges) private var e
    @State private var editing = false
    @State private var held: String?
    @State private var finger = CGPoint.zero
    @State private var grip = CGSize.zero
    @State private var moved = CGPoint.zero
    private var shelf: [Slot] { hub.settings.saved.shelf.filter { $0.app.map { !hub.settings.saved.pins.contains($0) } ?? true } }

    var body: some View {
        ZStack {
            Color.clear.contentShape(.rect).onTapGesture { hub.stage.back() }.accessibilityHidden(true)
            HStack(spacing: 0) {
                rail
                VStack(spacing: 2) { bar; GeometryReader { g in board(g.size) } }.padding(.leading, 6).padding(.trailing, 14)
            }
            .environment(\.onGlass, true)
            .contentShape(.rect(cornerRadius: 46)).onTapGesture { if editing { finish() } }
            .clipShape(.rect(cornerRadius: 46, style: .continuous)).glassEffect(.regular, in: .rect(cornerRadius: 46, style: .continuous))
            .padding(.horizontal, max(16, max(e.leading, e.trailing) - 4)).padding(.top, max(14, e.top + 6)).padding(.bottom, max(18, e.bottom + 4))
        }.foregroundStyle(Color.ink)
    }

    private var bar: some View {
        HStack(spacing: 10) {
            Text(editing ? "Edit" : "Apps").font(.title3.weight(.semibold)).contentTransition(.opacity).padding(.leading, 10); Spacer()
            if editing {
                Menu {
                    let shown = Set(hub.settings.saved.shelf.map(\.id)), apps = AppKind.allCases.filter { $0 != .library && !shown.contains($0.rawValue) && !hub.settings.saved.pins.contains($0) }, cards = WidgetKind.allCases.filter { !shown.contains("card." + $0.rawValue) }
                    Section("Widgets") { ForEach(cards) { k in Button(k.name) { add(Slot(card: k)) } } }
                    if !apps.isEmpty { Section("Apps") { ForEach(apps) { a in Button(a.name) { add(Slot(app: a)) } } } }
                } label: { Label("Add", systemImage: "plus").font(.headline).padding(.horizontal, 18).frame(height: 40).background(Color.raised, in: .capsule) }
                Tap(act: finish) { Text("Done").font(.headline).foregroundStyle(Color.paper).padding(.horizontal, 20).frame(height: 40).background(Color.ink, in: .capsule) }
            } else {
                Dot(icon: "square.on.square.dashed", name: "Edit apps", size: 40) { withAnimation(.settle) { editing = true } }
                Dot(icon: "xmark", name: "Close", size: 40) { hub.stage.back() }
            }
        }.frame(height: 44).padding(.top, 10)
    }
    private func finish() { withAnimation(.settle) { editing = false; held = nil } }
    private func add(_ s: Slot) { Feel.play(.on); withAnimation(.settle) { hub.settings.saved.shelf.append(s) } }

    // MARK: Pinned apps

    private var rail: some View {
        VStack(spacing: 0) {
            ForEach(hub.settings.saved.pins, id: \.self) { a in
                Tile(name: a == .ask ? "Ask" : a.name, editing: editing, lifted: false, tap: { if !editing { launch(a, $0) } }, lift: { _ in begin() }, move: { _ in }, drop: {}) { AppIcon(app: a, size: 56) }
                    .overlay(alignment: .topLeading) { if editing { badge("pin.slash.fill", "Unpin \(a.name)") { unpin(a) }.offset(x: -16, y: -16) } }.frame(maxHeight: .infinity).transition(.scale.combined(with: .opacity))
            }
            if editing { ForEach(0..<max(0, 4 - hub.settings.saved.pins.count), id: \.self) { _ in RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.ink.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])).frame(width: 54, height: 54).frame(maxHeight: .infinity) } }
        }.padding(.vertical, 8).frame(width: 84).frame(maxHeight: .infinity).background(Color.raised, in: .rect(cornerRadius: 36, style: .continuous)).padding(10)
    }
    private func begin() { Feel.play(.hold); withAnimation(.settle) { editing = true } }
    private func pin(_ a: AppKind) { guard hub.settings.saved.pins.count < 4 else { Feel.play(.off); hub.house.notice = "Four apps are pinned. Unpin one first."; return }; Feel.play(.on); withAnimation(.settle) { hub.settings.saved.pins.append(a) } }
    private func unpin(_ a: AppKind) { Feel.play(.off); withAnimation(.settle) { hub.settings.saved.pins.removeAll { $0 == a }; if !hub.settings.saved.shelf.contains(where: { $0.app == a }) { hub.settings.saved.shelf.append(Slot(app: a)) } } }
    private func beside(_ k: WidgetKind) {
        withAnimation(.settle) {
            if hub.settings.saved.beside.contains(k) { Feel.play(.off); hub.settings.saved.beside.removeAll { $0 == k }; hub.house.notice = "Removed from the clock screen" }
            else { Feel.play(.on); if hub.settings.saved.beside.count > 2 { hub.settings.saved.beside.removeFirst() }; hub.settings.saved.beside.append(k); hub.house.notice = "Pinned to the clock screen" }
        }
    }
    private func launch(_ a: AppKind, _ r: CGRect) { let s = UIScreen.main.bounds.size; Feel.play(.tap); hub.stage.open(a, from: s.width > 0 ? UnitPoint(x: r.midX / s.width, y: r.midY / s.height) : .center) }

    // MARK: Apps and widgets

    private func board(_ size: CGSize) -> some View {
        let row = min(150, max(86, (size.height - 8) / 3)), columns = max(4, Int(size.width / (row * 1.06))), cell = size.width / CGFloat(columns), list = shelf, packed = Slot.pack(list, columns)
        return ScrollView {
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: size.width, height: max(size.height - 8, CGFloat(packed.rows) * row))
                ForEach(list) { s in
                    let at = packed.spots[s.id] ?? (0, 0), home = CGPoint(x: CGFloat(at.x) * cell, y: CGFloat(at.y) * row), w = cell * CGFloat(s.wide), h = row * CGFloat(s.tall), up = held == s.id
                    Tile(name: s.name, editing: editing, lifted: up, tap: { if !editing { launch(s.app ?? Card.app(s.card ?? .clock), $0) } },
                         lift: { p in if !editing { begin() } else { Feel.play(.tap) }; grip = CGSize(width: p.x - home.x, height: p.y - home.y); finger = p; moved = p; withAnimation(.settle) { held = s.id } },
                         move: { p in finger = p; shift(s.id, p, cell, row, columns) }, drop: { if held != nil { Feel.play(.tap); withAnimation(.settle) { held = nil } } }) { face(s, row) }
                        .overlay { if editing && !up { badges(s, row) } }
                        .frame(width: w, height: h).offset(x: up ? finger.x - grip.width : home.x, y: up ? finger.y - grip.height : home.y).zIndex(up ? 1 : 0).transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }.coordinateSpace(.named("shelf")).padding(.top, 8)
        }.scrollIndicators(.hidden).scrollDisabled(held != nil).scrollBounceBehavior(.basedOnSize)
    }
    @ViewBuilder private func face(_ s: Slot, _ row: CGFloat) -> some View {
        if let a = s.app { VStack(spacing: 5) { AppIcon(app: a, size: min(84, row - 32)); Text(s.name).font(.footnote.weight(.medium)).lineLimit(1) }.frame(maxWidth: .infinity, maxHeight: .infinity) }
        else if let k = s.card { Card(kind: k, big: s.big).allowsHitTesting(!editing).padding(6) }
    }
    private func shift(_ id: String, _ p: CGPoint, _ cell: CGFloat, _ row: CGFloat, _ columns: Int) {
        guard hypot(p.x - moved.x, p.y - moved.y) > 18 else { return }
        let spots = Slot.pack(shelf, columns).spots
        guard let over = shelf.first(where: { s in guard s.id != id, let at = spots[s.id] else { return false }; return CGRect(x: CGFloat(at.x) * cell, y: CGFloat(at.y) * row, width: cell * CGFloat(s.wide), height: row * CGFloat(s.tall)).contains(p) }) else { return }
        var all = hub.settings.saved.shelf; guard let from = all.firstIndex(where: { $0.id == id }), let to = all.firstIndex(where: { $0.id == over.id }) else { return }
        moved = p; Feel.play(.tick); let s = all.remove(at: from); all.insert(s, at: min(to, all.count)); withAnimation(.settle) { hub.settings.saved.shelf = all }
    }
    private func badge(_ icon: String, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(.black.opacity(0.75)).frame(width: 26, height: 26).background(.white, in: .circle).shadow(color: .black.opacity(0.25), radius: 3, y: 1).frame(width: 40, height: 40).contentShape(.circle) }.buttonStyle(.plain).accessibilityLabel(name).transition(.scale.combined(with: .opacity))
    }
    @ViewBuilder private func badges(_ s: Slot, _ row: CGFloat) -> some View {
        let half = s.app == nil ? nil : (min(84, row - 32) / 2)
        ZStack {
            corner(half, .topLeading) { badge("minus", "Remove \(s.name)") { Feel.play(.off); withAnimation(.settle) { hub.settings.saved.shelf.removeAll { $0.id == s.id } } } }
            corner(half, .topTrailing) { if let a = s.app { badge("pin.fill", "Pin \(s.name)") { pin(a) } } else if let k = s.card { badge(hub.settings.saved.beside.contains(k) ? "pin.slash.fill" : "pin.fill", "Pin \(s.name)") { beside(k) } } }
            if s.card != nil { corner(nil, .bottomTrailing) { badge(s.big ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", "Resize \(s.name)") { Feel.play(.tap); if let i = hub.settings.saved.shelf.firstIndex(where: { $0.id == s.id }) { withAnimation(.settle) { hub.settings.saved.shelf[i].big.toggle() } } } } }
        }
    }
    /// Badges sit on the icon's own corners, or on the widget's.
    private func corner<V: View>(_ half: CGFloat?, _ at: Alignment, @ViewBuilder _ v: () -> V) -> some View {
        let inner = v()
        return Group { if let half { inner.offset(x: at == .topLeading ? -half + 2 : half - 2, y: -half - 8) } else { inner.offset(x: at == .topLeading ? -7 : 7, y: at == .bottomTrailing ? 7 : -7).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: at) } }
    }
}

/// Tap to open. Hold to lift, then drag. While editing it lifts sooner.
private struct Tile<Content: View>: View {
    let name: String; let editing: Bool; let lifted: Bool
    let tap: (CGRect) -> Void; let lift: (CGPoint) -> Void; let move: (CGPoint) -> Void; let drop: () -> Void
    @ViewBuilder var content: Content
    private enum Touch { case none, down, up }
    private final class Place { var rect = CGRect.zero }
    @GestureState private var touch = Touch.none
    @State private var place = Place()
    @State private var begun = false
    @State private var tilt = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        content.contentShape(.rect)
            .rotationEffect(.degrees(editing && !lifted && moves ? (tilt ? 0.9 : -0.9) : 0)).scaleEffect(lifted ? 1.07 : touch == .down ? 0.95 : 1).shadow(color: .black.opacity(lifted ? 0.3 : 0), radius: 18, y: 10)
            .animation(.spring(duration: 0.28, bounce: 0.3), value: touch).animation(.settle, value: lifted)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place.rect = $0 }
            .onTapGesture { tap(place.rect) }
            .gesture(LongPressGesture(minimumDuration: editing ? 0.14 : 0.42, maximumDistance: 10).sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("shelf")))
                .updating($touch) { v, t, _ in switch v { case .first(true): t = .down; case .second(true, _): t = .up; default: t = .none } }
                .onChanged { v in guard case .second(true, let d?) = v else { return }; if !begun { begun = true; lift(d.startLocation) } else { move(d.location) } })
            .onChange(of: touch) { _, t in if t == .none, begun { begun = false; drop() } }
            .onChange(of: editing) { _, on in if on, moves { withAnimation(.easeInOut(duration: 0.13).repeatForever(autoreverses: true)) { tilt = true } } else { withAnimation(.calm) { tilt = false } } }
            .accessibilityElement(children: editing ? .contain : .combine).accessibilityLabel(name).accessibilityAddTraits(.isButton).accessibilityAction { tap(place.rect) }
    }
    private var moves: Bool { !still && Demo.scene == nil }
}
