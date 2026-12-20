import SwiftUI
import UIKit

struct AlbumView: View {
    let album: Record
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    @State private var failure: String?
    @State private var opinion = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Cover(album: album, radius: 15).frame(maxWidth: 280)
                        .shadow(color: .black.opacity(0.45), radius: 20, y: 12).frame(maxWidth: .infinity)
                    VStack(alignment: .center, spacing: 5) {
                        Text(album.title).font(.system(.title, design: .rounded, weight: .bold))
                        Text(album.artist).font(.title3.weight(.medium)).foregroundStyle(.secondary)
                        Text([album.genre, album.year.map { String($0) }].compactMap { $0 }.joined(separator: "  ·  "))
                            .font(.subheadline).foregroundStyle(Color.honey)
                    }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    OpinionBar(album: album) { opinion = true }
                    if room.added.contains(album.key) {
                        Label("Ajout confirmé par Apple Music", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green).font(.headline).frame(maxWidth: .infinity)
                    } else {
                        if room.snapshot.taste.contains(album) {
                            Label("Repéré dans ta bibliothèque ou tes écoutes", systemImage: "music.note.list").font(.footnote).foregroundStyle(.secondary)
                        }
                        GoldenButton(title: "Ajouter à Apple Music", icon: "plus", progress: room.adding == album.id) {
                            failure = nil
                            Task {
                                do { try await room.add(album) }
                                catch { failure = "Ajout non confirmé. " + error.localizedDescription }
                            }
                        }.disabled(room.adding != nil)
                    }
                    if let failure { Text(failure).font(.footnote).foregroundStyle(.orange) }
                    Link(destination: album.destination) {
                        Label("Ouvrir dans Apple Music", systemImage: "arrow.up.right.square").font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    if !room.why(album).isEmpty {
                        Text("POURQUOI CE DISQUE ?").kicker()
                        ForEach(room.why(album), id: \.self) { reason in
                            Label(reason, systemImage: "sparkle").font(.subheadline)
                        }
                    } else if let related = album.relatedTo, !room.ban.matches(related) {
                        Label("Proposé à partir de " + related, systemImage: "waveform").font(.headline)
                    } else if album.personal == true {
                        Label("Sélectionné par Apple Music pour ton compte", systemImage: "sparkles").font(.headline)
                    }
                    TrackList(album: album)
                    if let note = album.note {
                        Text("À L’OREILLE").kicker()
                        Text(note).lineSpacing(4).foregroundStyle(.white.opacity(0.86))
                    }
                    if let review = album.review {
                        Link(destination: review.link) {
                            HStack {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text("PITCHFORK  ·  " + review.label.uppercased()).kicker()
                                    if let rating = review.readerLabel {
                                        Text(rating).font(.subheadline.weight(.medium)).foregroundStyle(.white)
                                        Text("Avis relevés pour cette édition de Sillage").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text("Lire la critique et les avis").font(.headline).foregroundStyle(.white)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right")
                            }
                            .padding(17).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 17))
                        }
                    }
                    Button {
                        room.openNeighbors = true
                        room.tab = 1
                        room.find(album.artist, similar: true)
                        dismiss()
                    } label: {
                        Label("Artistes proches de " + album.artist, systemImage: "person.2").frame(minHeight: 44)
                    }
                    if !room.ban.matches(album.artist) {
                        Button { room.pin(album.artist) } label: {
                            Label(room.pinned(album.artist) ? "Retirer de mes repères" : "Faire de cet artiste un repère", systemImage: "star").frame(minHeight: 44)
                        }
                        Button(role: .destructive) {
                            room.mute(album.artist)
                            dismiss()
                        } label: { Label("Masquer " + album.artist, systemImage: "person.crop.circle.badge.minus").frame(minHeight: 44) }
                    } else if room.muted.contains(where: { $0.key == album.artist.key }) {
                        Button("Réafficher cet artiste") { room.unmute(album.artist) }
                    }
                    if !room.hidden.contains(album.key) {
                        Button {
                            room.hide(album)
                            dismiss()
                        } label: {
                            Label("Ne plus me proposer ce disque", systemImage: "eye.slash").frame(minHeight: 44)
                        }.foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 22).padding(.bottom, 30)
            }
            .roomSurface()
            .sheet(isPresented: $opinion) { OpinionForm(album: album) }
            .navigationTitle("L’album").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { room.save(album) } label: {
                        Label(room.saved(album) ? "Retirer" : "À écouter", systemImage: room.saved(album) ? "bookmark.fill" : "bookmark")
                    }
                }
            }
        }
    }
}

struct AccountView: View {
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    var state: LinkState { room.snapshot.state }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "music.note").font(.title.bold()).foregroundStyle(.white)
                            .frame(width: 56, height: 56).background(.pink.gradient, in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Apple Music").font(.title3.bold())
                            Text(state.rawValue).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if room.syncing {
                        ProgressView("Analyse de tes écoutes…")
                    } else if state == .blocked {
                        Link("Ouvrir les réglages", destination: URL(string: UIApplication.openSettingsURLString)!)
                        Button("Vérifier l’accès") { room.connect() }
                    } else {
                        Button(state == .guest ? "Autoriser l’accès à ma musique" : "Actualiser mes écoutes") { room.connect() }
                    }
                    if state == .account || state == .device {
                        LabeledContent("Morceaux sur l’iPhone", value: String(room.snapshot.tracks))
                        LabeledContent("Albums repérés", value: String(room.knownCount))
                        if state == .account {
                            LabeledContent("Écoutes récentes", value: String(room.snapshot.recentCount))
                            LabeledContent("Suggestions Apple", value: String(room.snapshot.personalCount))
                        }
                    }
                } footer: {
                    Text(accountText)
                }
                Section("Sources") {
                    LabeledContent("Catalogue Apple", value: room.publicCountry)
                    ExternalToggle()
                    Link("Flux de critiques Pitchfork", destination: URL(string: "https://pitchfork.com/info/rss/")!)
                }
                Section("Tes choix") {
                    NavigationLink("Artistes masqués et repères") { ManageArtists() }
                    LabeledContent("Albums masqués", value: String(room.hidden.count))
                    if !room.hidden.isEmpty { Button("Réafficher ces albums") { room.resetHidden() } }
                    if state == .device || state == .account {
                        Button("Déconnecter mes écoutes", role: .destructive) { room.disconnect() }
                    }
                }
                Section("Comment sont choisis les disques ?") {
                    Text("Sillage croise les genres les plus présents, les fréquences d’écoute, tes notes personnelles, tes repères et les scènes musicales voisines. Il privilégie les albums distingués et varie les artistes. Les albums déjà repérés, gardés ou masqués sont écartés de la sélection.")
                    Text("L’historique fourni par Apple peut être partiel. Les données de ta bibliothèque sont analysées sur cet appareil. Tes favoris et tes choix d’affichage restent enregistrés localement.")
                }.font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Mes écoutes").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
    }
    var accountText: String {
        switch state {
        case .guest: return "Tu peux découvrir des disques sans connexion. Autorise l’accès pour utiliser ta bibliothèque et, si disponibles, les recommandations de ton compte."
        case .blocked: return "Apple Music est désactivé pour Sillage. Tu peux continuer avec les favoris et la recherche."
        case .device: return "Seule la bibliothèque accessible sur cet appareil est utilisée. Les services du compte nécessitent une connexion, un accès Apple Music et une signature compatible avec MusicKit."
        case .account: return "Les albums identifiés dans la bibliothèque et les écoutes transmises par Apple sont exclus de la sélection."
        }
    }
}
