import SwiftUI

/// The shell every app lives in: a title, a way out, and the whole display.
struct AppFrame: View {
    let app: AppKind
    @Environment(Hub.self) private var hub
    @Environment(\.edges) private var e
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        // Overlays, so content that runs long can never push the title off the display.
        Color.ground.overlay { content.environment(\.onGlass, !app.immersive) }.clipped().overlay(alignment: .top) {
            HStack(spacing: 0) { Text(app == .music && !hub.songs.useApple ? "Glass Music" : app.name).font(.title2.weight(.semibold)); Spacer(); Dot(icon: "xmark", name: "Close", size: 46) { hub.stage.back() } }
                .padding(.leading, max(28, e.leading)).padding(.trailing, max(28, e.trailing)).padding(.top, e.top + 12).environment(\.colorScheme, app.immersive && !(app == .photos && hub.pictures.current == nil) ? .dark : scheme)
        }.foregroundStyle(Color.ink)
    }
    private var top: CGFloat { e.top + 70 }
    @ViewBuilder private var content: some View {
        switch app {
        case .library: EmptyView()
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

// MARK: Music

struct Cover: View {
    let song: Song?; var radius: CGFloat = 26
    @Environment(Hub.self) private var hub
    var body: some View {
        Color.clear.overlay {
            if let i = song?.image { Image(uiImage: i).resizable().scaledToFill() }
            else if let u = song?.art { AsyncImage(url: u, transaction: Transaction(animation: .easeOut(duration: 0.4))) { if let i = $0.image { i.resizable().scaledToFill() } else { blank } } }
            else if !hub.songs.useApple { Image("GlassMusic").resizable().scaledToFill() } else { blank }
        }.aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
    private var blank: some View { GeometryReader { g in ZStack { LinearGradient(colors: [Color(hex: 0x4294F5), Color(hex: 0x1C3F7C)], startPoint: .topLeading, endPoint: .bottomTrailing); Image(systemName: "music.note").font(.system(size: g.size.width * 0.34, weight: .medium)).foregroundStyle(.white.opacity(0.9)) } } }
}

/// The cover, the name and the controls. Its colours fill the room.
struct MusicApp: View {
    let top: CGFloat
    @Environment(Hub.self) private var hub
    @State private var drag: Double?
    private var songs: Songs { hub.songs }
    private var glass: Bool { !songs.useApple }
    private var song: Song? { songs.song }
    var body: some View {
        ZStack {
            if song?.art == nil && song?.image == nil { LinearGradient(colors: [Color(hex: 0x2B2E36), Color(hex: 0x0E0F12)], startPoint: .top, endPoint: .bottom) } else { Color.black.overlay { Cover(song: song, radius: 0).scaledToFill().scaleEffect(1.5).blur(radius: 90).opacity(0.65) }.overlay(.black.opacity(0.28)).clipped() }
            GeometryReader { g in
                HStack(spacing: 48) {
                    Cover(song: song, radius: 30).frame(width: min(440, g.size.height), height: min(440, g.size.height)).scaleEffect(!glass && !songs.playing ? 0.9 : 1).shadow(color: .black.opacity(0.4), radius: 34, y: 18).animation(.spring(duration: 0.6, bounce: 0.25), value: songs.playing)
                        .id(song?.title).transition(.asymmetric(insertion: .scale(scale: 0.86).combined(with: .opacity), removal: .scale(scale: 1.08).combined(with: .opacity)))
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 4) { Text(song?.title ?? (glass ? "Glass Music" : "Nothing playing")).font(.system(size: 40, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.6); Text(song?.artist ?? (!glass ? "Start something in Music" : songs.closed ? "iOS couldn’t open Glass Music. Check that it’s installed on this device." : "Your music, in your own app")).font(.title2).opacity(0.75).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
                        if glass { Wide(title: song == nil ? "Open Glass Music" : "Play", icon: "play.fill", strong: true) { songs.openGlass() }.frame(width: song == nil ? 250 : 190); recent } else { controls }
                        Tap(act: { withAnimation(.settle) { songs.useApple.toggle(); songs.closed = false }; if songs.useApple, !songs.appleOn { Task { await songs.allowApple() } } }) { Text(glass ? "Use Apple Music" : "Use Glass Music").font(.subheadline.weight(.medium)).padding(.horizontal, 20).frame(minHeight: 44).pane(Capsule(), press: true) }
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
        HStack { key("backward.fill", "Previous", 30) { songs.back() }; key(songs.playing ? "pause.fill" : "play.fill", "Play or pause", 50) { songs.toggle() }; key("forward.fill", "Next", 30) { songs.next() } }.padding(.vertical, 6).pane(Capsule())
    }
    private func key(_ i: String, _ n: String, _ s: CGFloat, _ f: @escaping () -> Void) -> some View { Tap(act: f) { Image(systemName: i).font(.system(size: s)).contentTransition(.symbolEffect(.replace)).frame(maxWidth: .infinity, minHeight: 70) }.accessibilityLabel(n) }
}
