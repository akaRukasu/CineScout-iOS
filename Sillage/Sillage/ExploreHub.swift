import SwiftUI

struct ExploreHub: View {
    @EnvironmentObject private var room: ListeningRoom
    @EnvironmentObject private var studio: PlaylistStudio
    @State private var artists = [String]()
    @State private var genres = Set<String>()
    @State private var search = ""
    @State private var mode = 0
    @State private var remote = [MixTrack]()
    @State private var cloud = [AppleShelf]()
    @State private var opened: AppleShelf?
    @State private var loading = false
    @State private var errorText: String?
    @State private var openingArtists = false
    @State private var token = UUID()
    @State private var variations = [StudioList]()
    @State private var pulse = 0
    @State private var allGenres = false
    @State private var artistCatalogue = [String]()
    @FocusState private var writing: Bool
    private var active: Bool { !artists.isEmpty || !genres.isEmpty }
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var suggested: [String] {
        let q = query.key
        let b = room.ban
        let values = q.isEmpty ? (room.artists + ["Massive Attack","Daft Punk","SZA","Radiohead","Björk","Gojira","Kendrick Lamar","Stromae"]) :
            artistCatalogue.filter { $0.key.contains(q) }
        var seen = Set<String>()
        return Array(values.filter { !b.matches($0) && !artists.contains($0) && seen.insert($0.key).inserted }.prefix(10))
    }
    private var offlineSongs: [MixTrack] {
        guard !query.key.isEmpty else { return [] }
        var keys = Set<String>()
        return (remote + studio.find(query,maximum: 40)).filter { keys.insert($0.id).inserted }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 19) {
                    PageTitle(tag: "Sur mesure", title: "Explorer").padding(.horizontal,20)
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Artiste, genre, titre ou playlist", text: $search)
                            .focused($writing).autocorrectionDisabled().submitLabel(.search).onSubmit(perform)
                        if !search.isEmpty {
                            Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Effacer")
                        }
                    }.padding(.horizontal,16).frame(height:51).frosted().padding(.horizontal,20)
                    Picker("Recherche",selection:$mode) {
                        Text("Playlists").tag(0)
                        Text("Titres").tag(1)
                        Text("Albums").tag(2)
                    }.pickerStyle(.segmented).padding(.horizontal,20)
                    if mode == 0 { mixer }
                    else if mode == 1 { trackResults }
                    else { albums }
                    if let errorText { Text(errorText).font(.footnote).foregroundStyle(.secondary).padding(.horizontal,21) }
                    shortcuts
                }.padding(.vertical,15)
            }.roomSurface().scrollDismissesKeyboard(.interactively)
            .navigationDestination(isPresented:$openingArtists) { ArtistsView().navigationBarTitleDisplayMode(.inline) }
            .navigationDestination(isPresented:$room.pressVisible) { PressView().navigationBarTitleDisplayMode(.inline) }
            .sheet(item:$opened) { CloudDetail(item:$0) }
            .onAppear {
                #if targetEnvironment(simulator)
                if CommandLine.arguments.contains("--melange") { artists = ["Massive Attack","Radiohead"] }
                if CommandLine.arguments.contains("--titres") { mode = 1; search = "Radiohead" }
                #endif
                if artistCatalogue.isEmpty { artistCatalogue = Array(Set(room.guides.flatMap(\.artists) + room.artists)).sorted() }
                if room.openNeighbors { openingArtists = true; room.openNeighbors = false }
                rebuild()
            }
            .onChange(of: room.openNeighbors) { _, value in if value { openingArtists = true; room.openNeighbors = false } }
            .onChange(of: studio.revision) { _,_ in
                artists.removeAll { room.ban.matches($0) }
                rebuild()
            }
            .onChange(of: search) { _,_ in remote = []; cloud = []; errorText = nil; loading = false; token = UUID() }
            .onChange(of: mode) { _,_ in errorText = nil; writing = false; loading = false; token = UUID() }
        }
    }

    private var mixer: some View {
        Group {
            if active {
                ScrollView(.horizontal) {
                    HStack(spacing:8) {
                        Button("Effacer") { artists = []; genres = []; rebuild() }.font(.caption.bold())
                        ForEach(artists,id:\.self) { name in pill(name,true) { artists.removeAll { $0 == name }; rebuild() } }
                        ForEach(genres.sorted(),id:\.self) { name in pill(name,true) { genres.remove(name); rebuild() } }
                    }.padding(.horizontal,20)
                }.scrollIndicators(.hidden)
            }
            if !query.key.isEmpty {
                VStack(alignment:.leading,spacing:9) {
                    Button { pickArtist(query) } label: {
                        Label("Créer autour de « " + query + " »",systemImage:"waveform")
                    }.disabled(room.ban.matches(query))
                    Button { online(playlists:true) } label: { Label("Playlists du catalogue Apple Music",systemImage:"music.note.list") }.disabled(loading)
                }.font(.subheadline.bold()).padding(.horizontal,20)
            }
            if loading { ProgressView("Recherche dans Apple Music…").font(.caption).padding(.horizontal,20) }
            if !cloud.isEmpty {
                ForEach(cloud) { item in
                    Button { opened = item } label: { CloudRow(item:item) }.buttonStyle(.plain).padding(.horizontal,20)
                }
            }
            if !suggested.isEmpty && !active {
                Text("Mélange des artistes").font(.title3.bold()).padding(.horizontal,20)
                ScrollView(.horizontal) {
                    LazyHStack(alignment:.top,spacing:13) {
                        ForEach(suggested,id:\.self) { name in
                            Button { pickArtist(name) } label: {
                                VStack(spacing:8) {
                                    Jacket(url: artwork(name),radius:42).frame(width:74,height:74)
                                        .overlay(alignment:.bottomTrailing) {
                                            Image(systemName:"plus.circle.fill").font(.title3).foregroundStyle(.black,Color.honey).background(.black,in:Circle())
                                        }
                                    Text(name).font(.caption.weight(.medium)).lineLimit(2).frame(width:84)
                                }
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal,20)
                }.scrollIndicators(.hidden)
            }
            if active {
                if !query.key.isEmpty {
                    ScrollView(.horizontal) {
                        HStack { ForEach(suggested,id:\.self) { name in Button("+ " + name) { pickArtist(name) }.padding(9).background(.white.opacity(0.1),in:Capsule()) } }.padding(.horizontal,20)
                    }.scrollIndicators(.hidden)
                }
                HStack {
                    Text("Tes sélections").font(.title3.bold())
                    Spacer()
                    Button("Varier",systemImage:"shuffle") { pulse += 1; rebuild() }.font(.footnote.bold())
                }.padding(.horizontal,20)
                if variations.isEmpty && !loading {
                    Text("Aucun titre compatible pour l’instant. Modifie le mélange ou étends la recherche chez Apple.").font(.subheadline).foregroundStyle(.secondary).padding(.horizontal,20)
                }
                ForEach(variations) { list in
                    Button { studio.showing = list } label: { MixLine(item:list) }.buttonStyle(.plain).padding(.horizontal,20)
                }
                HStack {
                    Button("Affiner les règles", systemImage:"slider.horizontal.3") {
                        studio.editing = studio.draft(name: selectionName,rule: baseRule,color:2)
                    }
                    Spacer()
                    Button("Étendre",systemImage:"globe") { online(playlists:false) }.disabled(loading)
                }.font(.subheadline.bold()).padding(.horizontal,20)
            }
            HStack {
                Text("Par genre").font(.title3.bold())
                Spacer()
                Button(allGenres ? "Réduire" : "Tout voir") { allGenres.toggle() }.font(.subheadline.weight(.semibold))
            }.padding(.horizontal,20)
            let options = genreOptions
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:11) {
                ForEach(Array(options.enumerated()),id:\.element) { index,genre in
                    Button {
                        if !genres.insert(genre).inserted { genres.remove(genre) }
                        rebuild()
                    } label: { genreCard(genre, index:index) }.buttonStyle(.plain)
                }
            }.padding(.horizontal,20)
            if !active { MixShelf(title:"Playlists à découvrir",lists:studio.feature) }
        }
    }

    private var genreOptions: [String] {
        let genres = studio.genres
        let order = ["electro","rap","alternative","pop","rock","soul","jazz","metal","dance","reggae"]
        let sorted = genres.sorted {
            let lhs = order.firstIndex(of:$0.genreKey) ?? 100
            let rhs = order.firstIndex(of:$1.genreKey) ?? 100
            return lhs == rhs ? $0 < $1 : lhs < rhs
        }
        let matches = sorted.filter { !$0.isEmpty && $0.key.contains(query.key) }
        return !query.key.isEmpty && !matches.isEmpty ? matches : Array(sorted.prefix(allGenres ? sorted.count : 8))
    }
    private func genreCard(_ genre:String,index:Int) -> some View {
        let colors = Paint.colors(index)
        let genreKey = genre.genreKey
        let cover = StudioIndex.core.first { $0.genre == genreKey && studio.index.available($0) }?.track.cover
        return ZStack(alignment:.topLeading) {
            LinearGradient(colors:[colors[0],colors[1].opacity(0.75)],startPoint:.leading,endPoint:.bottomTrailing)
            Jacket(url:cover,radius:7).frame(width:78,height:78).rotationEffect(.degrees(18))
                .shadow(radius:7).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).offset(x:9,y:18)
            LinearGradient(colors:[.black.opacity(0.52),.clear],startPoint:.topLeading,endPoint:.bottomTrailing)
            VStack(alignment:.leading) {
                Text(genre).font(.headline.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.76)
                Spacer()
                Image(systemName:genres.contains(genre) ? "checkmark.circle.fill" : "plus.circle").font(.title3)
            }.padding(12)
        }.frame(height:106).clipShape(RoundedRectangle(cornerRadius:17))
            .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(genres.contains(genre) ? Color.honey : .white.opacity(0.12),lineWidth:1.5))
    }
    private var trackResults: some View {
        Group {
            if query.isEmpty { Text("Titres de tes sélections").font(.headline).padding(.horizontal,20) }
            else {
                Button("Chercher aussi dans le catalogue Apple",systemImage:"magnifyingglass") { online(playlists:false) }
                    .padding(.horizontal,20).disabled(loading)
            }
            if loading { ProgressView().padding(.horizontal) }
            let songs = query.isEmpty ? Array((studio.feature.first?.tracks ?? []).prefix(14)) : offlineSongs
            if songs.isEmpty && !loading {
                Text("Aucun résultat dans les titres chargés. Lance une recherche dans le catalogue Apple pour aller plus loin.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal,20)
            }
            ForEach(songs) { song in
                HStack {
                    Button { studio.addTrack = song } label: { SongLine(track:song) }.buttonStyle(.plain)
                    Button { studio.addTrack = song } label: { Image(systemName:"plus.circle.fill").font(.title3).frame(width:35,height:44) }.accessibilityLabel("Ajouter")
                    if let url = song.appleURL { Link(destination:url) { Image(systemName:"arrow.up.right").frame(width:30,height:44) } }
                }.padding(.horizontal,20)
            }
        }
    }
    private var albums: some View {
        Group {
            Button { perform() } label: { Label(query.isEmpty ? "Explorer les artistes proches" : "Rechercher « \(query) » chez Apple",systemImage:"magnifyingglass") }
                .font(.subheadline.bold()).padding(.horizontal,20)
            let options = query.isEmpty ? Array(room.picks.prefix(8).map(\.album)) : Array(Discovery.merge(room.pool).filter { $0.title.key.contains(query.key) || $0.artist.key.contains(query.key) }.prefix(22))
            ForEach(options) { RecordLine(album:$0).padding(.horizontal,20) }
        }
    }
    private var shortcuts: some View {
        VStack(spacing:9) {
            Button { room.clearSearch(); openingArtists = true } label: {
                Label("Trouver des artistes similaires",systemImage:"person.2").frame(maxWidth:.infinity,minHeight:46).frosted()
            }
            Button { room.pressVisible = true } label: {
                Label("Les critiques de Pitchfork",systemImage:"newspaper").frame(maxWidth:.infinity,minHeight:46).frosted()
            }
        }.font(.subheadline.bold()).padding(.horizontal,20)
    }
    private func pill(_ text:String,_ selected:Bool,_ action:@escaping ()->Void)->some View {
        Button(action:action) { HStack { Text(text); Image(systemName:"xmark") }.font(.footnote.bold()).padding(.horizontal,14).frame(height:38).background(Color.honey.opacity(0.13),in:Capsule()) }
    }
    private var baseRule: MixRule { MixRule(artists:artists,genres:genres,count:24,cap:3,variation:pulse) }
    private var selectionName: String { (artists + genres.sorted()).joined(separator:" × ") }
    private func artwork(_ name: String) -> URL? {
        let key = name.key
        return (StudioIndex.core.first { $0.artist == key } ?? studio.index.extra.first { $0.artist == key })?.track.cover
    }
    private func pickArtist(_ name:String) {
        guard !name.key.isEmpty,!room.ban.matches(name) else { return }
        if !artists.contains(where: { $0.key == name.key }) { artists.append(name) }
        writing = false; search = ""; rebuild()
        if studio.index.sourceGenres[name.key] == nil { Task { await extendArtist(name) } }
    }
    private func rebuild() {
        guard active else { variations = []; return }
        var deep = baseRule; deep.source = .fresh; deep.cap = 1; deep.variation += 11
        var recent = baseRule; recent.sort = .new; recent.cap = 2
        var direct = baseRule; direct.includeNeighbors = false; direct.cap = 10
        var results = [studio.draft(name:selectionName,rule:baseRule,color:2),
                       studio.draft(name:"Nouveaux horizons",rule:deep,color:0),
                       studio.draft(name:"Les plus récents",rule:recent,color:1)]
        if !artists.isEmpty { results.append(studio.draft(name:"Tes artistes uniquement",rule:direct,color:3)) }
        var seen = Set<[String]>()
        variations = results.filter { !$0.tracks.isEmpty && seen.insert($0.tracks.map(\.id)).inserted }
    }
    private func perform() {
        writing = false
        if mode == 2 {
            room.clearSearch()
            if !query.key.isEmpty { room.find(query,similar:false) }
            openingArtists = true
        } else if mode == 1 { online(playlists:false) }
        else if let genre = studio.genres.first(where: { $0.genreKey == query.genreKey }) { genres.insert(genre); search = ""; rebuild() }
        else if !query.key.isEmpty {
            let name = query
            pickArtist(name)
        }
    }
    private func extendArtist(_ name: String) async {
        guard artists.contains(name), !room.ban.matches(name) else { return }
        loading = true
        defer { loading = false }
        do {
            let songs = try await Catalog.shared.songs(name,country:room.publicCountry)
            if artists.contains(name) { studio.remember(songs.filter { $0.artist.key == name.key }); rebuild() }
        } catch { errorText = error.localizedDescription }
    }
    private func online(playlists:Bool) {
        let q = query.isEmpty ? selectionName : query
        guard !q.key.isEmpty else { return }
        writing = false; loading = true; errorText = nil; token = UUID()
        let current = token
        Task {
            defer { if current == token { loading = false } }
            do {
                if playlists {
                    let result = try await AppleLists.catalog(q)
                    guard current == token else { return }
                    cloud = result.filter { !room.ban.matches($0.name) && !room.ban.matches($0.item.curatorName ?? "") }
                    if cloud.isEmpty { errorText = "Aucune playlist trouvée chez Apple." }
                } else {
                    let terms = mode == 0 && query.isEmpty ? Array((artists + genres.sorted()).prefix(5)) : [q]
                    var found = [MixTrack]()
                    for term in terms {
                        guard current == token else { return }
                        found += try await Catalog.shared.songs(term,country:room.publicCountry)
                    }
                    guard current == token else { return }
                    remote = found
                    if mode == 0 { studio.remember(found); rebuild() }
                    if found.isEmpty { errorText = "Aucun morceau supplémentaire." }
                }
            } catch { if current == token { errorText = error.localizedDescription } }
        }
    }
}
