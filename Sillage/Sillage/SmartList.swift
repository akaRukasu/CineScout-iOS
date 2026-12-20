import Foundation

struct MixTrack: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let artist: String
    var album: String = ""
    var cover: URL?
    var genre: String = ""
    var year: Int?
    var seconds: Int = 0
    var explicit: Bool?
    var albumArtist: String = ""
    var link: URL?
    var releaseKey: String { Record.identity(albumArtist.isEmpty ? artist : albumArtist, album) }
    var fingerprint: String { artist.key + "|" + title.key }
    var time: String { seconds > 0 ? String(format: "%d:%02d", seconds/60, seconds%60) : "—" }
    var appleURL: URL? {
        if let link, link.host == "music.apple.com" { return link }
        if Int64(id) != nil { return URL(string: "https://music.apple.com/song/" + id) }
        return nil
    }
    static func make(_ cut: Cut, on album: Record) -> MixTrack {
        MixTrack(id: cut.id, title: cut.trackName, artist: cut.artistName,
                 album: album.title, cover: album.art, genre: album.genre, year: album.year,
                 seconds: (cut.trackTimeMillis ?? 0) / 1000, explicit: cut.trackExplicitness.map { $0 == "explicit" },
                 albumArtist: album.artist, link: cut.trackViewUrl.flatMap(URL.init(string:)))
    }
    func allowed(by ban: ArtistBan) -> Bool { !ban.matches(artist) && !ban.matches(albumArtist) }
}

enum MixSource: String, Codable, CaseIterable {
    case all = "Tout le catalogue"
    case fresh = "Albums à découvrir"
    case heart = "Mes favoris notés 4 ou 5"
    case later = "Ma liste à écouter"
    case played = "Albums déjà écoutés"
    case device = "Ma bibliothèque Apple"
}
enum MixOrdering: String, Codable, CaseIterable {
    case affinity = "Affinités"
    case random = "Aléatoire"
    case new = "Plus récents"
    case classic = "Plus anciens"
}
enum MixPeriod: String, Codable, CaseIterable {
    case adaptive = "À chaque changement"
    case day = "Chaque jour"
    case week = "Chaque semaine"
    func bucket(_ date: Date) -> Int {
        let calendar = Calendar(identifier: .iso8601)
        switch self {
        case .adaptive: return 0
        case .day: return Int(calendar.startOfDay(for: date).timeIntervalSince1970 / 3600)
        case .week: return Int((calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date).timeIntervalSince1970 / 3600)
        }
    }
}

struct MixRule: Codable, Hashable {
    var artists = [String]()
    var includeNeighbors = true
    var genres = Set<String>()
    var moods = Set<String>()
    var scene: String?
    var start: Int?
    var end: Int?
    var source = MixSource.all
    var sort = MixOrdering.affinity
    var period = MixPeriod.day
    var count = 20
    var cap = 3
    var clean = false
    var minutes = 0
    var variation = 0
    var valid: Bool { (start ?? 0) <= (end ?? 3000) && count > 0 && cap > 0 }
    var summary: String {
        var labels = artists
        if !genres.isEmpty { labels.append(genres.sorted().joined(separator: ", ")) }
        if !moods.isEmpty { labels.append(moods.sorted().joined(separator: ", ")) }
        if let start { labels.append("Depuis \(start)") }
        if let end { labels.append("Avant fin \(end)") }
        if source != .all { labels.append(source.rawValue) }
        if clean { labels.append("Sans explicite") }
        if minutes > 0 { labels.append("\(minutes) min max") }
        if labels.isEmpty { labels.append(sort.rawValue) }
        return labels.joined(separator: " · ")
    }
}

struct StudioList: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var rule: MixRule?
    var tracks = [MixTrack]()
    var color = 0
    var linkedID: String?
    var pinned = false
    var updated = Date()
    var smart: Bool { rule != nil }
    var duration: Int { tracks.reduce(0) { $0 + $1.seconds } / 60 }
    var info: String { "\(tracks.count) titre\(tracks.count == 1 ? "" : "s")" + (duration > 0 ? " · \(duration) min" : "") }
    func copyAsManual() -> StudioList {
        StudioList(name: name + " · copie", tracks: tracks, color: color)
    }
    mutating func add(_ song: MixTrack) {
        guard !smart, !tracks.contains(where: { $0.id == song.id || $0.fingerprint == song.fingerprint }) else { return }
        tracks.append(song)
    }
}

struct MixLibrary {
    let tracks: [MixTrack]
    let albumTracks: [String:[Cut]]
    let genres: [String]
    static let bundled = MixLibrary(url: Bundle.main.url(forResource: "Titres", withExtension: "json"),
                                    records: Record.anthology + SceneGuide.all.flatMap(\.albums))
    init(url: URL?, records: [Record]) {
        let albums = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { first,_ in first })
        let cuts = url.flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode([Cut].self, from: $0) } ?? []
        albumTracks = Dictionary(grouping: cuts, by: { String($0.collectionId) })
        tracks = cuts.compactMap { cut in
            guard let album = albums[String(cut.collectionId)] else { return nil }
            return MixTrack.make(cut, on: album)
        }
        var unique = Set<String>()
        genres = tracks.map(\.genre).filter { unique.insert($0.genreKey).inserted }.sorted()
    }
}

// Normalise once per title, then reuse the index for the preview and each refresh.
struct IndexedSong {
    let track: MixTrack
    let artist: String
    let credit: String
    let genre: String
    let album: String
    let identity: String
    let query: String
    init(_ t: MixTrack) {
        track = t
        credit = t.artist.key
        artist = t.albumArtist.isEmpty ? credit : t.albumArtist.key
        genre = t.genre.genreKey
        album = t.releaseKey
        identity = t.fingerprint
        query = [credit,t.title.key,t.album.key,t.genre.key].joined(separator: " ")
    }
}

struct StudioIndex {
    static let core = MixLibrary.bundled.tracks.map(IndexedSong.init)
    var extra = [IndexedSong]()
    var library = Set<String>()
    var map: ListeningMap
    var ban = ArtistBan([])
    var favorite = Set<String>()
    var played = Set<String>()
    var pending = Set<String>()
    var negative = Set<String>()
    var ignored = Set<String>()
    var sourceGenres = [String:Set<String>]()
    var preferred = Set<String>()
    var ranked = [String:Double]()
    var matched = [String:Set<String>]()
    var blockedNames = Set<String>()

    private let baseline: [IndexedSong]
    init(map: ListeningMap, songs: [MixTrack]? = nil) {
        self.map = map
        baseline = songs?.map(IndexedSong.init) ?? Self.core
    }

    mutating func update(profile: PersonalTaste, picks: [Suggestion], hidden: Set<String>,
                         known: Set<String>, more: [MixTrack], local: [MixTrack], neighbors: [Record]) {
        extra = (more + local).map(IndexedSong.init)
        library = Set(local.map(\.id))
        ban = profile.ban
        favorite = Set(profile.journal.filter { ($0.stars ?? 0) >= 4 }.map(\.id))
        negative = Set(profile.journal.filter { ($0.stars ?? 3) < 3 }.map(\.id))
        pending = Set(profile.pending.map(\.key))
        played = profile.taste.keys.union(profile.journal.map(\.id)).union(known)
        ignored = hidden
        preferred = Set((profile.pins + profile.taste.favorites).map(\.key))
        ranked = Dictionary(picks.enumerated().map { ($0.element.album.key, 16 / (1 + Double($0.offset) / 10)) }, uniquingKeysWith: max)
        sourceGenres = [:]; matched = [:]; blockedNames = []
        var checked = Set<String>()
        for item in baseline + extra {
            sourceGenres[item.artist, default: []].insert(item.genre)
            if !ban.names.isEmpty {
                for name in [item.track.artist, item.track.albumArtist] where checked.insert(name).inserted && ban.matches(name) {
                    blockedNames.insert(name)
                }
            }
        }
        for item in neighbors {
            if let seed = item.relatedTo { matched[seed.key, default: []].insert(item.artist.key) }
        }
    }

    func find(_ text: String, maximum: Int = 50) -> [MixTrack] {
        let terms = text.key.split(separator: " ").map(String.init)
        guard maximum > 0 else { return [] }
        var used = Set<String>(), found = [MixTrack]()
        for song in baseline + extra {
            guard terms.allSatisfy({ song.query.contains($0) }), used.insert(song.track.id).inserted else { continue }
            found.append(song.track)
            if found.count == maximum { break }
        }
        return found
    }

    func available(_ song: IndexedSong) -> Bool {
        !ignored.contains(song.album) && !blockedNames.contains(song.track.artist) && !blockedNames.contains(song.track.albumArtist)
    }
    func mix(_ rule: MixRule, at date: Date = .now) -> [MixTrack] {
        guard rule.valid else { return [] }
        let seeds = Set(rule.artists.filter { !ban.matches($0) }.map(\.key))
        if !rule.artists.isEmpty && seeds.isEmpty { return [] }
        let direct = Set(seeds.flatMap { map.byArtist[$0] ?? [] })
        let nearby = Set(seeds.flatMap { map.nearby($0) })
        let associates = Set(seeds.flatMap { matched[$0] ?? [] })
        let styles = Set(seeds.flatMap { sourceGenres[$0] ?? [] })
        let genreKeys = Set(rule.genres.map(\.genreKey))
        let salt = UInt64(truncatingIfNeeded: rule.variation &+ rule.period.bucket(date))
        var groups = [String:[(Double, IndexedSong)]]()
        let input = baseline + extra
        for item in input where available(item) {
            let t = item.track
            let a = item.artist, key = item.album
            if rule.clean && t.explicit != false { continue }
            if let min = rule.start, (t.year ?? 0) < min { continue }
            if let max = rule.end, (t.year ?? 3000) > max { continue }
            if !genreKeys.isEmpty && !genreKeys.contains(item.genre) { continue }
            if let scene = rule.scene, map.byArtist[a]?.contains(scene) != true { continue }
            if !rule.moods.isEmpty && rule.moods.isDisjoint(with: map.tags[a] ?? []) { continue }
            switch rule.source {
            case .fresh: if played.contains(key) || pending.contains(key) { continue }
            case .heart: if !favorite.contains(key) { continue }
            case .later: if !pending.contains(key) { continue }
            case .played: if !played.contains(key) { continue }
            case .device: if !library.contains(t.id) { continue }
            case .all: if negative.contains(key) { continue }
            }
            var closeness = 0.0
            if !seeds.isEmpty {
                let circles = map.byArtist[a] ?? []
                if seeds.contains(a) || seeds.contains(item.credit) { closeness = 72 }
                else if !rule.includeNeighbors { continue }
                else if associates.contains(a) { closeness = 54 }
                else if !direct.isDisjoint(with: circles) { closeness = 45 }
                else if !nearby.isDisjoint(with: circles) { closeness = 22 }
                else if direct.isEmpty && styles.contains(item.genre) { closeness = 12 }
                else { continue }
            }
            let h = t.id.utf8.reduce(1469598103934665603 ^ salt) { ($0 ^ UInt64($1)) &* 1099511628211 }
            var score = Double((h ^ (h >> 24)) % 10000) / 1000
            switch rule.sort {
            case .affinity:
                score += closeness + (ranked[key] ?? 0) + (favorite.contains(key) ? 16 : 0) + (preferred.contains(a) ? 6 : 0)
            case .new: score += Double(t.year ?? 0) * 11
            case .classic: score -= Double(t.year ?? 3000) * 11
            case .random: break
            }
            groups[a, default: []].append((score,item))
        }
        var order = [(Double,IndexedSong)]()
        for value in groups.values {
            let sorted = value.sorted { $0.0 == $1.0 ? $0.1.track.id < $1.1.track.id : $0.0 > $1.0 }
            for (i,pair) in sorted.enumerated() {
                let cost = rule.sort == .affinity ? 18.0 : (rule.sort == .random ? 3.0 : 0)
                order.append((pair.0 - Double(i)*cost,pair.1))
            }
        }
        order.sort { $0.0 == $1.0 ? $0.1.track.id < $1.1.track.id : $0.0 > $1.0 }
        var seen = Set<String>(), ids = Set<String>()
        var seconds = 0, counts = [String:Int](), result = [MixTrack]()
        for (_,item) in order {
            let t = item.track
            guard !ids.contains(t.id), !seen.contains(item.identity), counts[item.artist,default: 0] < rule.cap else { continue }
            if rule.minutes > 0 && (t.seconds == 0 || seconds + t.seconds > rule.minutes * 60) { continue }
            ids.insert(t.id); seen.insert(item.identity)
            seconds += t.seconds; counts[item.artist,default: 0] += 1
            result.append(t)
            if result.count == rule.count { break }
        }
        return result
    }
}
