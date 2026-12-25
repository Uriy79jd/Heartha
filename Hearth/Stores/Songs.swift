import MediaPlayer
import SwiftUI

struct Song: Equatable { var title: String; var artist: String; var art: URL?; var image: UIImage? }

/// Glass Music first, when it is installed. Apple Music as the other choice.
@MainActor @Observable final class Songs {
    struct Shared: Codable, Equatable {
        struct Past: Codable, Equatable, Identifiable { var id: String; var title: String; var artist: String; var artURL: URL? }
        var id: String; var title: String; var artist: String; var artURL: URL?; var recent: [Past]?
    }
    var glass: Shared?
    var glassHere = false
    var apple: Song?
    var playing = false
    var length = 0.0
    var time = 0.0
    var appleOn = MPMediaLibrary.authorizationStatus() == .authorized
    @ObservationIgnored private var player: MPMusicPlayerController?
    @ObservationIgnored private var box: UserDefaults?
    @ObservationIgnored private var item: MPMediaItem?
    private static let door = URL(string: "glassmusic://play")!

    /// Set when Glass Music could not be opened, so the screen can say why.
    var closed = false
    @ObservationIgnored private var settings: Settings?
    var useApple: Bool { get { settings?.saved.appleMusic ?? false } set { settings?.saved.appleMusic = newValue } }
    var song: Song? { useApple ? apple : glass.map { Song(title: $0.title, artist: $0.artist, art: $0.artURL) } }
    func begin(_ s: Settings) {
        settings = s
        box = (Profile.groups + ["group.com.example.glassmusic"]).first { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }.flatMap { UserDefaults(suiteName: $0) }
        if appleOn { attach() }
        Task { while !Task.isCancelled { beat(); try? await Task.sleep(for: .seconds(1)) } }
    }
    func allowApple() async {
        let answer = await withCheckedContinuation { k in MPMediaLibrary.requestAuthorization { k.resume(returning: $0) } }
        appleOn = answer == .authorized; if appleOn { attach() }
    }
    private func attach() { player = .systemMusicPlayer }
    private func beat() {
        let here = UIApplication.shared.canOpenURL(Self.door); if here != glassHere { glassHere = here }
        let found = box?.data(forKey: "widgetNowPlaying").flatMap { try? JSONDecoder().decode(Shared.self, from: $0) }
        if found != glass { withAnimation(.settle) { glass = found } }
        guard let player else { return }
        let on = player.playbackState == .playing; if on != playing { playing = on }
        if let t = player.nowPlayingItem, t.persistentID != item?.persistentID { item = t; length = t.playbackDuration; let next = Song(title: t.title ?? "Song", artist: t.artist ?? "", image: t.artwork?.image(at: CGSize(width: 800, height: 800))); withAnimation(.settle) { apple = next } }
        if apple != nil, player.currentPlaybackTime.isFinite { time = player.currentPlaybackTime }
    }
    func openGlass() { UIApplication.shared.open(Self.door) { [weak self] ok in withAnimation(.settle) { self?.closed = !ok } } }
    /// Glass Music plays in its own app; Apple Music is controlled from here.
    func toggle() { if !useApple { openGlass() } else { playing ? player?.pause() : player?.play(); playing.toggle() } }
    func next() { player?.skipToNextItem() }
    func back() { time > 4 ? player?.skipToBeginning() : player?.skipToPreviousItem() }
    func seek(_ t: Double) { player?.currentPlaybackTime = t; time = t }
}

struct Volume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView { let v = MPVolumeView(); v.tintColor = .label; return v }
    func updateUIView(_ v: MPVolumeView, context: Context) {}
}
