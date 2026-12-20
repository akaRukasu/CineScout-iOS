import Foundation

struct Article: Identifiable {
    let title: String
    let artist: String
    let review: Review
    var id: String { review.link.absoluteString }
    init?(title: String, link: String, kind: Review.Kind) {
        guard let url = URL(string: link), url.scheme == "https", url.host == "pitchfork.com",
              url.path.hasPrefix("/reviews/albums/"), !title.key.isEmpty else { return nil }
        let slug = url.lastPathComponent.key
        let clean = title.replacingOccurrences(of: "&", with: "").key
        guard slug.hasSuffix(" " + clean) else { return nil }
        let name = String(slug.dropLast(clean.count + 1))
        guard !name.isEmpty, Int(name) == nil else { return nil }
        self.title = title
        self.artist = name
        self.review = Review(link: url, kind: kind)
    }
    func matches(_ item: Record) -> Bool {
        guard item.artist.key == artist else { return false }
        let titleKey = title.key
        return item.title.key == titleKey || item.title.key == titleKey + " ep" ||
            (titleKey.hasSuffix(" ep") && item.title.key == String(titleKey.dropLast(3)))
    }
}

final class PressParser: NSObject, XMLParserDelegate {
    private var entries = [Article]()
    private var inItem = false
    private var content = ""
    private var headline = ""
    private var link = ""
    private let kind: Review.Kind
    init(_ kind: Review.Kind) { self.kind = kind }
    func parse(_ data: Data) -> [Article] {
        let xml = XMLParser(data: data)
        xml.shouldResolveExternalEntities = false
        xml.delegate = self
        guard xml.parse() else { return [] }
        return entries
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        if elementName == "item" { inItem = true; headline = ""; link = "" }
        content = ""
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { content += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { content += String(decoding: CDATABlock, as: UTF8.self) }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard inItem else { return }
        let value = content.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "title": headline = value
        case "link": link = value
        case "item":
            if let article = Article(title: headline, link: link, kind: kind) { entries.append(article) }
            inItem = false
        default: break
        }
    }
}

private struct ITunes: Decodable {
    let results: [Item]
    struct Item: Decodable {
        let collectionId: Int64
        let collectionName, artistName: String
        let artworkUrl100, releaseDate, collectionViewUrl, primaryGenreName: String?
        let trackCount: Int?
        var record: Record? {
            guard (trackCount ?? 2) > 1, !collectionName.key.hasSuffix(" single") else { return nil }
            return Record(id: String(collectionId), title: collectionName, artist: artistName,
                          genre: primaryGenreName ?? "Musique", year: releaseDate.flatMap { Int($0.prefix(4)) },
                          art: Catalog.cover(artworkUrl100), url: collectionViewUrl.flatMap(URL.init(string:)))
        }
    }
}
private struct Charts: Decodable {
    let feed: Feed
    struct Feed: Decodable { let results: [Entry] }
    struct Entry: Decodable {
        struct Genre: Decodable { let name: String }
        let id, artistName, name: String
        let artworkUrl100, releaseDate, url: String?
        let genres: [Genre]
        var album: Record {
            Record(id: id, title: name, artist: artistName,
                   genre: genres.first?.name ?? "Musique", year: releaseDate.flatMap { Int($0.prefix(4)) },
                   art: Catalog.cover(artworkUrl100), url: url.flatMap(URL.init(string:)))
        }
    }
}
private struct Artists: Decodable {
    struct Person: Decodable { let id: Int64; let name: String }
    let data: [Person]
}

enum CatalogIssue: LocalizedError {
    case offline, rate, empty, noTracks
    var errorDescription: String? {
        switch self {
        case .noTracks: return "Les pistes ne sont pas disponibles dans ce pays. Tu peux ouvrir directement cet album dans Musique."
        case .offline: return "Le catalogue est indisponible. Réessaie dans un instant."
        case .rate: return "Trop de recherches rapprochées. Réessaie dans une minute."
        case .empty: return "Aucun artiste correspondant. Vérifie le nom du groupe ou de l’artiste."
        }
    }
}

struct Cut: Codable, Identifiable, Hashable {
    let trackId: Int64
    let trackName: String
    let artistName: String
    let collectionId: Int64
    let trackNumber: Int?
    let discNumber: Int?
    let trackTimeMillis: Int?
    var trackViewUrl: String? = nil
    var trackExplicitness: String? = nil
    var primaryGenreName: String? = nil
    var id: String { String(trackId) }
    var duration: String {
        guard let ms = trackTimeMillis else { return "—" }
        return String(format: "%d:%02d", ms / 60000, ms / 1000 % 60)
    }
    var destination: URL {
        if let text = trackViewUrl, let url = URL(string: text), url.host == "music.apple.com" { return url }
        return URL(string: "https://music.apple.com/song/" + id)!
    }
}
struct TrackReply: Decodable {
    let results: [Row]
    struct Row: Decodable {
        let song: Cut?
        init(from decoder: Decoder) throws { song = try? Cut(from: decoder) }
    }
    func tracks(_ id: String) -> [Cut] {
        results.compactMap(\.song).filter { String($0.collectionId) == id }.sorted {
            (($0.discNumber ?? 1), ($0.trackNumber ?? 0)) < (($1.discNumber ?? 1), ($1.trackNumber ?? 0))
        }
    }
}

actor Catalog {
    static let shared = Catalog()
    private var cache = [String:[Record]]()
    private var calls = [Date]()
    private var songSearch = [String:[MixTrack]]()
    private var tracksCache = [String: [Cut]]()
    private func reserve() throws {
        calls.removeAll { Date().timeIntervalSince($0) > 60 }
        guard calls.count < 19 else { throw CatalogIssue.rate }
        calls.append(Date())
    }
    func tracks(_ album: Record, country: String) async throws -> [Cut] {
        if country.uppercased() == "FR", let offline = MixLibrary.bundled.albumTracks[album.id] { return offline }
        let key = country + "|" + album.id
        if let saved = tracksCache[key] { return saved }
        try reserve()
        let body = try await data("https://itunes.apple.com/lookup",
                                  ["id": album.id, "entity":"song", "country":country, "limit":"200"])
        let tracks = try JSONDecoder().decode(TrackReply.self, from: body).tracks(album.id)
        guard !tracks.isEmpty else { throw CatalogIssue.noTracks }
        tracksCache[key] = tracks
        return tracks
    }
    nonisolated static func cover(_ input: String?) -> URL? {
        guard let input else { return nil }
        return URL(string: input.replacingOccurrences(of: "100x100bb", with: "600x600bb"))
    }
    private func data(_ path: String, _ query: [String:String] = [:]) async throws -> Data {
        guard var parts = URLComponents(string: path) else { throw CatalogIssue.offline }
        if !query.isEmpty { parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard let url = parts.url else { throw CatalogIssue.offline }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.httpShouldHandleCookies = false
        let (body, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CatalogIssue.offline }
        if http.statusCode == 429 { throw CatalogIssue.rate }
        guard http.statusCode == 200 else { throw CatalogIssue.offline }
        return body
    }

    func songs(_ query: String, country: String) async throws -> [MixTrack] {
        let cacheKey = country + "|" + query.key
        if let result = songSearch[cacheKey] { return result }
        try reserve()
        let body = try await data("https://itunes.apple.com/search", ["entity":"song","media":"music","term":query,"limit":"60","country":country])
        struct Answer: Decodable {
            struct Row: Decodable {
                let trackId: Int64?
                let trackName, artistName, collectionName, artworkUrl100, primaryGenreName, releaseDate, trackViewUrl, trackExplicitness: String?
                let trackTimeMillis: Int?
            }
            let results: [Row]
        }
        let songs = try JSONDecoder().decode(Answer.self, from: body).results.compactMap { row -> MixTrack? in
            guard let id = row.trackId, let title = row.trackName, let artist = row.artistName else { return nil }
            return MixTrack(id: String(id), title: title, artist: artist, album: row.collectionName ?? "",
                            cover: Catalog.cover(row.artworkUrl100), genre: row.primaryGenreName ?? "",
                            year: row.releaseDate.flatMap { Int($0.prefix(4)) }, seconds: (row.trackTimeMillis ?? 0) / 1000,
                            explicit: row.trackExplicitness.map { $0 == "explicit" }, link: row.trackViewUrl.flatMap(URL.init(string:)))
        }
        songSearch[cacheKey] = songs
        return songs
    }
    func chart(country: String) async throws -> [Record] {
        let body = try await data("https://rss.marketingtools.apple.com/api/v2/" + country.lowercased() + "/music/most-played/100/albums.json")
        return try JSONDecoder().decode(Charts.self, from: body).feed.results.map(\.album)
    }
    func search(_ term: String, country: String) async throws -> [Record] {
        let key = country + "|" + term.key
        if let result = cache[key] { return result }
        try reserve()
        let body = try await data("https://itunes.apple.com/search",
                                  ["term":term, "entity":"album", "media":"music", "country":country, "limit":"30"])
        let albums = try JSONDecoder().decode(ITunes.self, from: body).results.compactMap(\.record)
        cache[key] = albums
        return albums
    }
    func headlines() async -> [Article] {
        let feeds: [(Review.Kind,String)] = [(.best,"reviews/best/albums/rss"), (.reissue,"reviews/best/reissues/rss"), (.review,"feed-album-reviews/rss")]
        var sources = [[Article]]()
        for (kind, path) in feeds {
            if Task.isCancelled { break }
            if let xml = try? await data("https://pitchfork.com/feed/" + path) {
                sources.append(PressParser(kind).parse(xml))
            }
        }
        var result = [Article]()
        var ids = Set<String>()
        for i in 0..<15 {
            for source in sources where i < source.count {
                if ids.insert(source[i].id).inserted { result.append(source[i]) }
            }
        }
        return result
    }
    func match(_ article: Article, country: String) async -> Record? {
        let term = article.artist + " " + article.title
        guard let candidates = try? await search(term, country: country) else { return nil }
        let matches = candidates.filter { article.matches($0) }
        guard var item = matches.first, Set(matches.map(\.id)).count == 1 else { return nil }
        item.review = article.review
        return item
    }
    func related(_ artist: String, country: String) async throws -> [Record] {
        let response = try await data("https://api.deezer.com/search/artist", ["q":artist, "limit":"5"])
        let artists = try JSONDecoder().decode(Artists.self, from: response)
        guard let match = artists.data.first(where: { $0.name.key == artist.key }) else { throw CatalogIssue.empty }
        let body = try await data("https://api.deezer.com/artist/\(match.id)/related", ["limit":"8"])
        let related = try JSONDecoder().decode(Artists.self, from: body).data
        var results = [Record]()
        for candidate in related where candidate.name.key != artist.key {
            try Task.checkCancellation()
            do {
                let found = try await search(candidate.name, country: country)
                for var album in found.filter({ $0.artist.key == candidate.name.key }).prefix(3) {
                    album.relatedTo = artist
                    results.append(album)
                }
            } catch {
                if results.isEmpty { throw error }
                break
            }
            if Set(results.map(\.artist)).count >= 5 { break }
        }
        guard !results.isEmpty else { throw CatalogIssue.empty }
        return results
    }
}
