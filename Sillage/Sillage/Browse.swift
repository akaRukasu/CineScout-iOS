import SwiftUI

struct ArtistsView: View {
    @EnvironmentObject private var room: ListeningRoom
    @FocusState private var active: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                PageTitle(tag: "Les affinités", title: "Artistes")
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Artiste, groupe ou album", text: $room.searchTerm)
                        .autocorrectionDisabled().focused($active).submitLabel(.search)
                        .onSubmit { search(false) }
                    if !room.searchTerm.isEmpty {
                        Button { room.clearSearch() } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("Effacer").foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 17).frame(height: 52).frosted()
                HStack(spacing: 10) {
                    Button("Albums") { search(false) }
                        .font(.subheadline.bold()).padding(.horizontal, 19).frame(height: 48).frosted()
                    GoldenButton(title: "Artistes proches", icon: "point.3.connected.trianglepath.dotted") { search(true) }
                }
                .disabled(room.searchTerm.key.isEmpty || room.finding)
                .opacity(room.searchTerm.key.isEmpty ? 0.6 : 1)
                if !room.artists.isEmpty {
                    Text("À partir de tes goûts").font(.headline)
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(room.artists, id: \.self) { artist in
                                Button(artist) { room.searchTerm = artist; search(true) }
                                    .font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(height: 44)
                                    .background(.white.opacity(0.09), in: Capsule())
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                if room.finding { ProgressView("Recherche dans les catalogues…").font(.subheadline) }
                if let message = room.searchMessage { Text(message).font(.subheadline).foregroundStyle(.secondary) }
                if !room.searchResults.isEmpty {
                    Text(room.seedArtist.isEmpty ? "Albums trouvés" : "Dans le sillage de " + room.seedArtist)
                        .font(.title3.bold())
                    ForEach(room.searchResults) { RecordLine(album: $0) }
                } else if !room.finding && room.searchMessage == nil {
                    Text("Choisis un artiste que tu aimes pour explorer ses voisins musicaux. Tu peux aussi rechercher directement un album.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if room.artists.isEmpty {
                        Text("Points de départ").font(.headline)
                        ForEach(room.base.prefix(4)) { album in
                            Button {
                                room.searchTerm = album.artist
                                search(true)
                            } label: {
                                HStack(spacing: 14) {
                                    Cover(album: album, radius: 32).frame(width: 56, height: 56)
                                    Text(album.artist).font(.headline)
                                    Spacer()
                                    Image(systemName: "arrow.up.forward").foregroundStyle(Color.honey)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                if room.snapshot.state != .account || room.searchMessage != nil || room.useDeezer {
                    Divider()
                    ExternalToggle()
                }
            }.padding(.horizontal, 22).padding(.vertical, 16)
        }.scrollDismissesKeyboard(.interactively).roomSurface()
    }

    private func search(_ similar: Bool) {
        active = false
        room.find(room.searchTerm, similar: similar)
    }
}

struct ExternalToggle: View {
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Artistes proches via Deezer", isOn: Binding(get: { room.useDeezer }, set: room.setExternal))
                .font(.subheadline.bold())
            Text("Si Apple Music ne trouve pas de correspondance, seul le nom que tu choisis est envoyé à Deezer. Les albums des artistes proches sont recherchés chez Apple.")
                .font(.footnote).foregroundStyle(.secondary)
            if room.useDeezer && room.searchMessage != nil && !room.searchTerm.key.isEmpty {
                Button("Relancer la recherche") { room.find(room.searchTerm, similar: true) }.font(.subheadline.bold())
            }
        }
    }
}

struct PressView: View {
    @EnvironmentObject private var room: ListeningRoom
    @State private var category = 0
    var records: [Record] {
        switch category {
        case 1: return room.byPress.filter { $0.review?.kind == .best || $0.review?.kind == .reissue }
        case 2: return room.byPress.filter { $0.review?.score != nil }.sorted { ($0.review?.score ?? 0) > ($1.review?.score ?? 0) }
        default: return room.byPress
        }
    }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                PageTitle(tag: "Pitchfork", title: "La presse")
                Picker("Sélection", selection: $category) {
                    Text("Tout").tag(0)
                    Text("Distinctions").tag(1)
                    Text("Archives").tag(2)
                }.pickerStyle(.segmented)
                if let first = records.first {
                    Button { room.detail = first } label: {
                        HStack(alignment: .center, spacing: 18) {
                            Cover(album: first).frame(width: 135, height: 135)
                            VStack(alignment: .leading, spacing: 6) {
                                if let review = first.review { Text(review.label.uppercased()).kicker() }
                                Text(first.title).font(.system(.title2, design: .serif, weight: .bold)).lineLimit(3)
                                Text(first.artist).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Divider()
                    ForEach(records.dropFirst()) { RecordLine(album: $0, showPress: true) }
                } else if room.updating {
                    ProgressView("Recherche des éditions dans Apple Music…")
                } else {
                    Text("Aucune correspondance certaine dans le catalogue. Les articles disponibles figurent ci-dessous.").foregroundStyle(.secondary)
                }
                if category != 2 {
                    Divider()
                    Text("Dans le fil de Pitchfork").font(.title3.bold())
                    if room.headlines.isEmpty {
                        Text(room.updating ? "Chargement en cours…" : "Fil temporairement indisponible.").foregroundStyle(.secondary)
                    }
                    ForEach(room.headlines.filter { category == 0 || $0.review.kind != .review }.prefix(15)) { entry in
                        Link(destination: entry.review.link) {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.review.kind.title.uppercased()).kicker()
                                    Text(entry.title).font(.headline).foregroundStyle(.primary)
                                    Text(entry.artist.capitalized).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right")
                            }
                        }.buttonStyle(.plain)
                    }
                }
                Text("Les notes sur 10 sont celles de la rédaction au moment de la critique. Une chronique sans note n’ajoute aucun point au classement.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(.horizontal, 22).padding(.vertical, 16)
        }.roomSurface().refreshable { room.reload() }
    }
}

struct ShelfView: View {
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                PageTitle(tag: "Mes disques", title: "À écouter")
                if room.favoriteAlbums.isEmpty {
                    ContentUnavailableView("Aucun disque de côté", systemImage: "bookmark", description: Text("Le marque-page garde un album sur cet iPhone. Tu pourras l’ajouter à Apple Music depuis sa fiche."))
                    GoldenButton(title: "Explorer la sélection", icon: "opticaldisc") { room.tab = 0 }
                } else {
                    Text("Tes favoris orientent les prochaines sélections.").font(.subheadline).foregroundStyle(.secondary)
                    ForEach(room.favoriteAlbums) { album in
                        RecordLine(album: album).contextMenu {
                            Button("Retirer de la liste", systemImage: "bookmark.slash") { room.save(album) }
                        }
                    }
                }
            }.padding(.horizontal, 22).padding(.vertical, 16)
        }.roomSurface()
    }
}
