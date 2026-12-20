import Foundation

struct ListeningEntry: Codable, Identifiable {
    let album: Record
    var date: Date
    var stars: Int?
    var note: String
    var id: String { album.key }
}

struct SceneGuide: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let copy: String
    let moods: [String]
    let artists: [String]
    let links: [String]
    let albums: [Record]
    var artistSet: Set<String> { Set(artists.map(\.key)) }
    static func read(_ url: URL?) -> [SceneGuide] {
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([SceneGuide].self, from: data)) ?? []
    }
    static let all = read(Bundle.main.url(forResource: "Scenes", withExtension: "json"))
}

struct ArtistBan {
    let names: Set<String>
    init(_ list: [String]) { names = Set(list.map(\.key).filter { !$0.isEmpty }) }
    func matches(_ name: String) -> Bool {
        guard !names.isEmpty else { return false }
        let key = name.key
        if names.contains(key) { return true }
        let split = name.replacingOccurrences(of: #"(?i)\s+(?:feat\.?|ft\.?|featuring|with|x|&|and|vs\.?)\s+|\s*[,;/]\s*"#,
                                              with: "|", options: .regularExpression)
        let credits = split.split(separator: "|").map { String($0).key }
        guard credits.count > 1 else { return false }
        // A credited group can itself include commas or an ampersand.
        for start in credits.indices {
            for end in start..<credits.count where names.contains(credits[start...end].joined(separator: " ")) {
                return true
            }
        }
        return false
    }
}

enum Distance: String, Codable, CaseIterable {
    case close = "Proche"
    case blend = "Équilibré"
    case wide = "Aventure"
    var help: String {
        switch self {
        case .close: return "Privilégie tes artistes de référence et les disques proches de tes coups de cœur."
        case .blend: return "Alterne tes affinités et les scènes musicales voisines."
        case .wide: return "Favorise de nouveaux artistes et les univers que tu explores moins."
        }
    }
}

struct ListeningFilter: Codable, Equatable {
    var distance = Distance.blend
    var genres = Set<String>()
    var moods = Set<String>()
    var newArtists = false
    var from: Int?
    var to: Int?
    var reviewed = false
    var active: Bool { self != ListeningFilter() }
    func accepts(_ record: Record, familiar: Bool, tags: Set<String>) -> Bool {
        if newArtists && familiar { return false }
        if reviewed && record.review == nil { return false }
        if !genres.isEmpty && !genres.contains(record.genre.genreKey) { return false }
        if !moods.isEmpty && moods.isDisjoint(with: tags) { return false }
        if let from, (record.year ?? Int.min) < from { return false }
        if let to, (record.year ?? Int.max) > to { return false }
        return true
    }
}

struct ListeningMap {
    var scenes = [String: SceneGuide]()
    var byArtist = [String: Set<String>]()
    var tags = [String: Set<String>]()
    init(_ guides: [SceneGuide]) {
        for scene in guides {
            scenes[scene.id] = scene
            for key in scene.artistSet {
                byArtist[key, default: []].insert(scene.id)
                tags[key, default: []].formUnion(scene.moods)
            }
        }
    }
    func nearby(_ key: String) -> Set<String> {
        Set((byArtist[key] ?? []).flatMap { scenes[$0]?.links ?? [] })
    }
    func related(_ artist: String, records: [Record]) -> [Record] {
        let key = artist.key
        let direct = byArtist[key] ?? []
        guard !direct.isEmpty else { return [] }
        let neighbor = nearby(key)
        var same = [Record](), bridges = [Record]()
        for var record in records where record.artist.key != key {
            let artistScenes = byArtist[record.artist.key] ?? []
            if !direct.isDisjoint(with: artistScenes) {
                record.relatedTo = artist
                same.append(record)
            } else if !neighbor.isDisjoint(with: artistScenes) {
                bridges.append(record)
            }
        }
        return same + bridges
    }
}

struct PersonalTaste {
    var taste = Taste()
    var filter = ListeningFilter()
    var ban = ArtistBan([])
    var excluded = Set<String>()
    var recent = Set<String>()
    var pins = [String]()
    var journal = [ListeningEntry]()
    var pending = [Record]()
    var seed = 0

    func canRecommend(_ album: Record) -> Bool {
        !ban.matches(album.artist) && !excluded.contains(album.key) && !taste.contains(album) && !journal.contains { $0.id == album.key } && !pending.contains { $0.key == album.key }
    }
}

struct Signals {
    var artist = [String:Double]()
    var genre = [String:Double]()
    var scene = [String:Double]()
    var bridge = [String:Double]()
    var source = [String:(Double, String)]()
    var known = Set<String>()
    var preferred = Set<String>()

    init(_ profile: PersonalTaste, map: ListeningMap) {
        let taste = profile.taste
        let maxGenre = max(1, taste.genres.values.max() ?? 1)
        for (name, value) in taste.genres { genre[name] = sqrt(value / maxGenre) * 15 }
        known = Set(taste.artists.keys)
        let peak = max(1, taste.artists.values.max() ?? 1)
        for name in taste.favorites where !profile.ban.matches(name) {
            let weight = 7 + sqrt((taste.artists[name.key] ?? 0) / peak) * 16
            add(name, value: weight, map: map)
        }
        for item in profile.pending where !profile.ban.matches(item.artist) {
            known.insert(item.artist.key)
            genre[item.genre.genreKey, default: 0] += 2
            add(item.artist, value: 7, map: map)
        }
        for entry in profile.journal where !profile.ban.matches(entry.album.artist) {
            let item = entry.album
            known.insert(item.artist.key)
            guard let rating = entry.stars else { continue }
            let weight = Double(rating - 3)
            genre[item.genre.genreKey, default: 0] += weight * 3
            add(item.artist, value: weight * 13, map: map)
        }
        for pin in profile.pins where !profile.ban.matches(pin) {
            known.insert(pin.key)
            preferred.insert(pin.key)
            add(pin, value: 34, map: map)
        }
    }

    private mutating func add(_ name: String, value: Double, map: ListeningMap) {
        let key = name.key
        artist[key, default: 0] += value
        for sceneID in map.byArtist[key] ?? [] {
            scene[sceneID, default: 0] += value
            if value > (source[sceneID]?.0 ?? 0) { source[sceneID] = (value, name) }
        }
        for link in map.nearby(key) { bridge[link, default: 0] += value * 0.42 }
    }
}

enum MixtapeEngine {
    // Limit the influence of large collections while keeping negative feedback meaningful.
    static func damp(_ x: Double, _ scale: Double) -> Double { scale * tanh(x / scale) }

    static func rank(_ records: [Record], profile: PersonalTaste, map: ListeningMap,
                     limit: Int = 75, uniqueArtists: Bool = true) -> [Suggestion] {
        let signals = Signals(profile, map: map)
        let distance = profile.filter.distance
        let proximity = distance == .close ? 1.45 : (distance == .wide ? 0.45 : 1)
        var pool = [(Suggestion, String, String, Int, String)]()
        for album in records where profile.canRecommend(album) {
            let artist = album.artist.key
            let genre = album.genre.genreKey
            let familiar = signals.known.contains(artist)
            guard profile.filter.accepts(album, familiar: familiar, tags: map.tags[artist] ?? []) else { continue }
            let ids = (map.byArtist[artist] ?? []).sorted()
            let best = ids.max { (signals.scene[$0] ?? 0) < (signals.scene[$1] ?? 0) } ?? ""
            let own = signals.artist[artist] ?? 0
            let scene = (signals.scene[best] ?? 0) - (best.isEmpty ? 0 : own)
            let bridge = signals.bridge[best] ?? 0
            let direct = signals.genre[genre] ?? 0
            let relative = album.relatedTo.flatMap { profile.ban.matches($0) ? nil : $0 }
            let random = (String(profile.seed) + album.id).utf8.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) }
            let mix = (random ^ (random >> 17)) &* 11400714819323198485
            var value = Double(mix % 1000) / 1000 * (distance == .wide ? 24 : 12)
            var why = [String]()
            if let relative {
                value += 30 * proximity
                why.append("Dans le sillage de " + relative)
            }
            if album.personal == true {
                value += 26
                why.append("Recommandé par ton compte Apple Music")
            }
            if own != 0 {
                value += damp(own, 28) * (own < 0 ? 1.5 : proximity)
                if own > 0 { why.append(signals.preferred.contains(artist) ? "Un de tes artistes repères" : "Tu écoutes déjà " + album.artist) }
            }
            if scene != 0 {
                value += damp(scene, 32) * proximity
                if scene > 0, let anchor = signals.source[best]?.1, anchor.key != artist,
                   anchor.key != relative?.key, let guide = map.scenes[best] {
                    why.append(guide.title + " · comme " + anchor)
                }
            }
            if bridge > 0 {
                value += damp(bridge, 18) * (distance == .close ? 0.42 : 1.1)
                if scene <= 0, let title = map.scenes[best]?.title { why.append("Univers voisin · " + title) }
            }
            if direct != 0 {
                value += damp(direct, 20) * proximity
                if direct > 0 { why.append(album.genre + " dans tes goûts") }
            }
            if let review = album.review {
                value += review.weight
                why.append("Pitchfork · " + review.label)
            }
            if !familiar { value += distance == .wide ? 22 : (distance == .blend ? 9 : 2) }
            if distance == .wide && direct <= 0 && scene <= 0 { value += 10 }
            if profile.recent.contains(album.key) { value -= 300 }
            if why.isEmpty {
                if let guide = map.scenes[best] { why.append(guide.title + " · " + guide.moods.joined(separator: " et ").lowercased()) }
                else { why.append("À explorer · " + album.genre) }
            }
            if !familiar && !signals.known.isEmpty { why.append("Artiste absent de tes écoutes connues") }
            let suggestion = Suggestion(album: album, reason: why[0], rank: value, reasons: why)
            pool.append((suggestion, artist, genre, (album.year ?? 0) / 10, best))
        }
        var result = [Suggestion]()
        var artists = Set<String>()
        var genreCount = [String:Int](), sceneCount = [String:Int](), decadeCount = [Int:Int]()
        while result.count < limit && !pool.isEmpty {
            var top = -Double.infinity, best: Int?
            for (i, element) in pool.enumerated() {
                let (choice, artist, genre, decade, scene) = element
                if uniqueArtists && artists.contains(artist) { continue }
                let diversity = Double(genreCount[genre, default: 0]) * 3 + Double(decadeCount[decade, default: 0]) * 1.8
                let repeatScene = scene.isEmpty ? 0 : Double(sceneCount[scene, default: 0]) * 6
                let value = choice.rank - (diversity + repeatScene) * (distance == .wide ? 1.35 : 0.85)
                if value > top { top = value; best = i }
            }
            guard let best else { break }
            let (choice, artist, genre, decade, scene) = pool.remove(at: best)
            result.append(choice)
            artists.insert(artist)
            genreCount[genre, default: 0] += 1
            sceneCount[scene, default: 0] += 1
            decadeCount[decade, default: 0] += 1
        }
        return result
    }
}
