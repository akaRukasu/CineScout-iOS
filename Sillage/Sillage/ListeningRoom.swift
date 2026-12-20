import Foundation
import SwiftUI

@MainActor
final class ListeningRoom: ObservableObject {
    let studio: PlaylistStudio
    @Published var pressVisible = false
    @Published var openNeighbors = false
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
    @Published var filter = ListeningFilter()
    @Published var pins = [String]()
    @Published var muted = [String]()
    @Published var journal = [ListeningEntry]()
    @Published var focusedGuide: String?
    @Published var libraryTab = 0
    @Published var pendingOpinion: Record?
    @Published var sequence = [Record]()
    @Published var tape = false
    let guides = SceneGuide.all
    let map = ListeningMap(SceneGuide.all)
    private var sceneRecords = SceneGuide.all.flatMap(\.albums)
    private var relatedResults = [Record]()
    private var prefs: UserDefaults
    private var seed = Int.random(in: 0...1_000_000)
    private var started = false
    private var searchTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var syncTask: Task<Void, Never>?
    private var generation = UUID()
    private var pinTask: Task<Void, Never>?
    private var pinResults = [Record]()

    init(defaults: UserDefaults = .standard) {
        studio = PlaylistStudio(folder: defaults === UserDefaults.standard ? nil : URL.applicationSupportDirectory.appendingPathComponent("PreviewStudio"))
        prefs = defaults
        func decode<T:Decodable>(_ key: String, _ fallback: T) -> T {
            guard let data = defaults.data(forKey: key) else { return fallback }
            return (try? JSONDecoder().decode(T.self, from: data)) ?? fallback
        }
        favoriteAlbums = decode("shelf", [Record]())
        hidden = Set(prefs.stringArray(forKey: "hidden") ?? [])
        recent = prefs.stringArray(forKey: "recent") ?? []
        useDeezer = prefs.bool(forKey: "deezer")
        journal = decode("notes.v2", [ListeningEntry]())
        pins = prefs.stringArray(forKey: "inspiration") ?? []
        muted = prefs.stringArray(forKey: "banned") ?? []
        filter.newArtists = prefs.bool(forKey: "newArtists")
        filter = decode("filters.v2", filter)
        rank()
    }
    var ban: ArtistBan { ArtistBan(muted) }
    var byPress: [Record] {
        let blocked = ban
        return Discovery.merge(press + base + sceneRecords.filter { $0.review != nil }).filter {
            $0.review != nil && !blocked.matches($0.artist) && !hidden.contains($0.key)
        }
    }
    var feed: [Article] { let b = ban; return headlines.filter { !b.matches($0.artist) } }
    var pool: [Record] { neighbors + pinResults + snapshot.albums + press + base + sceneRecords + chart }
    var availableGenres: [String] {
        var seen = Set<String>()
        return pool.map(\.genre).filter { seen.insert($0.genreKey).inserted }.sorted()
    }
    var blocked: Set<String> { hidden.union(added).union(favoriteAlbums.map(\.key)).union(journal.map(\.id)) }
    var artists: [String] {
        var seen = Set<String>()
        let list = pins + journal.filter { ($0.stars ?? 0) >= 4 }.map(\.album.artist) + snapshot.taste.favorites + favoriteAlbums.map(\.artist)
        let b = ban
        return list.filter { seen.insert($0.key).inserted && !b.matches($0) }
    }
    var knownCount: Int { snapshot.taste.keys.count }
    var activeFilter: Bool { filter.active }
    var publicCountry: String { snapshot.country }
    func known(_ album: Record) -> Bool { added.contains(album.key) || snapshot.taste.contains(album) || entry(album) != nil }
    func saved(_ album: Record) -> Bool { favoriteAlbums.contains { $0.key == album.key } }
    func entry(_ album: Record) -> ListeningEntry? { journal.first { $0.id == album.key } }
    func pinned(_ artist: String) -> Bool { pins.contains { $0.key == artist.key } }
    var profile: PersonalTaste {
        PersonalTaste(taste: snapshot.taste, filter: filter, ban: ban, excluded: blocked,
                      recent: Set(recent), pins: pins, journal: journal, pending: favoriteAlbums, seed: seed)
    }
    func filteredGuide(_ guide: SceneGuide) -> [Record] {
        let p = profile
        return guide.albums.filter { p.canRecommend($0) }
    }
    func why(_ album: Record) -> [String] { picks.first { $0.album.key == album.key }?.reasons ?? [] }
    func rank() {
        let p = profile
        picks = MixtapeEngine.rank(Discovery.merge(pool), profile: p, map: map)
        if !seedArtist.isEmpty {
            var local = p
            local.filter = ListeningFilter()
            local.filter.newArtists = filter.newArtists
            searchResults = MixtapeEngine.rank(relatedResults, profile: local, map: map, limit: 18).map(\.album)
        }
        sequence = sequence.filter { p.canRecommend($0) }
        studio.update(profile: p, picks: picks, hidden: hidden, known: added, related: neighbors + snapshot.albums + pinResults)
    }
    func apply(_ value: ListeningFilter) {
        filter = value
        prefs.set(try? JSONEncoder().encode(filter), forKey: "filters.v2")
        rank()
    }
    func shuffle() {
        let seen = picks.prefix(10).map { $0.album.key }
        recent = Array((seen + recent.filter { !seen.contains($0) }).prefix(60))
        prefs.set(recent, forKey: "recent")
        seed = Int.random(in: 0...1_000_000)
        rank()
    }
    func buildTape(_ length: Int = 5, renew: Bool = false) {
        focusedGuide = nil
        if renew { shuffle() }
        sequence = Array(picks.prefix(length).map(\.album))
        tape = true
    }
    func review(_ album: Record, stars: Int?, note: String, date: Date) {
        journal.removeAll { $0.id == album.key }
        let text = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000))
        journal.insert(ListeningEntry(album: album, date: date, stars: stars.map { min(5,max(1,$0)) }, note: text), at: 0)
        journal.sort { $0.date > $1.date }
        favoriteAlbums.removeAll { $0.key == album.key }
        prefs.set(try? JSONEncoder().encode(favoriteAlbums), forKey: "shelf")
        commitNotes()
    }
    func clearOpinion(_ album: Record) {
        journal.removeAll { $0.id == album.key }
        commitNotes()
    }
    private func commitNotes() {
        prefs.set(try? JSONEncoder().encode(journal), forKey: "notes.v2")
        rank()
    }
    func mute(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.key.isEmpty, !muted.contains(where: { $0.key == name.key }) else { return }
        muted.append(name)
        prefs.set(muted, forKey: "banned")
        let b = ban
        pinResults.removeAll { $0.relatedTo.map(b.matches) == true }
        pins.removeAll { b.matches($0) }
        prefs.set(pins, forKey: "inspiration")
        rank()
    }
    func unmute(_ name: String) {
        muted.removeAll { $0.key == name.key }
        prefs.set(muted, forKey: "banned")
        rank()
    }
    func pin(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.key.isEmpty, !ban.matches(name) else { return }
        if pinned(name) { pins.removeAll { $0.key == name.key } }
        else { pins.insert(name, at: 0) }
        prefs.set(pins, forKey: "inspiration")
        rank()
        expandPins()
    }
    private func expandPins() {
        pinTask?.cancel()
        pinResults = []
        guard snapshot.state == .account else { rank(); return }
        pinTask = Task {
            for name in pins.prefix(4) {
                guard !Task.isCancelled else { return }
                if let records = try? await AppleAccess.neighbors(name, maxArtists: 5), !Task.isCancelled {
                    pinResults.append(contentsOf: records)
                    rank()
                }
            }
        }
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
        if studio.lists.contains(where: { $0.rule?.source == .device }) { studio.resumeLibrary() }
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
            expandPins()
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
        studio.disconnect()
        expandPins()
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
        relatedResults = []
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
        relatedResults = []
        searchTask = Task {
            defer { if token == generation { finding = false } }
            do {
                let found: [Record]
                if similar {
                    let local = Discovery.editorial(from: input, records: base) + map.related(input, records: sceneRecords + base)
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
                    let offline = (base + sceneRecords).filter { $0.artist.key.contains(input.key) || $0.title.key.contains(input.key) }
                    do { found = try await Catalog.shared.search(input, country: publicCountry) + offline }
                    catch {
                        guard !offline.isEmpty else { throw error }
                        found = offline
                    }
                }
                guard token == generation else { return }
                if similar {
                    neighbors = found
                    let keys = Set(found.map(\.key))
                    relatedResults = Discovery.merge(found + byPress).filter { keys.contains($0.key) }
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
