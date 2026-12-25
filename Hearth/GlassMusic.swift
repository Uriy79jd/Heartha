import SwiftUI

/// What Glass Music shares through its App Group: the song on now (or last played) and recent ones.
struct GlassNow: Codable, Equatable {
    struct Recent: Codable, Equatable, Identifiable { var id: String; var title: String; var artist: String; var artURL: URL? }
    var id: String; var title: String; var artist: String; var artURL: URL?; var recent: [Recent]?
}

@MainActor @Observable final class GlassStore {
    var now: GlassNow?
    var linked = false
    var installed = false
    private var box: UserDefaults?

    func start() {
        // Sideloading tools can rename the group, so look for any that Glass Music would use.
        for g in Signing.groups + ["group.com.example.glassmusic"] where FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) != nil { box = UserDefaults(suiteName: g); break }
        Task { while !Task.isCancelled { refresh(); try? await Task.sleep(for: .seconds(2)) } }
    }
    func refresh() {
        installed = UIApplication.shared.canOpenURL(URL(string: "glassmusic://play")!)
        guard let d = box?.data(forKey: "widgetNowPlaying"), let n = try? JSONDecoder().decode(GlassNow.self, from: d) else { linked = false; return }
        linked = true
        if n != now { withAnimation(.spring(duration: 0.6, bounce: 0.15)) { now = n } }
    }
    func play() { UIApplication.shared.open(URL(string: "glassmusic://play")!) }
}

struct Artwork: View {
    var image: UIImage?; var url: URL?; var radius: CGFloat = 24
    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit).overlay {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else if let url { AsyncImage(url: url, transaction: .init(animation: .easeOut(duration: 0.35))) { p in if let i = p.image { i.resizable().scaledToFill() } else { placeholder } } }
            else { placeholder }
        }.clipShape(.rect(cornerRadius: radius, style: .continuous))
    }
    private var placeholder: some View { ZStack { LinearGradient(colors: [Color(red: 0.26, green: 0.58, blue: 0.96), Color(red: 0.1, green: 0.2, blue: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing); Image(systemName: "music.note").font(.system(size: 60, weight: .semibold)).opacity(0.85) } }
}

/// Full-screen player. The cover sets the colour of the whole room.
struct MusicApp: View {
    @Environment(MusicStore.self) private var m
    @Environment(GlassStore.self) private var glass
    @Environment(\.insets) private var insets
    @State private var scrub: Double?
    @State private var apple = false
    private var useGlass: Bool { !apple && (glass.linked || glass.installed || !m.allowed) }
    var body: some View {
        GeometryReader { g in
            HStack(spacing: 34) {
                if useGlass { glassSide(g.size.height) } else { appleSide(g.size.height) }
            }.frame(width: g.size.width, height: g.size.height)
        }
        .padding(.leading, max(22, insets.leading)).padding(.trailing, max(22, insets.trailing)).padding(.bottom, max(20, insets.bottom) + 4)
        .task { while !Task.isCancelled { m.tick(); try? await Task.sleep(for: .seconds(0.5)) } }
    }
    @ViewBuilder private func glassSide(_ h: CGFloat) -> some View {
        Artwork(url: glass.now?.artURL, radius: 28).frame(width: min(420, h - 6)).shadow(color: .black.opacity(0.45), radius: 26, y: 14).id(glass.now?.id).transition(.asymmetric(insertion: .scale(scale: 0.8).combined(with: .opacity), removal: .scale(scale: 1.1).combined(with: .opacity)))
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(glass.now?.title ?? "Glass Music").font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.7).contentTransition(.opacity)
                Text(glass.now?.artist ?? (glass.installed ? "Play a song in Glass Music and it shows up here." : "Install Glass Music on this device to use it here.")).font(.title3).foregroundStyle(.white.opacity(0.8)).lineLimit(2)
            }
            if glass.installed { WideButton(title: glass.now == nil ? "Open Glass Music" : "Play in Glass Music", symbol: "play.fill", prominent: true) { glass.play() }.frame(maxWidth: 300) }
            if let r = glass.now?.recent, !r.isEmpty {
                Text("Recently played").font(.headline).padding(.top, 2)
                ScrollView(.horizontal) { HStack(alignment: .top, spacing: 12) { ForEach(r) { t in Press { glass.play() } label: { VStack(alignment: .leading, spacing: 5) { Artwork(url: t.artURL, radius: 14).frame(width: 84); Text(t.title).font(.footnote.weight(.semibold)).lineLimit(1) }.frame(width: 84) } } } }.scrollIndicators(.hidden)
            }
            Press { withAnimation(.snappy) { apple = true }; if !m.allowed { Task { await m.connect() } } } label: { Text("Use Apple Music instead").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8)).frame(minHeight: 44) }
        }.frame(maxWidth: 460, alignment: .leading)
    }
    @ViewBuilder private func appleSide(_ h: CGFloat) -> some View {
        Artwork(image: m.art, radius: 28).frame(width: min(420, h - 6)).scaleEffect(m.playing ? 1 : 0.9).shadow(color: .black.opacity(0.45), radius: 26, y: 14).animation(.spring(duration: 0.55, bounce: 0.35), value: m.playing)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) { Text(m.title ?? "Nothing playing").font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7); Text(m.artist ?? "Start something in Music").font(.title3).foregroundStyle(.white.opacity(0.8)).lineLimit(1) }
            if m.length > 0 {
                VStack(spacing: 2) {
                    Slider(value: Binding(get: { scrub ?? min(m.time, m.length) }, set: { scrub = $0 }), in: 0...m.length) { e in if !e, let s = scrub { m.seek(s); scrub = nil } }.tint(.white).accessibilityLabel("Song position")
                    HStack { Text(clock(scrub ?? m.time)); Spacer(); Text("-" + clock(m.length - (scrub ?? m.time))) }.font(.footnote.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                }
            }
            HStack { key("backward.fill", "Previous", 28) { m.back() }; key(m.playing ? "pause.fill" : "play.fill", "Play or pause", 44) { m.toggle() }; key("forward.fill", "Next", 28) { m.next() } }
            HStack(spacing: 12) { Image(systemName: "speaker.fill"); SystemVolume().frame(height: 34) }.foregroundStyle(.white.opacity(0.75))
            Press { withAnimation(.snappy) { apple = false } } label: { Text("Use Glass Music").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8)).frame(minHeight: 44) }
        }.frame(maxWidth: 460)
    }
    private func key(_ s: String, _ l: String, _ z: CGFloat, _ f: @escaping () -> Void) -> some View { Press(action: f) { Image(systemName: s).font(.system(size: z)).contentTransition(.symbolEffect(.replace)).frame(maxWidth: .infinity, minHeight: 62) }.accessibilityLabel(l) }
}
