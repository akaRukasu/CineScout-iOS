import SwiftUI

struct RuleEditor: View {
    let original: StudioList
    @EnvironmentObject private var room: ListeningRoom
    @EnvironmentObject private var studio: PlaylistStudio
    @Environment(\.dismiss) var dismiss
    @State private var draft: StudioList
    @State private var rule: MixRule
    @State private var artist = ""
    @State private var note: String?
    @State private var loading = false
    @State private var preview = [MixTrack]()
    @State private var showPreview = false

    init(original: StudioList) {
        self.original = original
        _draft = State(initialValue: original)
        _rule = State(initialValue: original.rule ?? MixRule())
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 15) {
                        MixArt(list: art, radius: 13).frame(width: 76,height: 76)
                        VStack(alignment: .leading, spacing: 12) {
                            TextField("Nom de la playlist", text: $draft.name).font(.headline)
                            HStack(spacing: 8) {
                                ForEach(Paint.sets.indices, id: \.self) { i in
                                    Button { draft.color = i } label: {
                                        Circle().fill(Paint.colors(i)[1].gradient).frame(width: 23, height: 23)
                                            .overlay { if i == draft.color { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.black) } }
                                    }.buttonStyle(.plain).accessibilityLabel("Couleur \(i + 1)")
                                }
                            }
                        }
                    }
                }
                if draft.smart {
                    origins
                    music
                    limits
                    timing
                } else {
                    Section {
                        Text("Tu pourras ajouter, retirer et déplacer les morceaux dans ta playlist.").font(.subheadline)
                    }
                }
                if let note { Text(note).foregroundStyle(.orange).font(.footnote) }
                if let problem = studio.archiveError { Text(problem).foregroundStyle(.orange) }
            }
            .navigationTitle(draft.smart ? "Playlist intelligente" : "Playlist manuelle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 14) {
                    if draft.smart {
                        Button { showPreview = true } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(preview.count) titres").bold()
                                Text("Aperçu ↗").font(.caption)
                            }.frame(minWidth: 82)
                        }
                    }
                    GoldenButton(title: "Enregistrer", icon: "checkmark") {
                        draft.rule = draft.smart ? rule : nil
                        if studio.save(draft) { dismiss() }
                    }.disabled(!valid).opacity(valid ? 1 : 0.44)
                }.padding(.horizontal, 18).padding(.vertical, 12).background(.ultraThinMaterial)
            }
            .sheet(isPresented: $showPreview) {
                NavigationStack {
                    List {
                        if preview.isEmpty { Text("Aucun titre ne correspond. Essaie d’élargir les règles ou d’importer des titres.").foregroundStyle(.secondary) }
                        ForEach(preview) { SongLine(track: $0) }
                    }.navigationTitle("Aperçu").toolbar { Button("OK") { showPreview = false } }
                }
            }
            .onChange(of: rule, initial: true) { _,_ in rebuild() }
            .onChange(of: studio.revision) { _,_ in rebuild() }
        }
    }
    private var valid: Bool { !draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (!draft.smart || rule.valid) && !loading && artist.key.isEmpty }
    private var art: StudioList { var value = draft; if draft.smart { value.tracks = preview }; return value }
    private func rebuild() { preview = draft.smart ? studio.index.mix(rule) : [] }
    private var origins: some View {
        Section {
            Picker("Source", selection: $rule.source) {
                ForEach(MixSource.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if rule.source == .device {
                Button { Task { await studio.useLibrary() } } label: {
                    if studio.loadBusy { ProgressView() }
                    else { Text("Charger ma bibliothèque · \(studio.libraryCount) titres") }
                }
                if let message = studio.cloudNote { Text(message).font(.footnote) }
            }
            if let scene = rule.scene, let guide = room.map.scenes[scene] {
                Button { rule.scene = nil } label: { Label("Retirer « " + guide.title + " »", systemImage: "xmark.circle") }
            }
            HStack {
                TextField("Artiste ou groupe", text: $artist).autocorrectionDisabled().onSubmit(commitArtist)
                Button(action: commitArtist) { Image(systemName: "plus.circle.fill").font(.title2) }
                    .buttonStyle(.plain).disabled(artist.key.isEmpty).accessibilityLabel("Ajouter l’artiste")
            }
            if !artist.key.isEmpty {
                let matches = suggestions
                ForEach(matches, id: \.self) { name in
                    Button(name) { artist = name; commitArtist() }
                }
            }
            ForEach(rule.artists, id: \.self) { item in
                Button { rule.artists.removeAll { $0 == item } } label: {
                    HStack { Text(item); Spacer(); Image(systemName: "xmark.circle") }
                }
            }
            if !rule.artists.isEmpty {
                Toggle("Inclure des artistes proches", isOn: $rule.includeNeighbors)
                Button {
                    Task { await fetchArtists() }
                } label: {
                    if loading { ProgressView() } else { Label("Étendre via le catalogue Apple", systemImage: "arrow.down.circle") }
                }.disabled(loading)
            }
        } header: { Text("Points de départ") }
        footer: { Text("Valide chaque nom avec +. L’extension recherche les cinq premiers noms chez Apple. Les artistes masqués sont exclus.") }
    }
    private var suggestions: [String] {
        let names = Set(room.guides.flatMap(\.artists) + room.artists)
        return Array(names.filter { $0.key.contains(artist.key) && !room.ban.matches($0) }.sorted().prefix(4))
    }
    private func commitArtist() {
        let clean = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.key.isEmpty else { return }
        guard !room.ban.matches(clean) else { note = "Cet artiste est masqué dans ton journal."; artist = ""; return }
        if !rule.artists.contains(where: { $0.key == clean.key }) { rule.artists.append(clean) }
        artist = ""
    }
    private func fetchArtists() async {
        loading = true; defer { loading = false }
        var results = [MixTrack]()
        do {
            for name in rule.artists.prefix(5) {
                let terms = try await Catalog.shared.songs(name, country: room.publicCountry)
                results += terms.filter { $0.artist.key == name.key }
            }
            note = "\(results.count) morceaux trouvés dans le catalogue Apple."
        } catch { note = error.localizedDescription }
        studio.remember(results)
    }
    private var music: some View {
        Section {
            DisclosureGroup("Genres · \(rule.genres.isEmpty ? "Tous" : String(rule.genres.count))") {
                ForEach(studio.genres, id: \.self) { genre in
                    check(genre, active: rule.genres.contains(genre)) {
                        if !rule.genres.insert(genre).inserted { rule.genres.remove(genre) }
                    }
                }
            }
            DisclosureGroup("Ambiances · \(rule.moods.isEmpty ? "Toutes" : String(rule.moods.count))") {
                ForEach(Set(room.guides.flatMap(\.moods)).sorted(), id: \.self) { mood in
                    check(mood, active: rule.moods.contains(mood)) {
                        if !rule.moods.insert(mood).inserted { rule.moods.remove(mood) }
                    }
                }
            }
            year("À partir de", value: $rule.start)
            year("Jusqu’en", value: $rule.end)
            if !rule.valid { Text("Vérifie les années choisies.").foregroundStyle(.orange) }
            Toggle("Exclure les paroles explicites", isOn: $rule.clean)
        } header: { Text("Style et époque") }
        footer: { Text("Plusieurs genres ou ambiances élargissent le choix dans chaque catégorie. Toutes les catégories actives doivent correspondre. Le filtre explicite écarte aussi les titres sans indication.") }
    }
    private func year(_ label: String, value: Binding<Int?>) -> some View {
        Picker(label, selection: value) {
            Text("Au choix").tag(nil as Int?)
            ForEach(Array((1950...Calendar.current.component(.year, from: .now)).reversed()),id:\.self) { Text(String($0)).tag(Optional($0)) }
        }
    }
    private func check(_ text: String, active: Bool, toggle: @escaping () -> Void) -> some View {
        Button(action: toggle) {
            HStack { Text(text).foregroundStyle(.white); Spacer(); Image(systemName: active ? "checkmark.circle.fill" : "circle") }
        }
    }
    private var limits: some View {
        Section("Format") {
            Stepper("\(rule.count) titres maximum", value: $rule.count, in: 1...100)
            Stepper("\(rule.cap) par artiste", value: $rule.cap, in: 1...100)
            Picker("Durée maximale", selection: $rule.minutes) {
                Text("Libre").tag(0)
                ForEach([15,20,30,45,60,90,120,180],id:\.self) { Text("\($0) min").tag($0) }
            }
        }
    }
    private var timing: some View {
        Section {
            Picker("Classement", selection: $rule.sort) {
                ForEach(MixOrdering.allCases, id:\.self) { Text($0.rawValue).tag($0) }
            }
            Picker("Rotation", selection: $rule.period) {
                ForEach(MixPeriod.allCases, id:\.self) { Text($0.rawValue).tag($0) }
            }
            Button("Proposer une autre sélection", systemImage: "shuffle") { rule.variation &+= 1 }
        } header: { Text("Renouvellement") }
        footer: { Text("La liste se recalcule dans Sillage à l’ouverture, après un changement de goûts et à la rotation choisie. La mise à jour d’une copie Apple Music demande ta confirmation.") }
    }
}
