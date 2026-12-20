import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var model: LibraryModel
    @Environment(\.dynamicTypeSize) private var dynamicType
    let openSettings: () -> Void
    @State private var showsFilters = false
    @State private var page = 0

    private var suggestions: [TMItem] {
        model.discoveries.filter { $0.kind == model.mediaType && model.canSuggest($0) }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let titles = suggestions
                let featured = Array(titles.prefix(5))
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !featured.isEmpty {
                            spotlight(featured, top: proxy.safeAreaInsets.top, width: proxy.size.width)
                        } else {
                            catalogueBar
                                .padding(.top, proxy.safeAreaInsets.top + 6)
                                .padding(.bottom, 16)
                                .background(CinemaPalette.ink)
                        }

                        VStack(alignment: .leading, spacing: 20) {
                            NavigationLink {
                                RouletteView(openSettings: openSettings)
                            } label: {
                                RouletteEntryCard()
                            }
                            .buttonStyle(.plain)
                            RecommendationLinks(openSettings: openSettings)
                            catalogueFeedback
                            if titles.count > 1 {
                                Text("À explorer").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 142), spacing: 16, alignment: .top)], spacing: 22) {
                                    ForEach(titles.dropFirst(), id: \.key, content: movieCard)
                                }
                            }
                            if model.hasMore && !model.tmdbKey.isEmpty {
                                Button(model.busy ? "Chargement…" : "Afficher plus de titres") {
                                    Task { await model.discover(more: true) }
                                }
                                .glassButtonStyle()
                                .disabled(model.busy)
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 18)
                        .frame(maxWidth: 900)
                        .frame(maxWidth: .infinity)
                    }
                }
                .ignoresSafeArea(.container, edges: .top)
                .refreshable { await model.discover() }
                .onChange(of: featured.map(\.key)) { _, _ in page = 0 }
            }
            .background { CinemaBackground() }
            .navigationTitle("Découvrir")
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: model.mediaType) { _, _ in
                model.genre = ""
                Task { await model.discover() }
            }
            .sheet(isPresented: $showsFilters) { DiscoveryFilters(model: model) }
        }
    }

    private var catalogueBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: "movieclapper.fill")
                    .font(.title3.bold()).foregroundStyle(CinemaPalette.gold)
                if !dynamicType.isAccessibilitySize {
                    Text("CinéScout").font(.title3.weight(.heavy)).tracking(-0.75)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .foregroundStyle(.white)
            .accessibilityElement(children: .ignore).accessibilityLabel("CinéScout")
            Spacer(minLength: 0)
            GlassControlGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Catalogue", selection: $model.mediaType) {
                            Text("Films").tag("movie")
                            Text("Séries").tag("tv")
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(model.mediaType == "movie" ? "Films" : "Séries")
                            Image(systemName: "chevron.down").font(.caption2.bold())
                        }
                        .font(.subheadline.bold()).lineLimit(1)
                    }
                    .buttonBorderShape(.capsule)
                    .glassButtonStyle()
                    .disabled(model.busy)
                    Button("Filtres", systemImage: "slider.horizontal.3") { showsFilters = true }
                        .labelStyle(.iconOnly)
                        .buttonBorderShape(.circle)
                        .glassButtonStyle()
                        .disabled(model.busy || model.tmdbKey.isEmpty)
                }
                .controlSize(.large)
            }
        }
        .tint(.white)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 18)
    }

    private func spotlight(_ featured: [TMItem], top: CGFloat, width: CGFloat) -> some View {
        let height = min(525, max(414, width * 1.10)) + top + (dynamicType.isAccessibilitySize ? 156 : 0)
        return TabView(selection: $page) {
            ForEach(Array(featured.enumerated()), id: \.element.key) { index, item in
                featuredCard(item, total: featured.count, index: index)
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: height)
        .background(CinemaPalette.ink)
        .overlay(alignment: .top) {
            catalogueBar.padding(.top, top + 5)
        }
    }

    private func featuredCard(_ item: TMItem, total: Int, index: Int) -> some View {
        ZStack(alignment: .bottomLeading) {
            GeometryReader { proxy in
                Poster(path: item.backdrop_path ?? item.poster_path, landscape: item.backdrop_path != nil,
                       cornerRadius: 0, ratio: proxy.size.width / max(1, proxy.size.height))
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            LinearGradient(stops: [
                .init(color: .black.opacity(0.74), location: 0),
                .init(color: .black.opacity(0.025), location: 0.34),
                .init(color: .clear, location: 0.43),
                .init(color: CinemaPalette.ink.opacity(0.75), location: 0.75),
                .init(color: CinemaPalette.ink, location: 1)
            ], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 7) {
                    Capsule().fill(CinemaPalette.gold).frame(width: 19, height: 2)
                    Text(model.personalized && model.genre.isEmpty && model.hasTasteProfile ? "POUR TOI" : "À LA UNE")
                        .font(.caption2.bold()).tracking(1.7)
                }
                .foregroundStyle(CinemaPalette.gold)
                Text(item.display).font(.system(.largeTitle, design: .default, weight: .heavy))
                    .tracking(-0.8).lineLimit(2).minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    if let score = item.vote_average, score > 0 {
                        Image(systemName: "star.fill").font(.caption).foregroundStyle(CinemaPalette.gold)
                        Text(score.formatted(.number.precision(.fractionLength(1))))
                            .fontWeight(.bold).foregroundStyle(CinemaPalette.gold)
                            .accessibilityLabel("Note TMDb \(score.formatted(.number.precision(.fractionLength(1)))) sur 10")
                    }
                    Text([item.year.map(String.init), item.kindLabel, genreName(item)]
                        .compactMap { $0 }.joined(separator: "  ·  ")).lineLimit(2)
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.86))
                HStack(spacing: 8) {
                    GlassControlGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            NavigationLink { DetailView(item: item) } label: {
                                Label("Voir la fiche", systemImage: "info.circle")
                                    .font(.subheadline.bold()).foregroundStyle(.black)
                            }
                            .tint(.white)
                            .buttonBorderShape(.capsule)
                            .glassButtonStyle(prominent: true)
                            .controlSize(.large)
                            bookmark(for: item)
                        }
                    }
                    Spacer(minLength: 0)
                    if total > 1 && !dynamicType.isAccessibilitySize {
                        HStack(spacing: 5) {
                            ForEach(0..<total, id: \.self) { position in
                                Capsule().fill(.white.opacity(position == index ? 1 : 0.4))
                                    .frame(width: position == index ? 18 : 5, height: 5)
                            }
                        }
                        .accessibilityLabel("Titre \(index + 1) sur \(total)")
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 20)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .clipped()
    }

    private func genreName(_ item: TMItem) -> String? {
        let kind: StreamingMedia = item.kind == "tv" ? .tv : .movie
        guard let genre = item.genre_ids?.first else { return nil }
        if genre == 16 { return "Animation" }
        if genre == 10759 { return "Action et aventure" }
        if genre == 10765 { return "SF et fantastique" }
        return RouletteGenre.allCases.first { $0.code(for: kind) == genre }?.label
    }

    @ViewBuilder private var catalogueFeedback: some View {
        if model.tmdbKey.isEmpty {
            ContentUnavailableView {
                Label("Découvrir des titres", systemImage: "sparkles.tv")
            } description: {
                Text("Connecte TMDb pour explorer les films et les séries.")
            } actions: {
                Button("Configurer TMDb", action: openSettings).glassButtonStyle(prominent: true)
            }
        } else if !model.discoveryMessage.isEmpty {
            Label(model.discoveryMessage, systemImage: "exclamationmark.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Réessayer") { Task { await model.discover() } }
                .glassButtonStyle()
        } else if suggestions.isEmpty {
            if model.busy {
                ProgressView("Recherche de titres…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else {
                ContentUnavailableView("Aucun titre à proposer", systemImage: "film",
                                       description: Text("Essaie d’autres filtres ou affiche plus de titres."))
            }
        }
    }

    private func movieCard(_ item: TMItem) -> some View {
        NavigationLink { DetailView(item: item) } label: {
            VStack(alignment: .leading, spacing: 7) {
                Poster(path: item.poster_path, cornerRadius: 18)
                    .overlay(alignment: .bottomLeading) { CinemaScore(item: item).padding(8) }
                Text(item.display).font(.headline).lineLimit(2)
                metadata(item)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            bookmark(for: item).padding(7)
        }
    }

    private func bookmark(for item: TMItem) -> some View {
        ArtworkBookmarkButton(title: item.display, saved: model.isWishlisted(item)) { model.toggle(item) }
    }

    private func metadata(_ item: TMItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if let date = item.releaseDateText {
                Text(date).foregroundStyle(.secondary)
            }
            if model.owns(item) {
                Label("Sur Jellyfin", systemImage: "checkmark.circle").foregroundStyle(.secondary)
            }
            TorrentIndicator(item: item)
        }
        .font(.caption)
    }
}

struct DiscoveryFilters: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: LibraryModel
    @State private var genre: String
    @State private var minYear: String
    @State private var maxYear: String
    @State private var minRating: Double
    @State private var language: String
    @State private var sort: String
    @State private var personalized: Bool

    init(model: LibraryModel) {
        self.model = model
        _genre = State(initialValue: model.genre)
        _minYear = State(initialValue: model.minYear)
        _maxYear = State(initialValue: model.maxYear)
        _minRating = State(initialValue: model.minRating)
        _language = State(initialValue: model.originalLanguage)
        _sort = State(initialValue: model.sort)
        _personalized = State(initialValue: model.personalized)
    }

    private var genres: [(String, String)] {
        let shared = [("Tous", ""), ("Comédie", "35"), ("Drame", "18"), ("Crime", "80"), ("Animation", "16"), ("Documentaire", "99")]
        return shared + (model.mediaType == "tv"
            ? [("Action et aventure", "10759"), ("Science-fiction et fantasy", "10765"), ("Mystère", "9648")]
            : [("Action", "28"), ("Horreur", "27"), ("Thriller", "53"), ("Science-fiction", "878")])
    }

    private var validYears: Bool {
        let from = minYear.isEmpty ? 1874 : Int(minYear) ?? 0
        let until = maxYear.isEmpty ? 2100 : Int(maxYear) ?? 0
        return (1874...2100).contains(from) && (from...2100).contains(until)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Catalogue") {
                    Picker("Genre", selection: $genre) {
                        ForEach(genres.indices, id: \.self) { index in
                            Text(genres[index].0).tag(genres[index].1)
                        }
                    }
                    Picker("Langue originale", selection: $language) {
                        Text("Toutes").tag("")
                        Text("Français").tag("fr")
                        Text("Anglais").tag("en")
                        Text("Japonais").tag("ja")
                        Text("Coréen").tag("ko")
                        Text("Espagnol").tag("es")
                    }
                    Picker("Trier par", selection: $sort) {
                        Text("Popularité").tag("popularity.desc")
                        Text("Note").tag("vote_average.desc")
                        Text("Nombre de votes").tag("vote_count.desc")
                    }
                }
                Section("Sortie et note") {
                    TextField("Année de début", text: $minYear).keyboardType(.numberPad)
                    TextField("Année de fin", text: $maxYear).keyboardType(.numberPad)
                    LabeledContent("Note minimale", value: minRating == 0 ? "Toutes" : minRating.formatted())
                    Slider(value: $minRating, in: 0...10, step: 0.5)
                        .accessibilityLabel("Note minimale")
                    if !validYears { Text("Entre deux années valides, dans l’ordre.").foregroundStyle(.orange) }
                }
                Section {
                    Toggle("Selon mes goûts", isOn: $personalized).disabled(!genre.isEmpty)
                } footer: {
                    Text("Les films et séries déjà présents sur Jellyfin sont masqués.")
                }
                Button("Réinitialiser les filtres") {
                    genre = ""; minYear = ""; maxYear = ""; minRating = 0
                    language = ""; sort = "popularity.desc"; personalized = true
                }
            }
            .navigationTitle("Filtres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Appliquer") {
                        model.genre = genre
                        model.minYear = minYear
                        model.maxYear = maxYear
                        model.minRating = minRating
                        model.originalLanguage = language
                        model.sort = sort
                        model.personalized = personalized
                        dismiss()
                        Task { await model.discover() }
                    }.disabled(!validYears || model.busy)
                }
            }
        }
    }
}
