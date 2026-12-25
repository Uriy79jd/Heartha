import SwiftUI

/// The shell every app lives in: a title, a way out, and the whole display.
struct AppFrame: View {
    let app: AppKind
    @Environment(Hub.self) private var hub
    @Environment(\.edges) private var e
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // Overlays, so content that runs long can never push the title off the display.
        Color.ground.overlay { content }.clipped().overlay(alignment: .top) {
            HStack(spacing: 0) { Text(app == .music && hub.songs.glassHere ? "Glass Music" : app.name).font(.title2.weight(.semibold)); Spacer(); Dot(icon: "xmark", name: "Close", size: 46) { hub.stage.back() } }
                .padding(.leading, max(28, e.leading)).padding(.trailing, max(28, e.trailing)).padding(.top, e.top + 12).environment(\.colorScheme, app.immersive && !(app == .photos && hub.pictures.current == nil) ? .dark : scheme)
        }.foregroundStyle(Color.ink)
    }
    private var top: CGFloat { e.top + 70 }
    @ViewBuilder private var content: some View {
        switch app {
        case .library: Library().padding(.top, top)
        case .home: HomeView().padding(.top, top)
        case .calendar: CalendarView().padding(.top, top)
        case .weather: WeatherView(top: top)
        case .music: MusicApp(top: top)
        case .notes: NotesApp().padding(.top, top)
        case .reminders: RemindersApp().padding(.top, top)
        case .timers: TimersApp().padding(.top, top)
        case .recipes: RecipesApp().padding(.top, top)
        case .photos: PhotosView(top: top)
        case .cameras: CamerasView().padding(.top, top)
        case .ask: AskApp().padding(.top, top)
        case .settings: SettingsApp().padding(.top, top)
        }
    }
}

struct Library: View {
    @Environment(Hub.self) private var hub
    private final class Places { var of: [AppKind: CGRect] = [:] }
    @State private var places = Places()
    var body: some View {
        GeometryReader { g in
            let apps = AppKind.allCases.filter { $0 != .library }, across = 6
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: across), spacing: 0) {
                ForEach(Array(apps.enumerated()), id: \.element) { i, a in
                    Tap(act: { hub.stage.open(a, from: origin(a)) }) {
                        VStack(spacing: 10) {
                            Image(systemName: a.icon).font(.system(size: 34, weight: .medium)).foregroundStyle(.white).frame(width: 80, height: 80).background(a.color, in: .rect(cornerRadius: 22, style: .continuous))
                            Text(a == .ask ? "Ask" : a.name).font(.subheadline.weight(.medium)).lineLimit(1)
                        }.frame(maxWidth: .infinity)
                    }.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { places.of[a] = $0 }.frame(height: g.size.height / 2).arrive(i)
                }
            }
        }.margins()
    }
    private func origin(_ a: AppKind) -> UnitPoint { let s = UIScreen.main.bounds.size; guard let r = places.of[a], s.width > 0 else { return .center }; return UnitPoint(x: r.midX / s.width, y: r.midY / s.height) }
}

// MARK: Music

struct Cover: View {
    let song: Song?; var radius: CGFloat = 26
    var body: some View {
        Color.clear.overlay {
            if let i = song?.image { Image(uiImage: i).resizable().scaledToFill() }
            else if let u = song?.art { AsyncImage(url: u, transaction: Transaction(animation: .easeOut(duration: 0.4))) { if let i = $0.image { i.resizable().scaledToFill() } else { blank } } }
            else { blank }
        }.aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
    private var blank: some View { GeometryReader { g in ZStack { LinearGradient(colors: [Color(hex: 0x4294F5), Color(hex: 0x1C3F7C)], startPoint: .topLeading, endPoint: .bottomTrailing); Image(systemName: "music.note").font(.system(size: g.size.width * 0.34, weight: .medium)).foregroundStyle(.white.opacity(0.9)) } } }
}

/// The cover, the name and the controls. Its colours fill the room.
struct MusicApp: View {
    let top: CGFloat
    @Environment(Hub.self) private var hub
    @State private var wantApple = false
    @State private var drag: Double?
    private var songs: Songs { hub.songs }
    private var glass: Bool { !wantApple && (songs.glass != nil || songs.glassHere || !songs.appleOn) }
    private var song: Song? { glass ? songs.glass.map { Song(title: $0.title, artist: $0.artist, art: $0.artURL) } : songs.apple }
    var body: some View {
        ZStack {
            Color.black.overlay { Cover(song: song, radius: 0).scaledToFill().scaleEffect(1.5).blur(radius: 90).opacity(0.65) }.overlay(.black.opacity(0.28)).clipped()
            GeometryReader { g in
                HStack(spacing: 48) {
                    Cover(song: song, radius: 30).frame(width: min(440, g.size.height), height: min(440, g.size.height)).scaleEffect(!glass && !songs.playing ? 0.9 : 1).shadow(color: .black.opacity(0.4), radius: 34, y: 18).animation(.spring(duration: 0.6, bounce: 0.25), value: songs.playing)
                        .id(song?.title).transition(.asymmetric(insertion: .scale(scale: 0.86).combined(with: .opacity), removal: .scale(scale: 1.08).combined(with: .opacity)))
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 4) { Text(song?.title ?? (glass ? "Glass Music" : "Nothing playing")).font(.system(size: 40, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.6); Text(song?.artist ?? (songs.glassHere ? "Play a song and it shows up here" : glass ? "Install Glass Music on this device" : "Start something in Music")).font(.title2).opacity(0.7).lineLimit(2) }
                        if glass { if songs.glassHere { Wide(title: "Play", icon: "play.fill", strong: true) { songs.openGlass() }.frame(width: 190) }; recent } else { controls }
                        Tap(act: { withAnimation(.settle) { wantApple.toggle() }; if wantApple, !songs.appleOn { Task { await songs.allowApple() } } }) { Text(glass ? "Use Apple Music" : "Use Glass Music").font(.subheadline.weight(.medium)).opacity(0.7).frame(minHeight: 44) }
                    }.frame(maxWidth: 480, alignment: .leading).frame(maxHeight: .infinity)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }.padding(.top, top - 16).margins()
        }.environment(\.colorScheme, .dark).foregroundStyle(.white)
    }
    @ViewBuilder private var recent: some View {
        if let r = songs.glass?.recent, !r.isEmpty { ScrollView(.horizontal) { HStack(spacing: 14) { ForEach(r) { t in Tap(act: { songs.openGlass() }) { Cover(song: Song(title: t.title, artist: t.artist, art: t.artURL), radius: 14).frame(width: 72, height: 72) }.accessibilityLabel(t.title) } } }.scrollIndicators(.hidden) }
    }
    @ViewBuilder private var controls: some View {
        if songs.length > 0 {
            VStack(spacing: 6) {
                Slider(value: Binding(get: { drag ?? min(songs.time, songs.length) }, set: { drag = $0 }), in: 0...songs.length) { on in if !on, let d = drag { songs.seek(d); drag = nil } }.tint(.white).accessibilityLabel("Position")
                HStack { Text(countdown(drag ?? songs.time)); Spacer(); Text("-" + countdown(songs.length - (drag ?? songs.time))) }.font(.footnote.monospacedDigit()).opacity(0.7)
            }
        }
        HStack { key("backward.fill", "Previous", 30) { songs.back() }; key(songs.playing ? "pause.fill" : "play.fill", "Play or pause", 50) { songs.toggle() }; key("forward.fill", "Next", 30) { songs.next() } }
    }
    private func key(_ i: String, _ n: String, _ s: CGFloat, _ f: @escaping () -> Void) -> some View { Tap(act: f) { Image(systemName: i).font(.system(size: s)).contentTransition(.symbolEffect(.replace)).frame(maxWidth: .infinity, minHeight: 70) }.accessibilityLabel(n) }
}
