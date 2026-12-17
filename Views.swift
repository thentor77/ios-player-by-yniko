import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject var p: PlayerStore
    @State private var full = false
    var body: some View {
        TabView {
            tab(TrackList(favoritesOnly: false)).tabItem { Label("Музыка", systemImage: "music.note") }
            tab(TrackList(favoritesOnly: true)).tabItem { Label("Любимое", systemImage: "heart") }
        }
        .sheet(isPresented: $full) { FullPlayer() }
    }
    private func tab(_ view: TrackList) -> some View {
        NavigationStack { view }.safeAreaInset(edge: .bottom) {
            if let t = p.current {
                HStack {
                    Cover(image: t.artwork, size: 44)
                    Text(t.title).lineLimit(1)
                    Spacer()
                    Button { p.toggle() } label: { Image(systemName: p.isPlaying ? "pause.fill" : "play.fill") }
                        .font(.title2)
                }
                .padding(10)
                .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 8)
                .onTapGesture { full = true }
            }
        }
    }
}

struct TrackList: View {
    @EnvironmentObject var p: PlayerStore
    let favoritesOnly: Bool
    @State private var query = ""
    @State private var importing = false

    var list: [Track] {
        p.tracks.filter {
            (!favoritesOnly || p.favorites.contains($0.id)) &&
            (query.isEmpty || "\($0.title) \($0.artist)".localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        List(list) { t in
            HStack {
                Cover(image: t.artwork, size: 48)
                VStack(alignment: .leading) {
                    Text(t.title).foregroundStyle(p.current == t ? .orange : .white)
                    Text(t.artist).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if p.favorites.contains(t.id) { Image(systemName: "heart.fill").foregroundStyle(.orange) }
            }
            .contentShape(Rectangle())
            .onTapGesture { p.play(t, from: list) }
            .swipeActions { Button("♥") { p.toggleFavorite(t) }.tint(.orange) }
            .listRowBackground(Color.black)
        }
        .listStyle(.plain)
        .background(Color.black)
        .searchable(text: $query, prompt: "Поиск")
        .navigationTitle(favoritesOnly ? "Любимое" : "Музыка")
        .toolbar { Button { importing = true } label: { Image(systemName: "plus") } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { r in
            if case .success(let urls) = r { Task { await p.importFiles(urls) } }
        }
    }
}

struct Cover: View {
    let image: UIImage?
    let size: CGFloat
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { Image(systemName: "music.note").foregroundStyle(.orange) }
        }
        .frame(width: size, height: size)
        .background(Color(white: 0.12))
        .clipShape(RoundedRectangle(cornerRadius: size / 8))
    }
}

struct FullPlayer: View {
    @EnvironmentObject var p: PlayerStore
    var body: some View {
        VStack(spacing: 24) {
            if let t = p.current {
                Cover(image: t.artwork, size: 300)
                Text(t.title).font(.title2.bold()).lineLimit(1)
                Text(t.artist).foregroundStyle(.secondary)
                Slider(value: Binding(get: { p.time }, set: { p.seek($0) }), in: 0...max(p.duration, 1))
                HStack(spacing: 32) {
                    button("shuffle", on: p.shuffle) { p.toggleShuffle() }
                    button("backward.fill") { p.previous() }
                    button(p.isPlaying ? "pause.circle.fill" : "play.circle.fill") { p.toggle() }
                    button("forward.fill") { p.next() }
                    button(p.repeatMode == .one ? "repeat.1" : "repeat", on: p.repeatMode != .off) { p.cycleRepeat() }
                }
                .font(.title)
                HStack(spacing: 40) {
                    button(p.favorites.contains(t.id) ? "heart.fill" : "heart") { p.toggleFavorite(t) }
                    Menu {
                        ForEach([15, 30, 60], id: \.self) { m in
                            Button("\(m) мин") { p.sleepUntil = Date().addingTimeInterval(Double(m * 60)) }
                        }
                        Button("Выключить") { p.sleepUntil = nil }
                    } label: { Image(systemName: p.sleepUntil == nil ? "moon" : "moon.fill") }
                }
                .font(.title2)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
    private func button(_ icon: String, on: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }.foregroundStyle(on ? .orange : .gray)
    }
}
