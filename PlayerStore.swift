import AVFoundation
import MediaPlayer
import SwiftUI

struct Track: Identifiable, Equatable {
    let id: String          // имя файла: путь к контейнеру приложения может меняться
    let url: URL
    let title: String
    let artist: String
    let artwork: UIImage?
}

enum RepeatMode { case off, all, one }

@MainActor
final class PlayerStore: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var tracks: [Track] = []
    @Published var queue: [Track] = []
    @Published var current: Track?
    @Published var isPlaying = false
    @Published var time: TimeInterval = 0
    @Published var shuffle = false
    @Published var repeatMode = RepeatMode.all
    @Published var sleepUntil: Date?
    @Published var favorites = Set(UserDefaults.standard.stringArray(forKey: "favs") ?? []) {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "favs") }
    }

    private var audio: AVAudioPlayer?
    private var timer: Timer?
    private let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var duration: TimeInterval { audio?.duration ?? 0 }

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        setupRemote()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.sync() }
        }
        Task { await reload() }
    }

    func importFiles(_ urls: [URL]) async {
        for src in urls {
            let access = src.startAccessingSecurityScopedResource()
            try? FileManager.default.copyItem(at: src, to: docs.appendingPathComponent(src.lastPathComponent))
            if access { src.stopAccessingSecurityScopedResource() }
        }
        await reload()
    }

    func reload() async {
        let types = ["mp3", "m4a", "flac", "wav", "aac", "aiff"]
        let files = (try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        var result: [Track] = []
        for url in files where types.contains(url.pathExtension.lowercased()) {
            let meta = (try? await AVURLAsset(url: url).load(.commonMetadata)) ?? []
            var title = url.deletingPathExtension().lastPathComponent
            var artist = ""
            var art: UIImage?
            for item in meta {
                switch item.commonKey {
                case .commonKeyTitle: title = (try? await item.load(.stringValue)) ?? title
                case .commonKeyArtist: artist = (try? await item.load(.stringValue)) ?? ""
                case .commonKeyArtwork: art = (try? await item.load(.dataValue)).flatMap(UIImage.init(data:))
                default: break
                }
            }
            let parts = title.components(separatedBy: " - ")
            if artist.isEmpty && parts.count > 1 {
                artist = parts[0]
                title = parts.dropFirst().joined(separator: " - ")
            }
            result.append(Track(id: url.lastPathComponent, url: url, title: title, artist: artist, artwork: art))
        }
        tracks = result.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func play(_ track: Track, from list: [Track]) {
        queue = shuffle ? [track] + list.filter { $0 != track }.shuffled() : list
        start(track)
    }

    private func start(_ track: Track) {
        guard let p = try? AVAudioPlayer(contentsOf: track.url) else { return }
        audio?.stop()
        audio = p
        p.delegate = self
        try? AVAudioSession.sharedInstance().setActive(true)
        p.play()
        current = track
        time = 0
        sync()
    }

    func toggle() {
        guard let p = audio else { return }
        if p.isPlaying { p.pause() } else { p.play() }
        sync()
    }

    func next(auto: Bool = false) {
        guard let c = current, let i = queue.firstIndex(of: c) else { return }
        if auto && repeatMode == .one { start(c) }
        else if i + 1 < queue.count { start(queue[i + 1]) }
        else if repeatMode != .off { start(queue[0]) }
        else { sync() }
    }

    func previous() {
        guard let c = current, let i = queue.firstIndex(of: c) else { return }
        if time > 3 || i == 0 { seek(0) } else { start(queue[i - 1]) }
    }

    func seek(_ t: TimeInterval) {
        audio?.currentTime = t
        time = t
        sync()
    }

    func toggleShuffle() {
        shuffle.toggle()
        guard let c = current else { return }
        queue = shuffle ? [c] + queue.filter { $0 != c }.shuffled()
            : tracks.filter { queue.contains($0) }
    }

    func cycleRepeat() {
        repeatMode = repeatMode == .all ? .one : repeatMode == .one ? .off : .all
    }

    func toggleFavorite(_ t: Track) {
        if favorites.remove(t.id) == nil { favorites.insert(t.id) }
    }

    private func tick() {
        time = audio?.currentTime ?? 0
        if let end = sleepUntil, Date() >= end {
            audio?.pause()
            sleepUntil = nil
            sync()
        }
    }

    private func sync() {
        isPlaying = audio?.isPlaying ?? false
        guard let t = current else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: audio?.currentTime ?? 0,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let img = t.artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        func on(_ cmd: MPRemoteCommand, _ action: @escaping @MainActor () -> Void) {
            cmd.addTarget { _ in
                Task { @MainActor in action() }
                return .success
            }
        }
        on(c.playCommand) { [weak self] in if self?.isPlaying == false { self?.toggle() } }
        on(c.pauseCommand) { [weak self] in if self?.isPlaying == true { self?.toggle() } }
        on(c.nextTrackCommand) { [weak self] in self?.next() }
        on(c.previousTrackCommand) { [weak self] in self?.previous() }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.next(auto: true) }
    }
}
