import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct Song: Identifiable, Codable, Hashable {
    var id: String
    var fileName: String
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var dateAdded: Date
    var artworkName: String?

    var url: URL { PlayerStore.documentsURL.appendingPathComponent(fileName) }
    var artworkURL: URL? {
        guard let artworkName else { return nil }
        return PlayerStore.documentsURL.appendingPathComponent(artworkName)
    }
}

struct UserPlaylist: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var songIDs: [String] = []
}

@MainActor
final class PlayerStore: ObservableObject {
    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    @Published private(set) var songs: [Song] = []
    @Published private(set) var favorites: Set<String> = []
    @Published private(set) var playlists: [UserPlaylist] = []
    @Published private(set) var recentIDs: [String] = []
    @Published private(set) var queueIDs: [String] = []
    @Published private(set) var currentSongID: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var position: Double = 0
    @Published private(set) var duration: Double = 0
    @Published var speed: Float = 1
    @Published var shuffle = false
    @Published var repeatMode = 0 // 0: all, 1: one, 2: off
    @Published var language: String
    @Published var theme: String
    @Published var query = ""
    @Published var showImporter = false
    @Published var sleepMinutes = 0
    @Published var sleepAtTrackEnd = false
    @Published var statusMessage: String?

    let player = AVPlayer()
    private var tick: Any?
    private var endObserver: NSObjectProtocol?
    private var sleepTimer: Timer?
    private let defaults = UserDefaults.standard

    var currentSong: Song? { songs.first { $0.id == currentSongID } }
    var sortedSongs: [Song] { songs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
    var filteredSongs: [Song] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return sortedSongs }
        return sortedSongs.filter {
            $0.title.localizedCaseInsensitiveContains(query) ||
            $0.artist.localizedCaseInsensitiveContains(query) ||
            $0.album.localizedCaseInsensitiveContains(query)
        }
    }
    var recentSongs: [Song] { recentIDs.compactMap { song(id: $0) } }
    var favoriteSongs: [Song] { sortedSongs.filter { favorites.contains($0.id) } }
    var albumNames: [String] { Array(Set(songs.map(\.album).filter { !$0.isEmpty })).sorted() }
    var artistNames: [String] { Array(Set(songs.map(\.artist).filter { !$0.isEmpty })).sorted() }

    init() {
        language = defaults.string(forKey: "language") ?? (Locale.current.language.languageCode?.identifier == "ru" ? "ru" : "en")
        theme = defaults.string(forKey: "theme") ?? "orange"
        favorites = Set(defaults.stringArray(forKey: "favorites") ?? [])
        recentIDs = defaults.stringArray(forKey: "recents") ?? []
        playlists = (try? JSONDecoder().decode([UserPlaylist].self, from: defaults.data(forKey: "playlists") ?? Data())) ?? []
        loadLocalFiles()
        configureAudio()
        installRemoteCommands()
        tick = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.4, preferredTimescale: 600), queue: .main) { [weak self] _ in
            guard let self else { return }
            self.position = self.player.currentTime().seconds.isFinite ? self.player.currentTime().seconds : 0
            self.duration = self.player.currentItem?.duration.seconds.isFinite == true ? self.player.currentItem!.duration.seconds : 0
            self.updateNowPlaying()
        }
    }

    deinit {
        if let tick { player.removeTimeObserver(tick) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        sleepTimer?.invalidate()
    }

    private func configureAudio() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { statusMessage = error.localizedDescription }
    }

    private func installRemoteCommands() {
        let remote = MPRemoteCommandCenter.shared()
        remote.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        remote.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        remote.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        remote.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
        remote.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: event.positionTime) }
            return .success
        }
    }

    private func loadLocalFiles() {
        if let data = defaults.data(forKey: "songs"), let saved = try? JSONDecoder().decode([Song].self, from: data) {
            songs = saved.filter { FileManager.default.fileExists(atPath: $0.url.path) }
        }
        // Files are copied into Documents only by the import action below. Do not
        // re-import loose files here: the original files may be leftovers from an
        // interrupted copy and would otherwise be duplicated on every launch.
    }

    func importURLs(_ urls: [URL]) async {
        var added = 0
        for source in urls {
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            let ext = source.pathExtension.isEmpty ? "audio" : source.pathExtension
            let target = Self.documentsURL.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            do {
                try FileManager.default.copyItem(at: source, to: target)
                let asset = AVURLAsset(url: target)
                let metadata = try await asset.load(.commonMetadata)
                func tag(_ key: String) -> String? {
                    metadata.first { $0.commonKey?.rawValue == key }?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                let title = tag("title")?.nilIfEmpty ?? source.deletingPathExtension().lastPathComponent
                let loadedDuration = try? await asset.load(.duration)
                let durationValue = loadedDuration?.seconds ?? 0
                var artName: String?
                if let bytes = metadata.first(where: { $0.commonKey?.rawValue == "artwork" })?.dataValue {
                    let name = UUID().uuidString + ".jpg"
                    if let image = UIImage(data: bytes), let jpeg = image.jpegData(compressionQuality: 0.88) {
                        try? jpeg.write(to: Self.documentsURL.appendingPathComponent(name), options: .atomic)
                        artName = name
                    }
                }
                let song = Song(id: UUID().uuidString, fileName: target.lastPathComponent, title: title,
                                artist: tag("artist") ?? "", album: tag("albumName") ?? "",
                                duration: durationValue.isFinite ? durationValue : 0, dateAdded: .now, artworkName: artName)
                songs.append(song)
                added += 1
            } catch {
                try? FileManager.default.removeItem(at: target)
                statusMessage = "Не удалось импортировать \(source.lastPathComponent): \(error.localizedDescription)"
            }
        }
        persistSongs()
        if added > 0 { statusMessage = language == "ru" ? "Добавлено: \(added)" : "Added: \(added)" }
    }

    func song(id: String) -> Song? { songs.first { $0.id == id } }

    func play(_ list: [Song]? = nil, at index: Int = 0, shuffle newShuffle: Bool? = nil) {
        let items = list ?? sortedSongs
        guard !items.isEmpty else { return }
        if let newShuffle { shuffle = newShuffle }
        queueIDs = items.map(\.id)
        let start = min(max(index, 0), queueIDs.count - 1)
        playQueueIndex(start)
    }

    private func playQueueIndex(_ index: Int) {
        guard queueIDs.indices.contains(index), let song = song(id: queueIDs[index]) else { return }
        currentSongID = song.id
        player.replaceCurrentItem(with: AVPlayerItem(url: song.url))
        player.rate = speed
        player.play()
        isPlaying = true
        duration = song.duration
        position = 0
        recentIDs.removeAll { $0 == song.id }
        recentIDs.insert(song.id, at: 0)
        recentIDs = Array(recentIDs.prefix(30))
        defaults.set(recentIDs, forKey: "recents")
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.trackEnded() }
        }
        updateNowPlaying()
    }

    func play() { player.playImmediately(atRate: speed); isPlaying = true; updateNowPlaying() }
    func pause() { player.pause(); isPlaying = false; updateNowPlaying() }
    func togglePlayback() { isPlaying ? pause() : play() }
    func seek(to seconds: Double) { player.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600)) }
    func setSpeed(_ value: Float) { speed = value; if isPlaying { player.rate = value } }

    func next() {
        guard !queueIDs.isEmpty else { return }
        if shuffle, queueIDs.count > 1 {
            let choices = queueIDs.indices.filter { queueIDs[$0] != currentSongID }
            if let pick = choices.randomElement() { playQueueIndex(pick); return }
        }
        let nextIndex = (queueIDs.firstIndex(of: currentSongID ?? "") ?? -1) + 1
        if nextIndex < queueIDs.count { playQueueIndex(nextIndex) }
        else if repeatMode == 0 { playQueueIndex(0) }
        else { pause(); seek(to: 0) }
    }

    func previous() {
        if position > 3 { seek(to: 0); return }
        guard let current = queueIDs.firstIndex(of: currentSongID ?? "") else { return }
        playQueueIndex(current > 0 ? current - 1 : (repeatMode == 0 ? queueIDs.count - 1 : 0))
    }

    private func trackEnded() {
        if sleepAtTrackEnd {
            sleepAtTrackEnd = false
            pause()
            return
        }
        if repeatMode == 1 { seek(to: 0); play() } else { next() }
    }

    func toggleFavorite(_ song: Song) {
        if !favorites.insert(song.id).inserted { favorites.remove(song.id) }
        defaults.set(Array(favorites), forKey: "favorites")
    }

    func createPlaylist(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        playlists.append(UserPlaylist(name: clean))
        persistPlaylists()
    }

    func addToPlaylist(_ playlist: UserPlaylist, song: Song) {
        guard let i = playlists.firstIndex(where: { $0.id == playlist.id }), !playlists[i].songIDs.contains(song.id) else { return }
        playlists[i].songIDs.append(song.id); persistPlaylists()
    }

    func songs(in playlist: UserPlaylist) -> [Song] { playlist.songIDs.compactMap { song(id: $0) } }
    func deletePlaylist(_ playlist: UserPlaylist) { playlists.removeAll { $0.id == playlist.id }; persistPlaylists() }
    func setLanguage(_ value: String) { language = value; defaults.set(value, forKey: "language") }
    func setTheme(_ value: String) { theme = value; defaults.set(value, forKey: "theme") }

    func setSleepTimer(minutes: Int) {
        sleepTimer?.invalidate(); sleepMinutes = minutes; sleepAtTrackEnd = false
        guard minutes > 0 else { return }
        sleepTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes * 60), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.pause(); self?.sleepMinutes = 0 }
        }
    }

    func setSleepAtTrackEnd() {
        sleepTimer?.invalidate(); sleepMinutes = 0; sleepAtTrackEnd = true
    }

    private func persistSongs() {
        if let data = try? JSONEncoder().encode(songs) { defaults.set(data, forKey: "songs") }
    }
    private func persistPlaylists() {
        if let data = try? JSONEncoder().encode(playlists) { defaults.set(data, forKey: "playlists") }
    }

    private func updateNowPlaying() {
        guard let song = currentSong else { return }
        var info: [String: Any] = [MPMediaItemPropertyTitle: song.title,
                                   MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
                                   MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? speed : 0,
                                   MPMediaItemPropertyPlaybackDuration: duration]
        if !song.artist.isEmpty { info[MPMediaItemPropertyArtist] = song.artist }
        if !song.album.isEmpty { info[MPMediaItemPropertyAlbumTitle] = song.album }
        if let url = song.artworkURL, let image = UIImage(contentsOfFile: url.path) {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
