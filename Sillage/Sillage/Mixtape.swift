import MusicKit
import SwiftUI

enum TapeIssue: LocalizedError {
    case unavailable, incomplete
    var errorDescription: String? {
        switch self {
        case .unavailable: return "Apple Music n’autorise pas l’écoute sur cet appareil. Vérifie ton abonnement et l’accès à MusicKit, ou ouvre le morceau dans Musique."
        case .incomplete: return "Certains morceaux sont indisponibles dans ton pays. Aucune playlist n’a été créée."
        }
    }
}

@MainActor
enum Playback {
    static func resolve(_ cuts: [Cut]) async throws -> [Song] {
        guard !cuts.isEmpty, await MusicAuthorization.request() == .authorized else { throw AppleIssue.denied }
        let ids = cuts.map { MusicItemID($0.id) }
        let request = MusicCatalogResourceRequest<Song>(matching: \.id, memberOf: ids)
        let result = try await request.response()
        let songs = ids.compactMap { id in result.items.first { $0.id == id } }
        guard songs.count == cuts.count else { throw TapeIssue.incomplete }
        return songs
    }
    static func play(_ cuts: [Cut]) async throws {
        let songs = try await resolve(cuts)
        guard try await MusicSubscription.current.canPlayCatalogContent else { throw TapeIssue.unavailable }
        let player = ApplicationMusicPlayer.shared
        player.queue = ApplicationMusicPlayer.Queue(for: songs)
        try await player.play()
    }
    static func export(_ cuts: [Cut], name: String) async throws {
        let songs = try await resolve(cuts)
        try await MusicLibrary.shared.createPlaylist(name: name, description: "Sélection Sillage", items: songs)
    }
}

struct TrackList: View {
    let album: Record
    @EnvironmentObject private var room: ListeningRoom
    @State private var addingTrack: MixTrack?
    @State private var songs = [Cut]()
    @State private var loading = false
    @State private var errorText: String?
    @State private var expanded = false
    @State private var playing = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Button {
                expanded.toggle()
                if songs.isEmpty && expanded {
                    loading = true
                    errorText = nil
                    Task {
                        defer { loading = false }
                        do { songs = try await Catalog.shared.tracks(album, country: room.publicCountry) }
                        catch { errorText = error.localizedDescription }
                    }
                }
            } label: {
                HStack {
                    Label("Titres de l’album", systemImage: "music.note.list").font(.headline)
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }.frame(minHeight: 44)
            }.disabled(loading)
            if expanded {
                if loading { ProgressView() }
                if let errorText { Text(errorText).font(.footnote).foregroundStyle(.secondary) }
                ForEach(songs) { cut in
                    HStack(spacing: 10) {
                        Button {
                            errorText = nil
                            if playing == cut.id {
                                ApplicationMusicPlayer.shared.pause()
                                playing = ""
                            } else {
                                Task {
                                    do { try await Playback.play([cut]); playing = cut.id }
                                    catch { playing = ""; errorText = error.localizedDescription }
                                }
                            }
                        } label: {
                            Image(systemName: playing == cut.id ? "pause.fill" : "play.fill").frame(width: 40, height: 44)
                        }.accessibilityLabel(playing == cut.id ? "Pause" : "Écouter " + cut.trackName)
                        Text(cut.trackName).font(.subheadline.weight(.medium))
                        Spacer()
                        Text(cut.duration).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Button { addingTrack = MixTrack.make(cut, on: album) } label: {
                            Image(systemName: "plus.circle").frame(width: 31, height: 44)
                        }.accessibilityLabel("Ajouter à une playlist")
                        Link(destination: cut.destination) { Image(systemName: "arrow.up.right").frame(width: 34, height: 44) }.accessibilityLabel("Ouvrir dans Musique")
                    }
                }
            }
        }.sheet(item: $addingTrack) { song in AddSong(track: song) }
    }
}

struct TapeView: View {
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    @State private var choices: [String:[Cut]] = [:]
    @State private var indexes: [String:Int] = [:]
    @State private var busy = false
    @State private var playing = false
    @State private var writing = false
    @State private var done = false
    @State private var message: String?
    @State private var confirm = false
    @State private var name = "Sillage · " + Date.now.formatted(date: .abbreviated, time: .omitted)
    @State private var length = 5
    @State private var retry = 0
    var selected: [Cut] {
        room.sequence.compactMap { album in
            guard let list = choices[album.id], !list.isEmpty else { return nil }
            return list[indexes[album.id, default: 0] % list.count]
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("UNE PISTE PAR DISQUE").kicker()
                    HStack(spacing: 4) {
                        ForEach(room.sequence.prefix(4)) { Cover(album: $0, radius: 5) }
                    }.frame(maxHeight: 160).clipShape(RoundedRectangle(cornerRadius: 16))
                    Text("Échange un morceau avec les flèches. Tu peux écouter ta sélection ou en faire une playlist dans Apple Music.").font(.subheadline).foregroundStyle(.secondary)
                    if room.focusedGuide == nil {
                        Picker("Titres", selection: $length) {
                            ForEach([3,5,7,10], id: \.self) { Text("\($0) titres").tag($0) }
                        }.pickerStyle(.segmented).onChange(of: length) { _, n in room.buildTape(n) }
                        Button("Nouveau tirage", systemImage: "shuffle") { room.buildTape(length, renew: true) }.disabled(busy || writing)
                    }
                    if busy { ProgressView("Préparation des pistes…") }
                    ForEach(room.sequence) { album in row(album) }
                    if !busy && selected.count < room.sequence.count {
                        Text("Les pistes indisponibles seront omises.").font(.footnote).foregroundStyle(.secondary)
                        Button("Réessayer") { retry += 1 }
                    }
                    if !selected.isEmpty && !busy {
                        GoldenButton(title: playing ? "Pause" : "Écouter · \(selected.count) titres", icon: playing ? "pause.fill" : "play.fill") {
                            if playing { ApplicationMusicPlayer.shared.pause(); playing = false }
                            else { perform(export: false) }
                        }.disabled(writing)
                        if !done {
                            Button { confirm = true } label: {
                                Label("Créer la playlist dans Apple Music", systemImage: "plus.circle").frame(maxWidth: .infinity, minHeight: 48)
                            }.disabled(writing)
                        }
                    }
                    if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                }.padding(21)
            }.roomSurface().navigationTitle("Ma mixtape").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .onAppear { if [3,5,7,10].contains(room.sequence.count) && room.focusedGuide == nil { length = room.sequence.count } }
            .task(id: room.sequence.map(\.id).joined(separator: ",") + "|\(retry)") { await prepare() }
            .alert("Ajouter \(selected.count) titres à une nouvelle playlist ?", isPresented: $confirm) {
                TextField("Nom de la playlist", text: $name)
                Button("Annuler", role: .cancel) {}
                Button("Créer") { perform(export: true) }.disabled(name.key.isEmpty)
            }
        }
    }
    private func row(_ album: Record) -> some View {
        let options = choices[album.id] ?? []
        let track = options.isEmpty ? nil : options[indexes[album.id, default: 0] % options.count]
        return HStack(spacing: 12) {
            Cover(album: album).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(track?.trackName ?? album.title).font(.subheadline.bold()).lineLimit(2)
                Text(album.artist).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if options.count > 1 {
                Button {
                    indexes[album.id, default: 0] += 1
                    done = false; playing = false; message = nil
                } label: { Image(systemName: "arrow.triangle.2.circlepath").frame(width: 36, height: 44) }
                    .disabled(writing).accessibilityLabel("Changer de titre")
            }
            Link(destination: track?.destination ?? album.destination) {
                Image(systemName: "arrow.up.forward").frame(width: 36, height: 44)
            }.accessibilityLabel("Ouvrir dans Apple Music")
        }
    }
    private func prepare() async {
        busy = true; done = false; message = nil; playing = false
        let country = room.publicCountry
        for album in room.sequence {
            guard !Task.isCancelled else { return }
            if choices[album.id] != nil { continue }
            if let tracks = try? await Catalog.shared.tracks(album, country: country), !tracks.isEmpty {
                guard !Task.isCancelled else { return }
                choices[album.id] = tracks
                let full = tracks.indices.filter { (tracks[$0].trackTimeMillis ?? 0) > 95000 }
                indexes[album.id] = full.randomElement() ?? 0
            }
        }
        if !Task.isCancelled { busy = false }
    }
    private func perform(export: Bool) {
        let cuts = selected
        writing = true; message = nil
        Task {
            defer { writing = false }
            do {
                if export {
                    try await Playback.export(cuts, name: name)
                    done = true; message = "Playlist créée dans Apple Music."
                } else {
                    try await Playback.play(cuts)
                    playing = true
                }
            } catch { message = error.localizedDescription + " Les flèches ouvrent chaque titre dans Musique." }
        }
    }
}
