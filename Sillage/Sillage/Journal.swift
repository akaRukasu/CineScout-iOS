import SwiftUI

struct AlbumActions: ViewModifier {
    let album: Record
    @EnvironmentObject private var room: ListeningRoom
    func body(content: Content) -> some View {
        content.contextMenu {
            Button("Donner mon avis", systemImage: "star.bubble") { room.pendingOpinion = album }
            if room.entry(album) == nil {
                Button("Déjà écouté", systemImage: "checkmark.circle") { room.review(album, stars: nil, note: "", date: .now) }
            }
            Button(room.saved(album) ? "Retirer de la liste" : "À écouter", systemImage: "bookmark") { room.save(album) }
            if !room.ban.matches(album.artist) {
                Button(room.pinned(album.artist) ? "Retirer des repères" : "Artiste repère", systemImage: "star") { room.pin(album.artist) }
                Button("Masquer " + album.artist, systemImage: "eye.slash", role: .destructive) { room.mute(album.artist) }
            }
        }
    }
}
extension View {
    func albumMenu(_ album: Record) -> some View { modifier(AlbumActions(album: album)) }
}

struct OpinionBar: View {
    let album: Record
    let edit: () -> Void
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        HStack(spacing: 12) {
            if let entry = room.entry(album) {
                Button(action: edit) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.stars.map { String(repeating: "★", count: $0) } ?? "Déjà écouté").font(.headline)
                        Text(entry.note.isEmpty ? "Modifier mon avis" : entry.note).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Button(action: edit) { Image(systemName: "square.and.pencil").frame(width: 44, height: 44) }.accessibilityLabel("Modifier")
            } else {
                Button { room.review(album, stars: nil, note: "", date: .now) } label: {
                    Label("Déjà écouté", systemImage: "checkmark.circle").frame(maxWidth: .infinity, minHeight: 44)
                }
                Divider().frame(height: 26)
                Button(action: edit) { Label("Mon avis", systemImage: "star").frame(maxWidth: .infinity, minHeight: 44) }
            }
        }.font(.subheadline.bold()).padding(10).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
    }
}

struct OpinionForm: View {
    let album: Record
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    @State private var date = Date()
    @State private var rating = 0
    @State private var comment = ""
    @State private var deleting = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    HStack(spacing: 16) {
                        Cover(album: album).frame(width: 90, height: 90)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(album.title).font(.title2.bold())
                            Text(album.artist).foregroundStyle(.secondary)
                        }
                    }
                    Text("TON RESSENTI").kicker()
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { i in
                            Button {
                                rating = i == rating ? 0 : i
                            } label: {
                                Image(systemName: rating >= i ? "star.fill" : "star")
                                    .font(.system(size: 31, weight: .medium))
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .foregroundStyle(rating >= i ? Color.honey : Color.secondary)
                            }.accessibilityLabel("\(i) sur 5").accessibilityAddTraits(rating == i ? .isSelected : [])
                        }
                    }.sensoryFeedback(.selection, trigger: rating)
                    Text(["Écouté, sans note", "Pas pour moi", "Peu convaincu", "Plutôt bien", "J’ai adoré", "Coup de cœur"][rating])
                        .font(.title3.bold()).frame(maxWidth: .infinity)
                    DatePicker("Date d’écoute", selection: $date, in: ...Date(), displayedComponents: .date)
                    TextField("Un titre marquant, une impression…", text: $comment, axis: .vertical)
                        .lineLimit(4...12).padding(16).background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 16))
                        .onChange(of: comment) { _, value in if value.count > 4000 { comment = String(value.prefix(4000)) } }
                    Text("Ton avis reste privé sur cet iPhone. Les notes orientent tes suggestions. Un disque écouté quitte ta sélection et ta liste d’attente.")
                        .font(.footnote).foregroundStyle(.secondary)
                    GoldenButton(title: "Enregistrer dans mon journal", icon: "checkmark") {
                        room.review(album, stars: rating == 0 ? nil : rating, note: comment, date: date)
                        dismiss()
                    }
                    if room.entry(album) != nil {
                        Button("Retirer du journal", role: .destructive) { deleting = true }
                            .frame(maxWidth: .infinity)
                    }
                }.padding(22)
            }.roomSurface().navigationTitle("Mon avis").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
            .confirmationDialog("Supprimer cette écoute et mon avis ?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Retirer du journal", role: .destructive) { room.clearOpinion(album); dismiss() }
            }
            .onAppear {
                if let entry = room.entry(album) { rating = entry.stars ?? 0; date = entry.date; comment = entry.note }
            }
        }
    }
}

struct ManageArtists: View {
    @EnvironmentObject private var room: ListeningRoom
    @State private var name = ""
    @State private var mode = 0
    var body: some View {
        List {
            Section {
                Picker("Liste", selection: $mode) {
                    Text("Masqués").tag(0)
                    Text("Repères").tag(1)
                }.pickerStyle(.segmented)
                TextField("Nom d’artiste ou de groupe", text: $name).autocorrectionDisabled().onSubmit(add)
                Button(mode == 0 ? "Masquer cet artiste" : "Ajouter un repère", action: add)
                    .disabled(name.key.isEmpty || (mode == 1 && room.ban.matches(name)))
            } footer: {
                Text(mode == 0 ? "Les artistes masqués disparaissent des suggestions, des univers et de la presse. Tu peux toujours les rechercher et retrouver tes avis." : "Ces artistes orientent ta sélection et les découvertes de leurs univers. Retire d’abord un artiste masqué de ta liste pour en faire un repère.")
            }
            Section(mode == 0 ? "Artistes masqués" : "Mes repères") {
                let names = mode == 0 ? room.muted : room.pins
                if names.isEmpty { Text("Aucun artiste dans cette liste").foregroundStyle(.secondary) }
                ForEach(names, id: \.self) { item in
                    HStack {
                        Text(item)
                        Spacer()
                        Button(mode == 0 ? "Réafficher" : "Retirer") {
                            if mode == 0 { room.unmute(item) } else { room.pin(item) }
                        }.buttonStyle(.borderless)
                    }
                }
            }
        }.navigationTitle("Mes artistes").navigationBarTitleDisplayMode(.inline)
    }
    private func add() {
        guard !name.key.isEmpty else { return }
        if mode == 0 { room.mute(name) }
        else if !room.pinned(name) && !room.ban.matches(name) { room.pin(name) }
        name = ""
    }
}

struct JournalView: View {
    @EnvironmentObject private var room: ListeningRoom
    @State private var term = ""
    @State private var manage = false
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                PageTitle(tag: "Ma discothèque", title: "Journal")
                HStack(spacing: 15) {
                    figure(room.journal.count, "Écoutés")
                    figure(room.journal.filter { $0.stars == 5 }.count, "Coups de cœur")
                    figure(room.favoriteAlbums.count, "En attente")
                }.padding(17).background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 20))
                Button { manage = true } label: {
                    HStack {
                        Label("Mes artistes", systemImage: "person.2")
                        Spacer()
                        Text("\(room.muted.count) masqués").foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                    }.frame(minHeight: 44)
                }.font(.subheadline.bold())
                Picker("Afficher", selection: $room.libraryTab) {
                    Text("Écoutés").tag(0)
                    Text("Aimés").tag(1)
                    Text("À écouter").tag(2)
                }.pickerStyle(.segmented)
                TextField("Filtrer par artiste, album ou avis", text: $term).padding(.horizontal, 16).frame(height: 46).frosted()
                if room.libraryTab == 2 {
                    let saved = room.favoriteAlbums.filter { matches($0, "") }
                    if saved.isEmpty { empty("Garde un album avec le marque-page pour le retrouver ici.") }
                    ForEach(saved) { RecordLine(album: $0) }
                } else {
                    let entries = room.journal.filter { (room.libraryTab == 0 || ($0.stars ?? 0) >= 4) && matches($0.album, $0.note) }
                    if entries.isEmpty { empty("Touche « Mon avis » sur un album pour noter une écoute et personnaliser les prochaines découvertes.") }
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 12) {
                            RecordLine(album: entry.album)
                            if !entry.note.isEmpty { Text(entry.note).font(.subheadline).lineLimit(4).textSelection(.enabled) }
                            HStack {
                                Text(entry.date.formatted(date: .abbreviated, time: .omitted)).foregroundStyle(.secondary)
                                Spacer()
                                Button("Modifier mon avis") { room.pendingOpinion = entry.album }.frame(minHeight: 38)
                            }.font(.footnote.weight(.medium))
                        }.padding(15).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            }.padding(.horizontal, 21).padding(.vertical, 16)
        }.roomSurface().scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $manage) {
            NavigationStack {
                ManageArtists().toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { manage = false } } }
            }
        }
    }
    private func matches(_ item: Record, _ text: String) -> Bool {
        term.key.isEmpty || (item.artist + " " + item.title + " " + text).key.contains(term.key)
    }
    private func figure(_ count: Int, _ title: String) -> some View {
        VStack(spacing: 3) {
            Text(String(count)).font(.title.bold()).foregroundStyle(Color.honey)
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity)
    }
    private func empty(_ message: String) -> some View {
        Text(term.key.isEmpty ? message : "Aucune correspondance.").foregroundStyle(.secondary)
    }
}
