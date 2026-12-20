import SwiftUI
import MusicKit

struct PlaylistHome: View {
    @EnvironmentObject private var studio: PlaylistStudio
    @EnvironmentObject private var room: ListeningRoom
    @State private var mode = 0
    @State private var term = ""
    @State private var appleSheet: AppleShelf?
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 19) {
                PageTitle(tag: "Studio Sillage", title: "Playlists")
                HStack(spacing: 12) {
                    create(true, "Intelligente", "wand.and.stars", .honey)
                    create(false, "Manuelle", "music.note.list", .mint)
                }
                Picker("Bibliothèque", selection: $mode) {
                    Text("Mes listes").tag(0)
                    Text("Intelligentes").tag(1)
                    Text("Apple Music").tag(2)
                }.pickerStyle(.segmented)
                if !studio.lists.isEmpty || mode == 2 {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Filtrer mes playlists", text: $term).autocorrectionDisabled()
                        if !term.isEmpty { Button { term = "" } label: { Image(systemName: "xmark.circle.fill") } }
                    }.padding(.horizontal,16).frame(height: 44).frosted()
                }
                if let issue = studio.archiveError { Text(issue).font(.footnote).foregroundStyle(.orange) }
                if mode == 2 {
                    appleSection
                } else {
                    if filtered.isEmpty {
                        if term.isEmpty {
                            Text("Garde une sélection ou crée ta première playlist. Les listes intelligentes s’adaptent à tes règles et à tes écoutes.").font(.subheadline).foregroundStyle(.secondary)
                        } else { Text("Aucun résultat").foregroundStyle(.secondary) }
                    }
                    ForEach(filtered) { item in
                        Button { studio.showing = item } label: { MixLine(item: item) }.buttonStyle(.plain)
                            .contextMenu {
                                Button(item.pinned ? "Désépingler" : "Épingler", systemImage: "pin") {
                                    var copy = item; copy.pinned.toggle(); studio.save(copy)
                                }
                                Button("Modifier", systemImage: "pencil") { studio.editing = item }
                                Button("Copie manuelle", systemImage: "doc.on.doc") { studio.save(item.copyAsManual()) }
                            }
                    }
                    Divider()
                    Text("À essayer").font(.system(.title2, design: .serif, weight: .bold))
                    ForEach(studio.feature.prefix(4)) { item in
                        Button { studio.showing = item } label: { MixLine(item: item) }.buttonStyle(.plain)
                    }
                }
            }.padding(.horizontal,20).padding(.vertical,16)
        }.roomSurface().scrollDismissesKeyboard(.interactively)
            .sheet(item: $appleSheet) { item in CloudDetail(item: item) }
            .refreshable { if mode == 2 { await studio.loadApple() } else { studio.refresh() } }
    }
    private var filtered: [StudioList] {
        studio.lists.filter { (mode == 0 || $0.smart) && (term.key.isEmpty || $0.name.key.contains(term.key)) }
            .sorted { $0.pinned != $1.pinned ? $0.pinned : $0.updated > $1.updated }
    }
    private func create(_ smart: Bool, _ title: String, _ symbol: String, _ color: Color) -> some View {
        Button {
            studio.editing = StudioList(name: "", rule: smart ? MixRule() : nil, color: smart ? 2 : 3)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Image(systemName: symbol).font(.title2)
                    Spacer()
                    Image(systemName: "plus.circle.fill").font(.title3)
                }.foregroundStyle(color)
                Text(title).font(.headline)
            }.padding(16).background(LinearGradient(colors: [color.opacity(0.25),color.opacity(0.07)],startPoint:.topLeading,endPoint:.bottomTrailing), in: RoundedRectangle(cornerRadius: 19))
        }.buttonStyle(.plain)
    }
    private var appleSection: some View {
        Group {
            Button { Task { await studio.loadApple() } } label: {
                Label(studio.apple.isEmpty ? "Charger mes playlists Apple Music" : "Actualiser mes playlists", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity,minHeight: 46).frosted()
            }.disabled(studio.cloudBusy)
            if studio.cloudBusy { ProgressView() }
            if let message = studio.cloudNote { Text(message).font(.subheadline).foregroundStyle(.secondary) }
            if !studio.apple.isEmpty {
                Text("\(studio.apple.count) playlists dans Musique").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(studio.apple.filter { term.key.isEmpty || $0.name.key.contains(term.key) }) { item in
                Button { appleSheet = item } label: { CloudRow(item: item) }.buttonStyle(.plain)
            }
            Text("Tu peux consulter une playlist Apple, lui ajouter des morceaux si elle le permet, ou travailler sur une copie locale. Seules les listes liées créées par Sillage peuvent être remplacées après confirmation.").font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct ListDetail: View {
    let initial: StudioList
    @EnvironmentObject private var studio: PlaylistStudio
    @Environment(\.dismiss) var dismiss
    @State private var editing: StudioList?
    @State private var adding = false
    @State private var sending: MixTrack?
    @State private var busy = false
    @State private var message: String?
    @State private var removal = false
    @State private var publishing = false
    @State private var proposed: StudioList?
    @State private var old: Playlist?
    @State private var paused = true
    @State private var shuffled: StudioList?
    @State private var editMode: EditMode = .inactive
    private var saved: Bool { studio.stored(initial.id) != nil }
    private var item: StudioList { studio.stored(initial.id) ?? shuffled ?? initial }
    var body: some View {
        NavigationStack {
            List {
                header.listRowBackground(Color.clear).listRowSeparator(.hidden)
                if let message { Text(message).font(.footnote).foregroundStyle(Color.honey) }
                if let issue = studio.archiveError { Text(issue).font(.footnote).foregroundStyle(.orange) }
                if item.tracks.isEmpty {
                    Text(item.smart ? "Aucune piste ne correspond encore. Élargis les règles ou charge ta bibliothèque." : "Ajoute un premier morceau.").foregroundStyle(.secondary)
                }
                rows
            }
            .environment(\.editMode, $editMode)
            .listStyle(.plain).scrollContentBackground(.hidden).roomSurface()
            .navigationTitle(saved ? "Ma playlist" : "Suggestion").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .primaryAction) { commands }
            }
            .sheet(item: $editing) { draft in RuleEditor(original: draft) }
            .sheet(item: $sending) { track in AddSong(track: track) }
            .sheet(isPresented: $adding) { TrackPicker(listID: item.id) }
            .interactiveDismissDisabled(busy)
            .alert("Retirer de Sillage ?", isPresented: $removal) {
                Button("Annuler", role: .cancel) {}
                Button("Retirer", role: .destructive) { if studio.remove(item.id) { dismiss() } }
            } message: { Text("La copie Apple Music éventuelle est conservée.") }
            .alert(old == nil ? "Créer dans Apple Music ?" : "Remplacer dans Apple Music ?", isPresented: $publishing) {
                Button("Annuler", role: .cancel) { proposed = nil; old = nil }
                Button(old == nil ? "Créer" : "Remplacer", role: old == nil ? nil : .destructive) { publish() }
            } message: {
                if let before = old {
                    Text("« \(before.name) » sera renommée « \(proposed?.name ?? "") ». Ses titres seront remplacés par les \(proposed?.tracks.count ?? 0) titres affichés. Les ajouts faits ailleurs seront perdus.")
                } else { Text("« \(proposed?.name ?? "") » · \(proposed?.info ?? ""). Les règles resteront dans Sillage.") }
            }
        }
    }
    private var header: some View {
        VStack(spacing: 13) {
            MixArt(list: item,radius:22).frame(width: 178,height: 178).shadow(color: .black.opacity(0.4), radius: 21, y: 9)
            Text(item.name).font(.system(.title,design:.serif,weight:.bold)).multilineTextAlignment(.center)
            Text(item.info).font(.subheadline.weight(.medium)).foregroundStyle(Color.honey)
            if let rule = item.rule {
                Text(rule.summary + " · " + rule.period.rawValue).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 11) {
                GoldenButton(title: paused ? "Écouter" : "Pause", icon: paused ? "play.fill" : "pause.fill", progress: busy) {
                    if paused { play(item.tracks) }
                    else { ApplicationMusicPlayer.shared.pause(); paused = true }
                }.disabled(item.tracks.isEmpty)
                if !saved {
                    RoundButton(title: "Garder dans mes playlists",icon: "bookmark") {
                        if studio.save(item) { message = "Playlist enregistrée dans Sillage." }
                    }
                }
                if item.smart {
                    RoundButton(title: "Renouveler les titres", icon: "shuffle") {
                        var changed = item; changed.rule?.variation &+= 1
                        if saved { studio.save(changed) } else { shuffled = studio.preview(changed) }
                    }
                } else {
                    RoundButton(title: "Ajouter des titres", icon: "plus") {
                        if saved || studio.save(item) { adding = true }
                    }
                }
            }.disabled(busy)
            HStack {
                Button(item.smart ? "Modifier les règles" : "Renommer") { editing = item }
                Spacer()
                if !item.smart && saved {
                    Button(editMode == .active ? "Terminer" : "Réorganiser") { withAnimation { editMode = editMode == .active ? .inactive : .active } }
                } else {
                    Button(item.linkedID == nil ? "Vers Apple Music" : "Mettre à jour") { prepare(replace: item.linkedID != nil) }.disabled(item.tracks.isEmpty)
                }
            }.font(.subheadline.weight(.semibold)).disabled(busy)
        }.padding(.vertical, 12).frame(maxWidth:.infinity)
    }
    private var commands: some View {
        Menu {
            Button("Exporter une nouvelle playlist", systemImage:"music.note") { prepare(replace: false) }.disabled(item.tracks.isEmpty)
            if item.linkedID != nil {
                Button("Remplacer la copie Apple Music", systemImage:"arrow.triangle.2.circlepath") { prepare(replace: true) }.disabled(item.tracks.isEmpty)
            }
            Button("Dupliquer en liste manuelle",systemImage:"doc.on.doc") {
                if studio.save(item.copyAsManual()) { message = "Copie créée dans tes playlists." }
            }
            if saved {
                Button(item.pinned ? "Désépingler" : "Épingler", systemImage: "pin") {
                    var copy = item; copy.pinned.toggle(); studio.save(copy)
                }
                Button("Supprimer de Sillage",systemImage:"trash",role:.destructive) { removal = true }
            } else {
                Button("Garder dans mes playlists",systemImage:"bookmark") { studio.save(item) }
            }
        } label: { Image(systemName:"ellipsis") }.disabled(busy).accessibilityLabel("Options de la playlist")
    }
    private var rows: some View {
        let tracks = item.tracks
        return ForEach(Array(tracks.enumerated()), id: \.offset) { i,track in
            HStack {
                Button { play(Array(tracks.dropFirst(i))) } label: { SongLine(track: track) }.buttonStyle(.plain)
                Menu {
                    Button("Ajouter à une playlist",systemImage:"text.badge.plus") { sending = track }
                    if let url = track.appleURL { Link("Ouvrir dans Apple Music",destination:url) }
                    if !item.smart && saved {
                        Button("Retirer",systemImage:"minus.circle",role:.destructive) {
                            var copy = item; copy.tracks.remove(at:i); studio.save(copy)
                        }
                    }
                } label: { Image(systemName:"ellipsis").frame(width:34,height:44) }.buttonStyle(.borderless)
            }.disabled(busy).listRowBackground(Color.clear)
                .moveDisabled(item.smart || !saved).deleteDisabled(item.smart || !saved)
        }
        .onMove { from,to in
            guard saved, !item.smart else { return }
            var copy = item; copy.tracks.move(fromOffsets:from,toOffset:to); studio.save(copy)
        }
        .onDelete { rows in
            guard saved, !item.smart else { return }
            var copy = item; copy.tracks.remove(atOffsets:rows); studio.save(copy)
        }
    }
    private func play(_ songs: [MixTrack]) {
        busy = true; message = nil
        Task {
            defer { busy = false }
            do { try await AppleLists.play(songs); paused = false }
            catch { message = error.localizedDescription }
        }
    }
    private func prepare(replace: Bool) {
        let target = item
        busy = true; message = nil; old = nil
        Task {
            defer { busy = false }
            do {
                if replace, let id = target.linkedID { old = try await AppleLists.fetch(id) }
                proposed = target; publishing = true
            } catch { message = error.localizedDescription }
        }
    }
    private func publish() {
        guard var snapshot = proposed else { return }
        busy = true
        let previous = old
        Task {
            defer { busy = false; proposed = nil; old = nil }
            do {
                let id = try await AppleLists.save(snapshot, replacing: previous)
                snapshot.linkedID = id
                let stored = studio.save(snapshot)
                message = stored ? "Enregistrée dans Apple Music." : "Playlist enregistrée chez Apple. Le lien local n’a pas pu être conservé."
                await studio.loadApple()
            } catch { message = error.localizedDescription }
        }
    }
}
