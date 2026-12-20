import SwiftUI

struct WorldsView: View {
    @EnvironmentObject private var room: ListeningRoom
    @State private var mood = ""
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    PageTitle(tag: "Un son, une époque", title: "Univers")
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach([""] + Set(room.guides.flatMap(\.moods)).sorted(), id: \.self) { tag in
                                Button { mood = tag } label: {
                                    Text(tag.isEmpty ? "Tout" : tag).font(.subheadline.bold()).padding(.horizontal, 16).frame(height: 42)
                                        .foregroundStyle(mood == tag ? Color.black : Color.white)
                                        .background(mood == tag ? Color.honey : Color.white.opacity(0.1), in: Capsule())
                                }
                            }
                        }
                    }.scrollIndicators(.hidden)
                    ForEach(room.guides.filter { mood.isEmpty || $0.moods.contains(mood) }) { guide in
                        let records = room.filteredGuide(guide)
                        if !records.isEmpty {
                            NavigationLink(value: guide.id) {
                                VStack(alignment: .leading, spacing: 9) {
                                    HStack(spacing: 4) {
                                        ForEach(records.prefix(3)) { Cover(album: $0, radius: 4) }
                                    }.clipShape(RoundedRectangle(cornerRadius: 16)).frame(maxHeight: 175).clipped()
                                    HStack {
                                        Text(guide.title).font(.system(.title2, design: .serif, weight: .bold))
                                        Spacer()
                                        Image(systemName: "arrow.up.right").foregroundStyle(Color.honey)
                                    }
                                    Text(guide.copy).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                }.padding(.bottom, 8)
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(.horizontal, 20).padding(.vertical, 16)
            }.roomSurface()
            .navigationDestination(for: String.self) { id in
                if let guide = room.map.scenes[id] { UniverseDetail(guide: guide) }
            }
        }
    }
}

struct UniverseDetail: View {
    let guide: SceneGuide
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                Text(guide.moods.joined(separator: "  ·  ").uppercased()).kicker()
                Text(guide.title).font(.system(.largeTitle, design: .serif, weight: .bold))
                Text(guide.copy).foregroundStyle(.secondary)
                let albums = room.filteredGuide(guide)
                if !albums.isEmpty {
                    GoldenButton(title: "Composer une mixtape", icon: "music.note.list") {
                        room.focusedGuide = guide.id; room.sequence = Array(albums.prefix(10)); room.tape = true
                    }
                    ForEach(albums) { RecordLine(album: $0) }
                } else { Text("Tous les albums de cet univers sont déjà connus ou masqués.") }
                Divider()
                Text("Continuer le voyage").font(.title2.bold())
                ForEach(guide.links, id: \.self) { link in
                    if let next = room.map.scenes[link], let first = room.filteredGuide(next).first {
                        NavigationLink(value: link) {
                            HStack {
                                Cover(album: first).frame(width: 56, height: 56)
                                Text(next.title).font(.headline)
                                Spacer()
                                Image(systemName: "arrow.right")
                            }
                        }.buttonStyle(.plain)
                    }
                }
            }.padding(20)
        }.roomSurface().navigationBarTitleDisplayMode(.inline)
    }
}

struct TasteView: View {
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.dismiss) var dismiss
    @State private var value = ListeningFilter()
    private var currentYear: Int { Calendar.current.component(.year, from: .now) }
    var body: some View {
        NavigationStack {
            Form {
                Section("Distance par rapport à tes goûts") {
                    Picker("Style", selection: $value.distance) {
                        ForEach(Distance.allCases, id: \.self) { d in Text(d.rawValue).tag(d) }
                    }.pickerStyle(.segmented)
                    Text(value.distance.help).font(.footnote).foregroundStyle(.secondary)
                    Toggle("Nouveaux artistes seulement", isOn: $value.newArtists)
                    Toggle("Avec une critique", isOn: $value.reviewed)
                }
                Section("Ambiances · au moins une") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))], spacing: 9) {
                        ForEach(Set(room.guides.flatMap(\.moods)).sorted(), id: \.self) { mood in
                            Button {
                                if !value.moods.insert(mood).inserted { value.moods.remove(mood) }
                            } label: {
                                Text(mood).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: 41)
                                    .foregroundStyle(value.moods.contains(mood) ? Color.black : Color.white)
                                    .background(value.moods.contains(mood) ? Color.honey : .white.opacity(0.08), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Section("Année de sortie") {
                    Picker("À partir de", selection: $value.from) {
                        Text("Au choix").tag(nil as Int?)
                        ForEach(Array((1950...currentYear).reversed()), id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }
                    Picker("Jusqu’en", selection: $value.to) {
                        Text("Au choix").tag(nil as Int?)
                        ForEach(Array((1950...currentYear).reversed()), id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }
                    if (value.from ?? 0) > (value.to ?? 9999) { Text("La première année doit précéder la dernière.").foregroundStyle(.red) }
                }
                Section("Genres · au moins un") {
                    ForEach(room.availableGenres, id: \.self) { genre in
                        Button {
                            if !value.genres.insert(genre.genreKey).inserted { value.genres.remove(genre.genreKey) }
                        } label: {
                            HStack {
                                Text(genre).foregroundStyle(.white)
                                Spacer()
                                Image(systemName: value.genres.contains(genre.genreKey) ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    }
                }
            }.navigationTitle("Affiner la sélection").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Effacer") { value = ListeningFilter() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Valider") { room.apply(value); dismiss() }.disabled((value.from ?? 0) > (value.to ?? 9999))
                }
            }.onAppear { value = room.filter }
        }
    }
}
