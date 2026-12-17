import SwiftUI
import UniformTypeIdentifiers

private enum PlayerPalette {
    static let background = Color.black
    static let panel = Color(red: 0.075, green: 0.08, blue: 0.09)
    static let muted = Color.white.opacity(0.58)
    static func accent(_ theme: String) -> Color {
        switch theme {
        case "purple": return Color(red: 0.73, green: 0.35, blue: 0.98)
        case "green": return Color(red: 0.20, green: 0.88, blue: 0.53)
        default: return Color(red: 1.0, green: 0.40, blue: 0.20)
        }
    }
}

@MainActor
private func text(_ store: PlayerStore, _ ru: String, _ en: String) -> String {
    store.language == "ru" ? ru : en
}

struct PlayerRootView: View {
    @EnvironmentObject private var store: PlayerStore
    @State private var showPlayer = false
    @State private var showStatus = false

    var body: some View {
        TabView {
            NavigationStack { HomeScreen(showPlayer: $showPlayer) }
                .tabItem { Label(text(store, "Главная", "Home"), systemImage: "house.fill") }
            NavigationStack { LibraryScreen(showPlayer: $showPlayer) }
                .tabItem { Label(text(store, "Медиатека", "Library"), systemImage: "square.stack.fill") }
            NavigationStack { PlaylistsScreen(showPlayer: $showPlayer) }
                .tabItem { Label(text(store, "Плейлисты", "Playlists"), systemImage: "music.note.list") }
        }
        .tint(PlayerPalette.accent(store.theme))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let song = store.currentSong {
                MiniPlayer(song: song) { showPlayer = true }
                    .padding(.horizontal, 10).padding(.bottom, 4)
                    .background(.black)
            }
        }
        .fileImporter(isPresented: $store.showImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await store.importURLs(urls) }
            case .failure(let error): store.statusMessage = error.localizedDescription
            }
        }
        .fullScreenCover(isPresented: $showPlayer) { NowPlayingScreen() }
        .onChange(of: store.statusMessage) { message in showStatus = message != nil }
        .alert(text(store, "Плеер", "Player"), isPresented: $showStatus) {
            Button(text(store, "ОК", "OK")) { store.statusMessage = nil }
        } message: { Text(store.statusMessage ?? "") }
    }
}

struct HomeScreen: View {
    @EnvironmentObject private var store: PlayerStore
    @Binding var showPlayer: Bool
    @State private var showCreate = false
    @State private var playlistName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 12) {
                    QuickTile(title: text(store, "Все треки", "All songs"), subtitle: "\(store.songs.count)", icon: "music.note", color: PlayerPalette.accent(store.theme)) {
                        store.play(store.sortedSongs); showPlayer = true
                    }
                    QuickTile(title: text(store, "Избранное", "Favorites"), subtitle: "\(store.favorites.count)", icon: "heart.fill", color: .pink) {
                        store.play(store.favoriteSongs); showPlayer = true
                    }
                }

                if store.songs.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "music.note.list").font(.system(size: 44)).foregroundStyle(PlayerPalette.accent(store.theme))
                        Text(text(store, "Добавь музыку", "Add music")).font(.title2.bold())
                        Text(text(store, "Выбери аудиофайлы в приложении «Файлы». Плеер скопирует их к себе и будет играть офлайн.", "Choose audio files in Files. The player copies them into its library for offline playback."))
                            .multilineTextAlignment(.center).foregroundStyle(PlayerPalette.muted)
                        Button(text(store, "Выбрать файлы", "Choose files")) { store.showImporter = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    if !store.recentSongs.isEmpty {
                        HomeSectionHeader(title: text(store, "Недавно слушали", "Recently played"))
                        ForEach(store.recentSongs.prefix(5)) { song in
                            SongRow(song: song, onTap: { store.play(store.recentSongs, at: store.recentSongs.firstIndex(of: song) ?? 0); showPlayer = true })
                        }
                    }
                    HomeSectionHeader(title: text(store, "Недавно добавлено", "Recently added"))
                    ForEach(store.songs.sorted { $0.dateAdded > $1.dateAdded }.prefix(5)) { song in
                        SongRow(song: song, onTap: { let list = store.songs.sorted { $0.dateAdded > $1.dateAdded }; store.play(list, at: list.firstIndex(of: song) ?? 0); showPlayer = true })
                    }
                    HomeSectionHeader(title: text(store, "Мои плейлисты", "My playlists"))
                    HStack {
                        Text(text(store, "Своя подборка", "Your collection")).font(.headline)
                        Spacer()
                        Button { playlistName = ""; showCreate = true } label: { Image(systemName: "plus.circle.fill").font(.title2) }
                    }
                    .padding(14).background(PlayerPalette.panel, in: RoundedRectangle(cornerRadius: 16))
                    .onTapGesture { playlistName = ""; showCreate = true }
                }
            }
            .padding(16)
        }
        .background(PlayerPalette.background.ignoresSafeArea())
        .navigationTitle("Deezer Amoled")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { store.showImporter = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel(text(store, "Добавить музыку", "Add music"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsScreen() } label: { Image(systemName: "gearshape") }
            }
        }
        .sheet(isPresented: $showCreate) {
            CreatePlaylistSheet(name: $playlistName) { store.createPlaylist(playlistName) }
                .presentationDetents([.medium])
        }
    }
}

struct LibraryScreen: View {
    @EnvironmentObject private var store: PlayerStore
    @Binding var showPlayer: Bool

    var body: some View {
        List {
            if !store.favoriteSongs.isEmpty {
                NavigationLink {
                    TrackCollectionScreen(showPlayer: $showPlayer, title: text(store, "Избранное", "Favorites"), songs: store.favoriteSongs)
                } label: { Label(text(store, "Избранное", "Favorites"), systemImage: "heart.fill") }
            }
            Section(text(store, "Альбомы", "Albums")) {
                ForEach(store.albumNames, id: \.self) { album in
                    let items = store.sortedSongs.filter { $0.album == album }
                    NavigationLink { TrackCollectionScreen(showPlayer: $showPlayer, title: album, songs: items) } label: {
                        Label { VStack(alignment: .leading) { Text(album); Text(items.first?.artist ?? "").font(.caption).foregroundStyle(PlayerPalette.muted) } } icon: { Artwork(song: items.first, size: 42) }
                    }
                }
            }
            Section(text(store, "Исполнители", "Artists")) {
                ForEach(store.artistNames, id: \.self) { artist in
                    let items = store.sortedSongs.filter { $0.artist == artist }
                    NavigationLink { TrackCollectionScreen(showPlayer: $showPlayer, title: artist, songs: items) } label: {
                        Label { Text(artist) } icon: { Image(systemName: "person.crop.circle.fill").font(.title2).foregroundStyle(PlayerPalette.accent(store.theme)) }
                    }
                }
            }
            Section(text(store, "Все композиции · \(store.songs.count)", "All songs · \(store.songs.count)")) {
                ForEach(store.filteredSongs) { song in
                    SongRow(song: song, onTap: { store.play(store.filteredSongs, at: store.filteredSongs.firstIndex(of: song) ?? 0); showPlayer = true })
                        .listRowBackground(PlayerPalette.background)
                }
            }
        }
        .scrollContentBackground(.hidden).background(PlayerPalette.background)
        .searchable(text: $store.query, prompt: text(store, "Название, артист или альбом", "Title, artist or album"))
        .navigationTitle(text(store, "Медиатека", "Library"))
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { store.showImporter = true } label: { Image(systemName: "plus") } } }
    }
}

struct PlaylistsScreen: View {
    @EnvironmentObject private var store: PlayerStore
    @Binding var showPlayer: Bool
    @State private var showCreate = false
    @State private var name = ""

    var body: some View {
        List {
            Section {
                NavigationLink {
                    TrackCollectionScreen(showPlayer: $showPlayer, title: text(store, "Избранное", "Favorites"), songs: store.favoriteSongs)
                } label: { Label(text(store, "Избранное", "Favorites"), systemImage: "heart.fill") }
            }
            Section(text(store, "Твои плейлисты", "Your playlists")) {
                ForEach(store.playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailScreen(showPlayer: $showPlayer, playlist: playlist)
                    } label: {
                        Label { VStack(alignment: .leading) { Text(playlist.name); Text(text(store, "\(playlist.songIDs.count) треков", "\(playlist.songIDs.count) songs")).font(.caption).foregroundStyle(PlayerPalette.muted) } } icon: { Image(systemName: "music.note.list").foregroundStyle(PlayerPalette.accent(store.theme)) }
                    }
                    .swipeActions {
                        Button(role: .destructive) { store.deletePlaylist(playlist) } label: { Label(text(store, "Удалить", "Delete"), systemImage: "trash") }
                    }
                }
                Button { name = ""; showCreate = true } label: { Label(text(store, "Создать плейлист", "Create playlist"), systemImage: "plus") }
            }
        }
        .scrollContentBackground(.hidden).background(PlayerPalette.background)
        .navigationTitle(text(store, "Плейлисты", "Playlists"))
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { name = ""; showCreate = true } label: { Image(systemName: "plus") } } }
        .sheet(isPresented: $showCreate) { CreatePlaylistSheet(name: $name) { store.createPlaylist(name) }.presentationDetents([.medium]) }
    }
}

struct PlaylistDetailScreen: View {
    @EnvironmentObject private var store: PlayerStore
    @Binding var showPlayer: Bool
    let playlist: UserPlaylist
    var body: some View {
        TrackCollectionScreen(showPlayer: $showPlayer, title: playlist.name, songs: store.songs(in: playlist))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .destructive) { store.deletePlaylist(playlist) } label: { Image(systemName: "trash") } } }
    }
}

struct TrackCollectionScreen: View {
    @EnvironmentObject private var store: PlayerStore
    @Binding var showPlayer: Bool
    let title: String
    let songs: [Song]
    var body: some View {
        List {
            if !songs.isEmpty {
                Button { store.play(songs); showPlayer = true } label: { Label(text(store, "Слушать всё", "Play all"), systemImage: "play.fill").foregroundStyle(PlayerPalette.accent(store.theme)) }
            }
            ForEach(songs) { song in
                SongRow(song: song, onTap: { store.play(songs, at: songs.firstIndex(of: song) ?? 0); showPlayer = true })
                    .listRowBackground(PlayerPalette.background)
            }
        }
        .scrollContentBackground(.hidden).background(PlayerPalette.background)
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
}

struct SongRow: View {
    @EnvironmentObject private var store: PlayerStore
    let song: Song
    let onTap: () -> Void
    @State private var showPlaylistPicker = false
    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) { Artwork(song: song, size: 46) }
                .buttonStyle(.plain)
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title).font(.body.weight(.medium)).lineLimit(1).foregroundStyle(.white)
                    Text([song.artist, song.album].filter { !$0.isEmpty }.joined(separator: " · ").ifEmpty("—"))
                        .font(.caption).lineLimit(1).foregroundStyle(PlayerPalette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            Button { store.toggleFavorite(song) } label: {
                Image(systemName: store.favorites.contains(song.id) ? "heart.fill" : "heart")
                    .foregroundStyle(store.favorites.contains(song.id) ? .pink : PlayerPalette.muted)
            }
            .buttonStyle(.plain)
            Menu {
                Button { store.play([song]) } label: { Label(text(store, "Слушать", "Play"), systemImage: "play") }
                Button { store.toggleFavorite(song) } label: { Label(text(store, "В избранное", "Toggle favorite"), systemImage: "heart") }
                if !store.playlists.isEmpty {
                    Menu(text(store, "Добавить в плейлист", "Add to playlist")) {
                        ForEach(store.playlists) { playlist in
                            Button(playlist.name) { store.addToPlaylist(playlist, song: song) }
                        }
                    }
                }
            } label: { Image(systemName: "ellipsis").foregroundStyle(PlayerPalette.muted).padding(.leading, 5) }
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $showPlaylistPicker) { PlaylistPickerSheet(song: song).presentationDetents([.medium]) }
    }
}

struct MiniPlayer: View {
    @EnvironmentObject private var store: PlayerStore
    let song: Song
    let open: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) { Artwork(song: song, size: 42) }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title).lineLimit(1).font(.subheadline.weight(.semibold))
                    Text(song.artist.isEmpty ? "Deezer Amoled" : song.artist).lineLimit(1).font(.caption).foregroundStyle(PlayerPalette.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            Button { store.togglePlayback() } label: { Image(systemName: store.isPlaying ? "pause.fill" : "play.fill").font(.title3).frame(width: 40, height: 44) }
            Button { store.next() } label: { Image(systemName: "forward.fill").font(.title3).frame(width: 34, height: 44) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(PlayerPalette.panel, in: RoundedRectangle(cornerRadius: 13))
        .overlay(alignment: .bottomLeading) {
            GeometryReader { geo in Capsule().fill(PlayerPalette.accent(store.theme)).frame(width: geo.size.width * (store.duration > 0 ? store.position / store.duration : 0), height: 2) }
        }
    }
}

struct NowPlayingScreen: View {
    @EnvironmentObject private var store: PlayerStore
    @Environment(\.dismiss) private var dismiss
    @State private var showQueue = false
    @State private var showSleep = false
    @State private var seeking = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Spacer(minLength: 10)
                Artwork(song: store.currentSong, size: 280)
                    .frame(maxWidth: .infinity).shadow(color: PlayerPalette.accent(store.theme).opacity(0.24), radius: 32)
                VStack(spacing: 5) {
                    Text(store.currentSong?.title ?? "").font(.title2.bold()).lineLimit(1)
                    Text(store.currentSong?.artist ?? "").font(.headline).foregroundStyle(PlayerPalette.muted).lineLimit(1)
                }.padding(.horizontal)

                VStack(spacing: 4) {
                    Slider(value: Binding(get: { store.position }, set: { if seeking { store.seek(to: $0) } }), in: 0...max(store.duration, 1), onEditingChanged: { editing in
                        seeking = editing
                        if !editing { store.seek(to: store.position) }
                    }).tint(PlayerPalette.accent(store.theme))
                    HStack { Text(timeLabel(store.position)); Spacer(); Text("−\(timeLabel(max(0, store.duration - store.position)))") }
                        .font(.caption.monospacedDigit()).foregroundStyle(PlayerPalette.muted)
                }.padding(.horizontal, 22)

                HStack(spacing: 30) {
                    Button { store.shuffle.toggle() } label: { Image(systemName: "shuffle").foregroundStyle(store.shuffle ? PlayerPalette.accent(store.theme) : PlayerPalette.muted) }
                    Button { store.previous() } label: { Image(systemName: "backward.end.fill").font(.title2) }
                    Button { store.togglePlayback() } label: { Image(systemName: store.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 66)).foregroundStyle(PlayerPalette.accent(store.theme)) }
                    Button { store.next() } label: { Image(systemName: "forward.end.fill").font(.title2) }
                    Button { store.repeatMode = (store.repeatMode + 1) % 3 } label: {
                        Image(systemName: store.repeatMode == 1 ? "repeat.1" : "repeat")
                            .foregroundStyle(store.repeatMode == 2 ? PlayerPalette.muted : PlayerPalette.accent(store.theme))
                    }
                }.buttonStyle(.plain)

                HStack {
                    Menu {
                        ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { value in
                            Button("\(value.formatted())×") { store.setSpeed(Float(value)) }
                        }
                    } label: { Label("\(store.speed.formatted())×", systemImage: "speedometer").frame(maxWidth: .infinity) }
                    Button { showQueue = true } label: { Label(text(store, "Очередь", "Queue"), systemImage: "list.bullet").frame(maxWidth: .infinity) }
                    Button { showSleep = true } label: { Label(store.sleepAtTrackEnd ? text(store, "До конца трека", "At track end") : (store.sleepMinutes > 0 ? "\(store.sleepMinutes) min" : text(store, "Таймер", "Sleep")), systemImage: "moon.zzz").frame(maxWidth: .infinity) }
                }
                .font(.subheadline).buttonStyle(.plain).foregroundStyle(PlayerPalette.muted)
                Spacer(minLength: 10)
            }
            .padding(.horizontal, 18)
            .background(PlayerPalette.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { dismiss() } label: { Image(systemName: "chevron.down") } }
                ToolbarItem(placement: .principal) { Text(text(store, "СЕЙЧАС ИГРАЕТ", "NOW PLAYING")).font(.caption.weight(.bold)).tracking(1).foregroundStyle(PlayerPalette.muted) }
                ToolbarItem(placement: .topBarTrailing) { Button { if let song = store.currentSong { store.toggleFavorite(song) } } label: { Image(systemName: store.currentSong.map { store.favorites.contains($0.id) } == true ? "heart.fill" : "heart") } }
            }
            .sheet(isPresented: $showQueue) { QueueSheet().presentationDetents([.medium, .large]) }
            .confirmationDialog(text(store, "Таймер сна", "Sleep timer"), isPresented: $showSleep, titleVisibility: .visible) {
                ForEach([15, 30, 45, 60], id: \.self) { mins in Button(text(store, "Через \(mins) минут", "In \(mins) minutes")) { store.setSleepTimer(minutes: mins) } }
                Button(text(store, "Отключить таймер", "Cancel timer"), role: .destructive) { store.setSleepTimer(minutes: 0) }
                Button(text(store, "После этого трека", "At end of this track")) { store.setSleepAtTrackEnd() }
                Button(text(store, "Отмена", "Cancel"), role: .cancel) { }
            }
        }
        .tint(PlayerPalette.accent(store.theme))
    }
}

struct QueueSheet: View {
    @EnvironmentObject private var store: PlayerStore
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.queueIDs.indices, id: \.self) { index in
                    let id = store.queueIDs[index]
                    if let song = store.song(id: id) {
                        HStack {
                            Button { store.play(store.queueIDs.compactMap { store.song(id: $0) }, at: index) } label: {
                                HStack { Artwork(song: song, size: 40); VStack(alignment: .leading) { Text(song.title); Text(song.artist).font(.caption).foregroundStyle(PlayerPalette.muted) }; Spacer(); if song.id == store.currentSongID { Image(systemName: "waveform").foregroundStyle(PlayerPalette.accent(store.theme)) } }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(PlayerPalette.background)
            .navigationTitle(text(store, "Очередь", "Queue"))
        }
    }
}

struct SettingsScreen: View {
    @EnvironmentObject private var store: PlayerStore
    var body: some View {
        Form {
            Section(text(store, "Язык", "Language")) {
                Picker(text(store, "Язык", "Language"), selection: Binding(get: { store.language }, set: store.setLanguage)) {
                    Text("Русский").tag("ru"); Text("English").tag("en")
                }.pickerStyle(.segmented)
            }
            Section(text(store, "Оформление", "Appearance")) {
                Picker(text(store, "Цвет акцента", "Accent colour"), selection: Binding(get: { store.theme }, set: store.setTheme)) {
                    Text(text(store, "Оранжевый", "Orange")).tag("orange")
                    Text(text(store, "Фиолетовый", "Purple")).tag("purple")
                    Text(text(store, "Зелёный", "Green")).tag("green")
                }
                Label(text(store, "Чёрная AMOLED-тема", "Pure black AMOLED theme"), systemImage: "moon.fill")
                    .foregroundStyle(PlayerPalette.muted)
            }
            Section(text(store, "Воспроизведение", "Playback")) {
                LabeledContent(text(store, "Файлов в медиатеке", "Songs in library"), value: "\(store.songs.count)")
                LabeledContent(text(store, "Поддерживается в этой версии", "Available in this version"), value: text(store, "Офлайн-аудио", "Offline audio"))
                Button { store.showImporter = true } label: { Label(text(store, "Добавить аудиофайлы", "Import audio files"), systemImage: "plus") }
            }
            Section {
                Text("Deezer Amoled · iOS\n" + text(store, "Музыка добавляется из приложения «Файлы».", "Add audio from the Files app."))
                    .font(.footnote).foregroundStyle(PlayerPalette.muted)
            }
        }
        .scrollContentBackground(.hidden).background(PlayerPalette.background)
        .navigationTitle(text(store, "Настройки", "Settings"))
    }
}

struct CreatePlaylistSheet: View {
    @EnvironmentObject private var store: PlayerStore
    @Environment(\.dismiss) private var dismiss
    @Binding var name: String
    let onCreate: () -> Void
    var body: some View {
        NavigationStack {
            Form {
                TextField(text(store, "Название плейлиста", "Playlist name"), text: $name)
            }
            .navigationTitle(text(store, "Новый плейлист", "New playlist"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(text(store, "Отмена", "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(text(store, "Создать", "Create")) { onCreate(); dismiss() }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }
    }
}

struct PlaylistPickerSheet: View {
    @EnvironmentObject private var store: PlayerStore
    @Environment(\.dismiss) private var dismiss
    let song: Song
    var body: some View {
        NavigationStack {
            List(store.playlists) { playlist in
                Button(playlist.name) { store.addToPlaylist(playlist, song: song); dismiss() }
            }
            .navigationTitle(text(store, "Добавить в плейлист", "Add to playlist"))
        }
    }
}

struct Artwork: View {
    let song: Song?
    var size: CGFloat
    var body: some View {
        Group {
            if let path = song?.artworkURL?.path, let image = UIImage(contentsOfFile: path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.16, green: 0.10, blue: 0.12), Color(red: 0.04, green: 0.045, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.38, weight: .medium)).foregroundStyle(PlayerPalette.accent("orange").opacity(0.85))
                }
            }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size > 100 ? 24 : 9))
    }
}

private struct QuickTile: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).foregroundStyle(color).frame(width: 36)
                VStack(alignment: .leading, spacing: 4) { Text(title).font(.subheadline.weight(.semibold)); Text(subtitle).font(.caption).foregroundStyle(PlayerPalette.muted) }
                Spacer(minLength: 0)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 75)
            .background(PlayerPalette.panel, in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain)
    }
}

private struct HomeSectionHeader: View {
    let title: String
    var body: some View { Text(title).font(.title3.bold()).padding(.top, 4) }
}

private func timeLabel(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0:00" }
    let value = Int(max(0, seconds))
    return "\(value / 60):\(String(format: "%02d", value % 60))"
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
