import SwiftUI
import MusicKit

struct CloudRow: View {
    let item: AppleShelf
    var body: some View {
        HStack(spacing: 13) {
            Jacket(url: item.art, radius: 11).frame(width: 65,height: 65)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.name).font(.headline).lineLimit(2)
                Text(item.item.curatorName ?? "Apple Music").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.contentShape(Rectangle())
    }
}

struct CloudDetail: View {
    let item: AppleShelf
    @EnvironmentObject private var studio: PlaylistStudio
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    @State private var songs = [MixTrack]()
    @State private var message: String?
    @State private var busy = true
    @State private var sending: MixTrack?
    @State private var saved = false
    @State private var adding = false
    @State private var skipped = 0
    var body: some View {
        NavigationStack {
            List {
                VStack(spacing: 13) {
                    Jacket(url: item.art, radius: 16).frame(width: 160, height: 160)
                    Text(item.name).font(.title2.bold()).multilineTextAlignment(.center)
                    if let curator = item.item.curatorName { Text(curator).foregroundStyle(.secondary) }
                    if let url = item.item.url { Link("Ouvrir dans Apple Music", destination: url) }
                    if busy { ProgressView() }
                    if !songs.isEmpty {
                        Text("\(songs.count) morceaux").font(.caption)
                        GoldenButton(title: saved ? "Copie conservée dans Sillage" : "Créer une copie modifiable", icon: saved ? "checkmark" : "square.on.square") {
                            saved = studio.save(StudioList(name: item.name, tracks: songs, color: 3))
                            if !saved { message = studio.archiveError }
                        }.disabled(saved)
                        Button("Écouter dans Sillage",systemImage:"play.fill") {
                            Task {
                                do { try await AppleLists.play(songs) }
                                catch { message = error.localizedDescription }
                            }
                        }
                    }
                    if item.library {
                        Button("Ajouter des titres", systemImage:"plus.circle") { adding = true }.disabled(busy)
                    }
                    if skipped > 0 { Text("\(skipped) entrées non musicales ou masquées sont omises.").font(.footnote).foregroundStyle(.secondary) }
                    if let message { Text(message).foregroundStyle(.secondary).font(.footnote) }
                }.frame(maxWidth:.infinity).padding(.vertical,10)
                ForEach(Array(songs.enumerated()), id:\.offset) { _, track in
                    HStack {
                        SongLine(track: track)
                        Button { sending = track } label: { Image(systemName:"text.badge.plus").frame(width:35,height:44) }.buttonStyle(.borderless)
                    }
                }
            }.navigationTitle("Apple Music").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .task { await load() }
            .sheet(item: $sending) { AddSong(track:$0) }
            .sheet(isPresented: $adding, onDismiss: { Task { await load() } }) { TrackPicker(apple: item) }
        }
    }
    private func load() async {
        busy = true; defer { busy = false }
        do {
            let fresh: AppleShelf
            if item.library { fresh = AppleShelf(item: try await AppleLists.fetch(item.id),library:true) }
            else { fresh = item }
            let response = try await AppleLists.contents(fresh)
            let ban = room.ban
            songs = item.library ? response.tracks : response.tracks.filter { $0.allowed(by: ban) }
            skipped = response.skipped + response.tracks.count - songs.count
            message = songs.isEmpty ? "Aucun morceau accessible." : nil
        } catch { message = error.localizedDescription }
    }
}

struct AddSong: View {
    let track: MixTrack
    @EnvironmentObject private var studio: PlaylistStudio
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var target: AppleShelf?
    @State private var message: String?
    @State private var busy = false
    var body: some View {
        NavigationStack {
            List {
                SongLine(track: track)
                if let message { Text(message).font(.subheadline).foregroundStyle(Color.honey) }
                Section("Nouvelle playlist sur cet iPhone") {
                    TextField("Nom de la playlist", text: $name)
                    Button("Créer avec ce titre") {
                        if studio.save(StudioList(name:name, tracks:[track])) { dismiss() }
                        else { message = studio.archiveError }
                    }.disabled(name.key.isEmpty)
                }
                Section("Mes listes manuelles") {
                    ForEach(studio.lists.filter { !$0.smart }) { item in
                        Button {
                            if studio.add(track, to:item) { dismiss() }
                            else { message = studio.archiveError ?? StudioError.duplicate.localizedDescription }
                        } label: { MixLine(item:item) }.buttonStyle(.plain)
                    }
                    Text("Pour une playlist intelligente, modifie ses règles ou crée une copie manuelle.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Apple Music") {
                    Button("Charger mes playlists Apple") { Task { await studio.loadApple() } }.disabled(studio.cloudBusy)
                    if let note = studio.cloudNote { Text(note).font(.footnote) }
                    ForEach(studio.apple) { item in
                        Button { target = item } label: { CloudRow(item: item) }.buttonStyle(.plain)
                    }
                }
            }.disabled(busy)
            .navigationTitle("Ajouter à une playlist").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .confirmationDialog("Ajouter à « \(target?.name ?? "") » dans Apple Music ?", isPresented: Binding(get: { target != nil },set: { if !$0 { target = nil } }), titleVisibility:.visible, presenting: target) { destination in
                Button("Ajouter") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await AppleLists.append(track,to:destination); dismiss() }
                        catch { message = error.localizedDescription }
                    }
                }
            }
        }
    }
}

struct TrackPicker: View {
    var listID: UUID? = nil
    var apple: AppleShelf? = nil
    @EnvironmentObject private var studio: PlaylistStudio
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    @State private var term = ""
    @State private var remote = [MixTrack]()
    @State private var busy = false
    @State private var confirm: MixTrack?
    @State private var message: String?
    @State private var sent = Set<String>()
    private var tracks: [MixTrack] {
        var seen = Set<String>()
        let local = term.key.isEmpty ? studio.feature.flatMap(\.tracks) : studio.find(term)
        return (remote + local).filter { seen.insert($0.id).inserted }
    }
    var body: some View {
        NavigationStack {
            List {
                Button("Rechercher aussi chez Apple",systemImage:"magnifyingglass") { lookup() }.disabled(term.key.isEmpty || busy)
                if busy { ProgressView() }
                if let message { Text(message).font(.footnote) }
                ForEach(tracks) { song in
                    let added = sent.contains(song.id) || listID.flatMap { studio.stored($0) }?.tracks.contains(where: { $0.id == song.id }) == true
                    Button {
                        if apple != nil { confirm = song }
                        else if let listID, let list = studio.stored(listID) {
                            if !studio.add(song,to:list) { message = studio.archiveError ?? StudioError.duplicate.localizedDescription }
                        }
                    } label: {
                        HStack {
                            SongLine(track:song)
                            Image(systemName: added ? "checkmark.circle.fill" : "plus.circle").foregroundStyle(Color.honey)
                        }
                    }.buttonStyle(.plain).disabled(added || busy)
                }
            }.searchable(text:$term, prompt:"Titre, artiste ou album").onSubmit(of:.search,lookup)
            .onChange(of:term) { _,_ in remote = []; message = nil }
            .navigationTitle("Ajouter des titres").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("OK") { dismiss() }.disabled(busy) } }
            .confirmationDialog("Ajouter « \(confirm?.title ?? "") » à \(apple?.name ?? "") dans Apple Music ?",isPresented: Binding(get: { confirm != nil },set: { if !$0 { confirm = nil } }),titleVisibility:.visible,presenting:confirm) { track in
                Button("Ajouter") {
                    guard let apple else { return }
                    busy = true
                    Task {
                        defer { busy = false }
                        do { try await AppleLists.append(track,to:apple); sent.insert(track.id); message = "Ajout confirmé." }
                        catch { message = error.localizedDescription }
                    }
                }
            }
        }
    }
    private func lookup() {
        let q = term
        guard !busy,!q.key.isEmpty else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let found = try await Catalog.shared.songs(q,country:room.publicCountry)
                if term == q { remote = found; if found.isEmpty { message = "Aucun titre dans le catalogue Apple." } }
            } catch { if term == q { message = error.localizedDescription } }
        }
    }
}
