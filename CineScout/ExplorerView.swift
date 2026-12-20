import SwiftUI

struct ExplorerView: View {
    @EnvironmentObject private var model: LibraryModel
    let openSettings: () -> Void
    let openSearch: () -> Void
    @State private var movie = BrowseFilters()
    @State private var tv = BrowseFilters(kind: .tv)
    @State private var kind = StreamingMedia.movie
    @State private var showFilters = false
    @State private var results = CatalogResults()
    @State private var loading = false
    @State private var error: String?
    @State private var generation = UUID()
    @State private var active: Request?
    @State private var lastHidden: TMItem?

    private struct Request: Equatable {
        var filters: BrowseFilters
        var token: String
    }

    private var filters: BrowseFilters {
        get { kind == .movie ? movie : tv }
        nonmutating set { if kind == .movie { movie = newValue } else { tv = newValue } }
    }
    private var request: Request { Request(filters: filters, token: model.tmdbKey) }
    private var visible: [TMItem] { results.items.filter(model.canSuggest) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Picker("Catalogue", selection: $kind) {
                        ForEach(StreamingMedia.allCases) { entry in Text(entry.label).tag(entry) }
                    }.pickerStyle(.segmented)
                    quickFilters
                    HStack {
                        Button { showFilters = true } label: {
                            Label(filters.activeCount == 0 ? "Filtres" : "Filtres · \(filters.activeCount)",
                                  systemImage: "slider.horizontal.3")
                        }
                        .glassButtonStyle(prominent: filters.activeCount > 0)
                        Spacer()
                        Menu {
                            Picker("Trier", selection: Binding(get: { filters.sort }, set: { filters.sort = $0 })) {
                                ForEach(BrowseSort.allCases) { sort in Text(sort.rawValue).tag(sort) }
                            }
                        } label: {
                            Label(filters.sort.rawValue, systemImage: "arrow.up.arrow.down")
                                .font(.subheadline.weight(.medium))
                        }.glassButtonStyle()
                    }
                    if filters.activeCount > 0 {
                        HStack(alignment: .firstTextBaseline) {
                            Text(filters.summary).font(.footnote).foregroundStyle(.secondary)
                            Spacer()
                            Button("Effacer") { filters = BrowseFilters(kind: kind) }.font(.footnote.bold())
                        }
                    }
                    if let hidden = lastHidden {
                        Button("Réafficher « \(hidden.display) »") {
                            model.setHidden(hidden, false)
                            lastHidden = nil
                        }.font(.footnote)
                    }
                    grid
                }
                .padding(16).frame(maxWidth: 950).frame(maxWidth: .infinity)
            }
            .background { CinemaBackground() }
            .navigationTitle("Explorer")
            .toolbar { Button("Rechercher", systemImage: "magnifyingglass", action: openSearch) }
            .sheet(isPresented: $showFilters) {
                FilterPanel(initial: filters) { value in filters = value }
            }
            .task(id: request) { await reload(request, debounce: true) }
            .refreshable { await reload(request, debounce: false) }
        }
    }

    private var quickFilters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(CatalogGenre.choices(kind), id: \.self) { id in
                    let selected = filters.included.contains(id)
                    let excluded = filters.excluded.contains(id)
                    Button {
                        filters.toggle(id)
                    } label: {
                        HStack(spacing: 5) {
                            if selected || excluded { Image(systemName: selected ? "checkmark" : "minus.circle") }
                            Text(CatalogGenre.name(id))
                        }
                        .font(.subheadline.weight(.medium)).padding(.horizontal, 15).frame(minHeight: 44)
                        .background(selected ? Color.accentColor.opacity(0.23) : Color(uiColor: .secondarySystemGroupedBackground),
                                    in: Capsule())
                        .overlay { Capsule().strokeBorder(selected ? Color.accentColor : .secondary.opacity(0.18)) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden)
    }

    @ViewBuilder private var grid: some View {
        if model.tmdbKey.isEmpty {
            ContentUnavailableView {
                Label("Explorer le catalogue", systemImage: "film")
            } description: { Text("Connecte TMDb dans les réglages.") } actions: { Button("Configurer TMDb", action: openSettings).glassButtonStyle() }
        } else if active != request || (loading && visible.isEmpty) {
            ProgressView("Recherche dans le catalogue…").frame(maxWidth: .infinity, minHeight: 160)
        } else {
            if visible.isEmpty && error == nil {
                ContentUnavailableView("Aucun titre sur ces pages", systemImage: "magnifyingglass",
                                       description: Text("Essaie « Au moins un » ou enlève un filtre."))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 15, alignment: .top)], spacing: 20) {
                ForEach(visible, id: \.key) { item in
                    BrowsePoster(item: item, showTorrent: true, onHide: {
                        model.setHidden(item, true)
                        lastHidden = item
                    })
                    .overlay(alignment: .topTrailing) {
                        ArtworkBookmarkButton(title: item.display, saved: model.isWishlisted(item)) { model.toggle(item) }
                            .padding(5)
                    }
                }
            }
            if let error { Text(error).font(.subheadline).foregroundStyle(.secondary) }
            if results.nextPage != nil {
                Button(loading ? "Chargement…" : error == nil ? "Plus de titres" : "Réessayer") {
                    let captured = request
                    let ticket = generation
                    Task { await load(captured, ticket: ticket) }
                }
                .glassButtonStyle().disabled(loading).frame(maxWidth: .infinity)
            }
        }
    }

    private func reload(_ input: Request, debounce: Bool) async {
        let ticket = UUID()
        generation = ticket
        active = input
        error = nil
        results = CatalogResults()
        loading = false
        guard !input.token.isEmpty else { return }
        if debounce {
            loading = true
            do { try await Task.sleep(for: .milliseconds(230)) } catch { return }
            guard generation == ticket else { return }
            loading = false
        }
        await load(input, ticket: ticket)
    }

    private func load(_ input: Request, ticket: UUID) async {
        guard generation == ticket, request == input, !loading else { return }
        loading = true
        error = nil
        defer { if generation == ticket { loading = false } }
        do {
            for _ in 0..<3 {
                guard let page = results.nextPage else { break }
                let response: TMPage = try await model.catalog(input.filters.endpoint(page: page))
                try Task.checkCancellation()
                guard generation == ticket, request == input else { return }
                if results.append(response, page: page, including: { input.filters.matches($0) && model.canSuggest($0) }) {
                    break
                }
            }
        } catch {
            if !Task.isCancelled && generation == ticket { self.error = error.localizedDescription }
        }
    }
}

extension BrowseFilters {
    static let languages = [("", "Toutes"), ("fr", "Français"), ("en", "Anglais"), ("ja", "Japonais"),
                            ("ko", "Coréen"), ("es", "Espagnol"), ("it", "Italien"), ("de", "Allemand"),
                            ("zh", "Mandarin"), ("pt", "Portugais"), ("hi", "Hindi"), ("ar", "Arabe")]

    var summary: String {
        var parts = [String]()
        if !included.isEmpty {
            parts.append(included.sorted().map(CatalogGenre.name).joined(separator: rule == .all ? " et " : " ou "))
        }
        if !excluded.isEmpty { parts.append("Sans " + excluded.sorted().map(CatalogGenre.name).joined(separator: ", ")) }
        if !minYear.isEmpty || !maxYear.isEmpty { parts.append("\(minYear.isEmpty ? "…" : minYear)–\(maxYear.isEmpty ? "…" : maxYear)") }
        if rating > 0 { parts.append("≥ \(rating.formatted())/10") }
        if votes > 0 { parts.append("≥ \(votes) votes") }
        if maxRuntime > 0 { parts.append("≤ \(maxRuntime) min") }
        if !language.isEmpty, let name = Self.languages.first(where: { $0.0 == language })?.1 { parts.append(name) }
        if streaming { parts.append(providers.isEmpty ? "Streaming FR" : "\(providers.count) plateforme(s)") }
        return parts.joined(separator: " · ")
    }
}
