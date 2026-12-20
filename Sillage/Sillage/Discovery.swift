import Foundation

extension String {
    var key: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                locale: Locale(identifier: "fr_FR"))
            .lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
    var albumKey: String {
        let base = replacingOccurrences(of: #"(?i)\s*[\[(](?:[^\])]*\b(?:deluxe|expanded|remaster(?:ed)?|anniversary|bonus|legacy|edition|édition|explicit|special|super deluxe)\b[^\])]*)[\])]\s*$"#,
                                      with: "", options: .regularExpression)
        let reduced = base.replacingOccurrences(of: #"(?i)\s+-\s+(?:deluxe|expanded|remaster(?:ed)?|bonus tracks|anniversary).*"#, with: "", options: .regularExpression).key
        return reduced.isEmpty ? key : reduced
    }
    var genreKey: String {
        switch key {
        case "electronic", "electronique", "electronica", "dance": return "electro"
        case "rap", "hip hop", "hip hop rap", "hiphop rap", "french hip hop", "rap francais": return "rap"
        case "alternative", "alternative rock", "indie rock", "rock alternatif": return "alternative"
        case "r b soul", "r b", "soul", "rnb": return "soul"
        case "classical", "classique": return "classique"
        default: return key
        }
    }
}

struct Review: Codable, Hashable {
    enum Kind: String, Codable {
        case archive, best, reissue, review
        var title: String {
            switch self {
            case .archive: return "Les archives"
            case .best: return "Best New Music"
            case .reissue: return "Réédition distinguée"
            case .review: return "Chronique"
            }
        }
    }
    let link: URL
    let kind: Kind
    var score: Double? = nil
    var readerScore: Double? = nil
    var readers: Int? = nil
    var readerLabel: String? {
        guard let readerScore, let readers, readers > 0 else { return nil }
        let value = String(format: "%.1f", readerScore).replacingOccurrences(of: ".", with: ",")
        return "Lecteurs  ·  \(value)/10  ·  \(readers) avis"
    }
    var label: String {
        if let score { return String(format: "%.1f", score).replacingOccurrences(of: ".", with: ",") + "/10" }
        return kind.title
    }
    var weight: Double {
        if let score {
            let count = Double(max(0, readers ?? 0))
            let confidence = count / (count + 25)
            let blended = score + ((readerScore ?? score) - score) * 0.35 * confidence
            return max(-12, (blended - 7) * 8)
        }
        switch kind {
        case .best: return 19
        case .reissue: return 15
        default: return 0
        }
    }
}

struct Record: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let genre: String
    let year: Int?
    let art: URL?
    let url: URL?
    var note: String?
    var review: Review?
    var relatedTo: String?
    var personal: Bool?
    var key: String { Self.identity(artist, title) }
    static func identity(_ artist: String, _ album: String) -> String {
        artist.key + "|" + album.albumKey
    }
    var destination: URL {
        if let url, url.scheme == "https", url.host == "music.apple.com" { return url }
        return URL(string: "https://music.apple.com/album/" + id) ?? URL(string: "https://music.apple.com/")!
    }
    static func read(_ url: URL?) -> [Record] {
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Record].self, from: data)) ?? []
    }
    static var anthology: [Record] { read(Bundle.main.url(forResource: "Anthologie", withExtension: "json")) }
}

struct Taste {
    var keys = Set<String>()
    var ids = Set<String>()
    var artists = [String: Double]()
    var names = [String: String]()
    var genres = [String: Double]()
    var count = 0
    var favorites: [String] {
        artists.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(24).compactMap { names[$0.key] }
    }
    mutating func listen(artist: String, title: String, genre: String, weight: Double, id: String? = nil) {
        if let id, !id.isEmpty, id != "0" { ids.insert(id) }
        if !artist.key.isEmpty, !title.albumKey.isEmpty { keys.insert(Record.identity(artist, title)) }
        guard !artist.key.isEmpty else { return }
        count += 1
        names[artist.key] = artist
        artists[artist.key, default: 0] += weight
        if !genre.genreKey.isEmpty { genres[genre.genreKey, default: 0] += weight }
    }
    func contains(_ album: Record) -> Bool { keys.contains(album.key) || ids.contains(album.id) }
}

struct Suggestion: Identifiable {
    var album: Record
    let reason: String
    let rank: Double
    var id: String { album.id }
}

enum Discovery {
    // Associations éditoriales locales. Aucun nom issu de la bibliothèque ne quitte l’app.
    private static let circles = [
        ["Tame Impala", "Beach House", "MGMT", "Melody’s Echo Chamber", "Pond", "Unknown Mortal Orchestra", "Mac DeMarco"],
        ["Portishead", "The xx", "Massive Attack", "Tricky", "Morcheeba", "Hooverphonic", "London Grammar"],
        ["Radiohead", "Björk", "Portishead", "Thom Yorke", "The Smile", "James Blake", "Sigur Rós", "Archive"],
        ["Kendrick Lamar", "Frank Ocean", "Tyler, The Creator", "Vince Staples", "Earl Sweatshirt", "Childish Gambino", "J. Cole"],
        ["FKA twigs", "Björk", "Arca", "SOPHIE", "Sevdaliza", "Caroline Polachek", "Rosalía", "Kelela"],
        ["SZA", "Frank Ocean", "FKA twigs", "Solange", "The Weeknd", "Jorja Smith", "Kali Uchis", "Daniel Caesar"],
        ["Daft Punk", "Tame Impala", "Justice", "Air", "Parcels", "Breakbot", "Phoenix", "L’Impératrice", "Kavinsky"],
        ["Four Tet", "The xx", "Jamie xx", "Caribou", "Floating Points", "Bonobo", "Bicep", "Burial"],
        ["Beach House", "The xx", "Slowdive", "Cocteau Twins", "Cigarettes After Sex", "Mazzy Star", "Men I Trust"],
        ["Four Tet", "Björk", "Aphex Twin", "Jon Hopkins", "Boards of Canada", "Autechre", "Nicolas Jaar"]
    ].map { Set($0.map(\.key)) }

    static func editorial(from artist: String, records: [Record]) -> [Record] {
        let key = artist.key
        let matches = circles.filter { $0.contains(key) }.reduce(into: Set<String>()) { $0.formUnion($1) }
        return records.compactMap { album in
            guard album.artist.key != key, matches.contains(album.artist.key) else { return nil }
            var choice = album
            choice.relatedTo = artist
            return choice
        }
    }

    static func merge(_ items: [Record]) -> [Record] {
        var unique = [Record]()
        var indexes = [String:Int]()
        var ids = [String:Int]()
        for item in items where !item.artist.key.isEmpty && !item.title.key.isEmpty {
            if let i = ids[item.id] ?? indexes[item.key] {
                var old = unique[i]
                if old.review == nil || (item.review?.weight ?? -100) > (old.review?.weight ?? -100) {
                    old.review = item.review
                }
                old.note = old.note ?? item.note
                old.relatedTo = old.relatedTo ?? item.relatedTo
                if item.personal == true { old.personal = true }
                unique[i] = old
                indexes[item.key] = i
                ids[item.id] = i
            } else {
                indexes[item.key] = unique.count
                ids[item.id] = unique.count
                unique.append(item)
            }
        }
        return unique
    }

    static func rank(_ items: [Record], taste: Taste, excluded: Set<String>,
                     recent: Set<String>, freshArtists: Bool, genres: Set<String>,
                     seed: Int, limit: Int = 40) -> [Suggestion] {
        let maxGenre = max(1, taste.genres.values.max() ?? 1)
        var pool = [Suggestion]()
        for a in merge(items) {
            let artist = a.artist.key
            guard !excluded.contains(a.key), !taste.contains(a),
                  !freshArtists || taste.artists[artist] == nil,
                  genres.isEmpty || genres.contains(a.genre.genreKey) else { continue }
            let affinity = (taste.genres[a.genre.genreKey] ?? 0) / maxGenre
            let familiar = taste.artists[artist] != nil
            let hash = (a.key + String(seed)).utf8.reduce(UInt64(5381)) { ($0 &* 33) ^ UInt64($1) }
            let mix = (hash ^ (hash >> 23)) &* 11400714819323198485
            var value = Double(mix % 1600) / 100 + sqrt(affinity) * 21
            value += a.review?.weight ?? 0
            value += a.personal == true ? 33 : 0
            value += a.relatedTo != nil ? 37 : 0
            value += familiar ? 3 : 7
            if recent.contains(a.key) { value -= 95 }
            let reason: String
            if let source = a.relatedTo { reason = "Dans le sillage de " + source }
            else if a.personal == true { reason = "Suggéré par ton compte Apple Music" }
            else if affinity > 0 { reason = a.genre + " dans tes écoutes" }
            else if let review = a.review { reason = "Pitchfork  ·  " + review.label }
            else if familiar { reason = "Un autre disque de " + a.artist }
            else { reason = "Dans les classements Apple Music" }
            pool.append(Suggestion(album: a, reason: reason, rank: value))
        }
        var result = [Suggestion]()
        var artists = Set<String>()
        var genreCounts = [String:Int]()
        func adjusted(_ item: Suggestion) -> Double {
            item.rank - Double(genreCounts[item.album.genre.genreKey, default: 0]) * 5
        }
        while result.count < limit, let i = pool.indices.max(by: { adjusted(pool[$0]) < adjusted(pool[$1]) }) {
            let choice = pool.remove(at: i)
            guard artists.insert(choice.album.artist.key).inserted else { continue }
            result.append(choice)
            genreCounts[choice.album.genre.genreKey, default: 0] += 1
        }
        return result
    }
}
