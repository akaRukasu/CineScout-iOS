import Foundation
import SwiftUI

@MainActor
final class ListeningRoom: ObservableObject {
    @Published var snapshot = Snapshot()
    @Published var base = Record.anthology
    @Published var chart = [Record]()
    @Published var press = [Record]()
    @Published var headlines = [Article]()
    @Published var neighbors = [Record]()
    @Published var picks = [Suggestion]()
    @Published var favoriteAlbums = [Record]()
    @Published var hidden = Set<String>()
    @Published var added = Set<String>()
    @Published var recent = [String]()
    @Published var onlyNew = false
    @Published var genres = Set<String>()
    @Published var updating = false
    @Published var syncing = false
    @Published var adding: String?
    @Published var catalogNote: String?
    @Published var useDeezer = false
    @Published var seedArtist = ""
    @Published var finding = false
    @Published var searchResults = [Record]()
    @Published var searchMessage: String?
    @Published var searchTerm = ""
    @Published var detail: Record?
    @Published var account = false
    @Published var filters = false
    @Published var tab = 0

    private let prefs: UserDefaults
    private var seed = Int.random(in: 0...1_000_000)
    private var started = false
    private var searchTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var syncTask: Task<Void, Never>?
    private var generation = UUID()

    init(defaults: UserDefaults = .standard) {
        prefs = defaults
        if let data = prefs.data(forKey: "shelf") {
            favoriteAlbums = (try? JSONDecoder().decode([Record].self, from: data)) ?? []
        }
        hidden = Set(prefs.stringArray(forKey: "hidden") ?? [])
        recent = prefs.stringArray(forKey: "recent") ?? []
        useDeezer = prefs.bool(forKey: "deezer")
        onlyNew = prefs.bool(forKey: "newArtists")
        rank()
    }
    var byPress: [Record] { Discovery.merge(press + base).filter { $0.review != nil } }
    var pool: [Record] { neighbors + snapshot.albums + byPress + chart }
    var availableGenres: [String] {
        var seen = Set<String>()
        return pool.map(\.genre).filter { seen.insert($0.genreKey).inserted }.sorted()
    }
    var blocked: Set<String> { hidden.union(added).union(favoriteAlbums.map(\.key)) }
    var artists: [String] {
        var seen = Set<String>()
        let list = snapshot.taste.favorites + favoriteAlbums.map(\.artist)
        return list.filter { seen.insert($0.key).inserted }
    }
    var knownCount: Int { snapshot.taste.keys.count }
    var activeFilter: Bool { onlyNew || !genres.isEmpty }
    var publicCountry: String { snapshot.country }
    func known(_ album: Record) -> Bool { added.contains(album.key) || snapshot.taste.contains(album) }
    func saved(_ album: Record) -> Bool { favoriteAlbums.contains { $0.key == album.key } }

    func rank() {
        var taste = snapshot.taste
        for album in favoriteAlbums {
            taste.listen(artist: album.artist, title: album.title, genre: album.genre, weight: 5)
        }
        let local = taste.favorites.prefix(5).flatMap { Discovery.editorial(from: $0, records: base) }
        picks = Discovery.rank(pool + local, taste: taste, excluded: blocked, recent: Set(recent),
                               freshArtists: onlyNew, genres: genres, seed: seed)
    }
    func shuffle() {
        let justSeen = picks.prefix(6).map { $0.album.key }
        recent = Array((justSeen + recent.filter { !justSeen.contains($0) }).prefix(min(36, max(1, pool.count / 2))))
        prefs.set(recent, forKey: "recent")
        seed = Int.random(in: 0...1_000_000)
        rank()
    }
    func filter(_ values: Set<String>, fresh: Bool) {
        genres = values
        onlyNew = fresh
        prefs.set(onlyNew, forKey: "newArtists")
        rank()
    }
    func save(_ item: Record) {
        if saved(item) { favoriteAlbums.removeAll { $0.key == item.key } }
        else { favoriteAlbums.insert(item, at: 0) }
        prefs.set(try? JSONEncoder().encode(favoriteAlbums), forKey: "shelf")
        rank()
    }
    func hide(_ item: Record) {
        hidden.insert(item.key)
        prefs.set(Array(hidden), forKey: "hidden")
        rank()
    }
    func resetHidden() {
        hidden.removeAll()
        prefs.removeObject(forKey: "hidden")
        rank()
    }
    func start() {
        guard !started else { return }
        started = true
        reload()
        if prefs.bool(forKey: "sync") { connect() }
    }
    func reload() {
        loadTask?.cancel()
        let country = publicCountry
        updating = true
        catalogNote = nil
        loadTask = Task {
            async let articles = Catalog.shared.headlines()
            let top = try? await Catalog.shared.chart(country: country)
            guard !Task.isCancelled else { return }
            if let top { chart = top; rank() }
            else { catalogNote = "Classement indisponible. Les disques déjà chargés restent accessibles." }
            let news = await articles
            guard !Task.isCancelled else { return }
            headlines = news
            var reviews = [Record]()
            for article in news.prefix(8) {
                guard !Task.isCancelled else { return }
                if let album = await Catalog.shared.match(article, country: country) { reviews.append(album) }
                if reviews.count >= 5 { break }
            }
            guard !Task.isCancelled else { return }
            if !reviews.isEmpty { press = reviews }
            updating = false
            rank()
        }
    }
    func connect() {
        guard !syncing else { return }
        syncing = true
        syncTask = Task {
            let state = await AppleAccess.sync()
            guard !Task.isCancelled else { return }
            let changed = publicCountry != state.country
            snapshot = state
            syncing = false
            prefs.set(state.state == .account || state.state == .device, forKey: "sync")
            rank()
            if changed { chart = []; press = []; rank(); reload() }
        }
    }
    func disconnect() {
        syncTask?.cancel()
        syncing = false
        let changed = snapshot.country != "FR"
        snapshot = Snapshot()
        added.removeAll()
        prefs.removeObject(forKey: "sync")
        clearSearch()
        neighbors.removeAll()
        rank()
        if changed { chart = []; press = []; rank(); reload() }
    }
    func add(_ album: Record) async throws {
        guard adding == nil else { throw AppleIssue.unconfirmed }
        adding = album.id
        defer { adding = nil }
        try await AppleAccess.add(album)
        added.insert(album.key)
        rank()
    }
    func setExternal(_ value: Bool) {
        useDeezer = value
        prefs.set(value, forKey: "deezer")
        if !value { clearSearch() }
    }
    func clearSearch() {
        generation = UUID()
        searchTask?.cancel()
        searchTerm = ""
        seedArtist = ""
        searchMessage = nil
        searchResults = []
        finding = false
    }
    func find(_ name: String, similar: Bool) {
        let input = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.key.isEmpty else { return }
        searchTask?.cancel()
        generation = UUID()
        let token = generation
        searchTerm = input
        seedArtist = similar ? input : ""
        finding = true
        searchMessage = nil
        searchResults = []
        searchTask = Task {
            defer { if token == generation { finding = false } }
            do {
                let found: [Record]
                if similar {
                    let local = Discovery.editorial(from: input, records: base)
                    if snapshot.state == .account, let apple = try? await AppleAccess.neighbors(input) {
                        found = apple + local
                    } else if useDeezer, !Task.isCancelled {
                        do { found = try await Catalog.shared.related(input, country: publicCountry) + local }
                        catch {
                            guard !local.isEmpty else { throw error }
                            found = local
                        }
                    } else if !local.isEmpty {
                        found = local
                    } else {
                        guard token == generation else { return }
                        searchMessage = "Pour explorer les artistes proches, connecte Apple Music ou active la recherche via Deezer ci-dessous."
                        return
                    }
                } else {
                    found = try await Catalog.shared.search(input, country: publicCountry)
                }
                guard token == generation else { return }
                if similar {
                    neighbors = found
                    let identifiers = Set(found.map(\.key))
                    let eligible = Discovery.merge(found + byPress).filter { identifiers.contains($0.key) }
                    let choices = Discovery.rank(eligible, taste: snapshot.taste, excluded: blocked,
                                                 recent: [], freshArtists: onlyNew, genres: [], seed: seed)
                    searchResults = choices.map(\.album)
                    rank()
                } else {
                    let keys = Set(found.map(\.key))
                    searchResults = Discovery.merge(found + byPress).filter { keys.contains($0.key) }
                }
                if searchResults.isEmpty {
                    searchMessage = similar ? "Aucune découverte supplémentaire pour cet artiste. Essaie un autre nom." : "Aucun album trouvé dans ce catalogue."
                }
            } catch {
                if token == generation { searchMessage = error.localizedDescription }
            }
        }
    }
}
