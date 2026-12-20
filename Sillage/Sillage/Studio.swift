import SwiftUI
import MusicKit

@MainActor
final class PlaylistStudio: ObservableObject {
    @Published var lists: [StudioList] = []
    @Published var feature = [StudioList]()
    @Published var showing: StudioList?
    @Published var editing: StudioList?
    @Published var addTrack: MixTrack?
    @Published var apple = [AppleShelf]()
    @Published var cloudBusy = false
    @Published var cloudNote: String?
    @Published var libraryCount = 0
    @Published var loadBusy = false
    @Published var archiveError: String?
    @Published var revision = 0
    private(set) var index: StudioIndex
    private var context = PersonalTaste()
    private var picks = [Suggestion]()
    private var hidden = Set<String>()
    private var known = Set<String>()
    private var local = [MixTrack]()
    private var expanded = [MixTrack]()
    private var related = [Record]()
    private var cycle = 0
    private var cloudToken = UUID()
    private let folder: URL
    private var saveURL: URL { folder.appendingPathComponent("Playlists-v3.json") }
    private var memoryURL: URL { folder.appendingPathComponent("Catalogue-v3.json") }
    var genres: [String] {
        var seen = Set<String>()
        return (MixLibrary.bundled.genres + index.extra.map(\.track.genre)).filter { !$0.isEmpty && seen.insert($0.genreKey).inserted }.sorted()
    }

    init(folder: URL? = nil) {
        self.folder = folder ?? URL.applicationSupportDirectory.appendingPathComponent("Studio", isDirectory: true)
        index = StudioIndex(map: ListeningMap(SceneGuide.all))
        do {
            try FileManager.default.createDirectory(at: self.folder, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: saveURL.path) {
                lists = try JSONDecoder().decode([StudioList].self, from: Data(contentsOf: saveURL))
            }
            if let data = try? Data(contentsOf: memoryURL) {
                expanded = (try? JSONDecoder().decode([MixTrack].self, from: data)) ?? []
            }
        } catch { archiveError = "Lecture des playlists impossible. Les données existantes sont conservées." }
    }

    private func persist(_ snapshot: [StudioList]) -> Bool {
        guard archiveError == nil else { return false }
        do {
            try JSONEncoder().encode(snapshot).write(to: saveURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            lists = snapshot
            return true
        } catch { archiveError = "Sillage n’a pas pu enregistrer les changements sur cet iPhone."; return false }
    }

    func update(profile: PersonalTaste, picks: [Suggestion], hidden: Set<String>, known: Set<String>, related: [Record]) {
        self.context = profile; self.picks = picks; self.hidden = hidden; self.known = known; self.related = related
        reindex()
    }
    private func reindex() {
        index.update(profile: context, picks: picks, hidden: hidden, known: known,
                     more: expanded, local: local, neighbors: related)
        refresh()
    }
    func refresh() {
        let now = Date()
        var drafts = lists
        for i in drafts.indices {
            if let rule = drafts[i].rule { drafts[i].tracks = index.mix(rule, at: now) }
        }
        // A refresh never writes to the Apple account.
        if drafts != lists { lists = drafts }
        let loved = context.journal.filter { ($0.stars ?? 0) >= 4 }.map(\.album.artist)
        let seeds = (context.pins + loved + context.taste.favorites).filter { !context.ban.matches($0) }
        let guides = SceneGuide.all
        var featured = [StudioList]()
        if let artist = seeds.first {
            let rule = MixRule(artists: [artist], count: 18, cap: 2, variation: cycle)
            let tracks = index.mix(rule, at: now)
            if !tracks.isEmpty {
                featured.append(StudioList(name: "Autour de " + artist, rule: rule, tracks: tracks, color: 2))
            }
        }
        let fresh = MixRule(source: .fresh, count: 24, cap: 1, variation: cycle)
        let rotation = index.mix(fresh, at: now)
        if !rotation.isEmpty { featured.append(StudioList(name: "Belles inconnues", rule: fresh, tracks: rotation, color: 0)) }
        for i in guides.indices where featured.count < 6 {
            let scene = guides[(i + cycle) % guides.count]
            let rule = MixRule(scene: scene.id, count: 18, cap: 3, variation: cycle)
            let records = index.mix(rule, at: now)
            if !records.isEmpty {
                featured.append(StudioList(name: scene.title, rule: rule, tracks: records, color: (i+1) % 6))
            }
        }
        feature = featured
        revision &+= 1
    }
    func reroll() { cycle = (cycle + 3) % 997; refresh() }
    func draft(name: String, rule: MixRule, color: Int = 0) -> StudioList {
        StudioList(name: name, rule: rule, tracks: index.mix(rule), color: color)
    }
    func stored(_ id: UUID) -> StudioList? { lists.first { $0.id == id } }
    func preview(_ item: StudioList) -> StudioList {
        var copy = item
        if let rule = item.rule { copy.tracks = index.mix(rule) }
        return copy
    }
    @discardableResult
    func save(_ item: StudioList) -> Bool {
        var updated = preview(item)
        updated.name = String(updated.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        guard !updated.name.isEmpty else { return false }
        updated.updated = .now
        var snapshot = lists.filter { $0.id != item.id }
        snapshot.insert(updated, at: 0)
        return persist(snapshot)
    }
    func remove(_ id: UUID) -> Bool { persist(lists.filter { $0.id != id }) }
    func find(_ text: String, maximum: Int = 50) -> [MixTrack] {
        let terms = text.key.split(separator: " ").map(String.init)
        var used = Set<String>()
        return Array((StudioIndex.core + index.extra).lazy.filter { song in
            terms.allSatisfy { song.query.contains($0) } && used.insert(song.track.id).inserted
        }.prefix(maximum).map(\.track))
    }
    func remember(_ tracks: [MixTrack]) {
        let bundled = Set(StudioIndex.core.map(\.track.id))
        var seen = bundled
        let changed = (tracks + expanded).filter { seen.insert($0.id).inserted }
        guard changed != expanded else { return }
        expanded = changed
        do { try JSONEncoder().encode(expanded).write(to: memoryURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        catch { cloudNote = "Catalogue supplémentaire disponible pour cette session seulement." }
        reindex()
    }
    func add(_ track: MixTrack, to item: StudioList) -> Bool {
        guard var list = stored(item.id), !list.smart else { return false }
        let count = list.tracks.count
        list.add(track)
        return list.tracks.count > count && save(list)
    }
    func loadApple() async {
        guard !cloudBusy else { return }
        let token = cloudToken
        cloudBusy = true; cloudNote = nil
        defer { if token == cloudToken { cloudBusy = false } }
        do {
            let result = try await AppleLists.allLists()
            guard token == cloudToken else { return }
            apple = result
            if result.isEmpty { cloudNote = "Aucune playlist accessible dans Musique." }
        } catch { if token == cloudToken { cloudNote = error.localizedDescription } }
    }
    func resumeLibrary() {
        if MusicAuthorization.currentStatus == .authorized, UserDefaults.standard.bool(forKey:"studioLibraryAccess") { Task { await useLibrary() } }
    }
    func useLibrary() async {
        guard !loadBusy else { return }
        let token = cloudToken
        loadBusy = true; cloudNote = nil
        defer { if token == cloudToken { loadBusy = false } }
        do {
            let tracks = try await AppleLists.libraryTracks()
            guard token == cloudToken else { return }
            UserDefaults.standard.set(true, forKey:"studioLibraryAccess")
            local = tracks
            libraryCount = tracks.count
            if tracks.isEmpty { cloudNote = "Aucun morceau accessible sur cet appareil." }
            reindex()
        } catch { if token == cloudToken { cloudNote = error.localizedDescription } }
    }
    func disconnect() {
        cloudToken = UUID()
        UserDefaults.standard.removeObject(forKey:"studioLibraryAccess")
        apple = []; local = []; libraryCount = 0
        cloudBusy = false; loadBusy = false; cloudNote = nil
        reindex()
    }
}
