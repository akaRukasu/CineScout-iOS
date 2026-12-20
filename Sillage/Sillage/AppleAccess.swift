import Foundation
import MusicKit
import MediaPlayer

enum LinkState: String {
    case guest = "Sans connexion"
    case blocked = "Accès refusé"
    case device = "Bibliothèque de l’iPhone"
    case account = "Apple Music"
}
struct Snapshot {
    var taste = Taste()
    var albums = [Record]()
    var state = LinkState.guest
    var country = "FR"
    var personalCount = 0
    var recentCount = 0
    var tracks = 0
}

enum AppleIssue: LocalizedError {
    case denied, missing, unconfirmed
    var errorDescription: String? {
        switch self {
        case .denied: return "Autorise l’accès à Apple Music dans les réglages de l’iPhone."
        case .missing: return "Cet album n’est pas disponible dans ton catalogue."
        case .unconfirmed: return "Apple Music n’a pas confirmé l’ajout. Vérifie ta bibliothèque dans Musique."
        }
    }
}

enum AppleAccess {
    static func record(_ album: Album) -> Record {
        Record(id: album.id.rawValue, title: album.title, artist: album.artistName,
               genre: album.genreNames.first ?? "Musique",
               year: album.releaseDate.map { Calendar(identifier: .gregorian).component(.year, from: $0) },
               art: album.artwork?.url(width: 600, height: 600), url: album.url)
    }

    private static func localTaste() async -> Taste {
        await Task.detached(priority: .userInitiated) {
            var profile = Taste()
            guard MPMediaLibrary.authorizationStatus() == .authorized else { return profile }
            let songs = MPMediaQuery.songs().items ?? []
            for song in songs {
                let elapsed = song.lastPlayedDate.map { max(0, -$0.timeIntervalSinceNow / 86400) }
                let frequency = log2(1 + Double(max(0, song.playCount)))
                let recency = elapsed.map { 5 * exp(-$0 / 60) } ?? 0
                let artist = song.albumArtist ?? song.artist ?? ""
                profile.listen(artist: artist, title: song.albumTitle ?? "", genre: song.genre ?? "",
                               weight: 0.25 + frequency + recency)
                if let name = song.artist, let title = song.albumTitle, name.key != artist.key {
                    profile.keys.insert(Record.identity(name, title))
                }
            }
            return profile
        }.value
    }

    static func sync() async -> Snapshot {
        var result = Snapshot()
        let status = await MusicAuthorization.request()
        guard status == .authorized else { result.state = .blocked; return result }
        result.taste = await localTaste()
        result.tracks = result.taste.count
        result.state = .device
        guard !Task.isCancelled else { return result }
        if let country = try? await MusicDataRequest.currentCountryCode, country.count == 2 {
            result.country = country.uppercased()
        }
        var request = MusicRecentlyPlayedRequest<Song>()
        request.limit = 30
        if let recent = try? await request.response() {
            result.state = .account
            for song in recent.items {
                result.taste.listen(artist: song.artistName, title: song.albumTitle ?? "",
                                    genre: song.genreNames.first ?? "", weight: 12)
                result.recentCount += 1
            }
        }
        guard !Task.isCancelled else { return result }
        if let response = try? await MusicPersonalRecommendationsRequest().response() {
            result.state = .account
            for recommendation in response.recommendations {
                for album in recommendation.albums where album.isSingle != true {
                    var item = record(album)
                    item.personal = true
                    result.albums.append(item)
                }
            }
        }
        result.personalCount = result.albums.count
        if result.state == .account {
            for name in result.taste.favorites.prefix(2) {
                guard !Task.isCancelled else { return result }
                if let records = try? await neighbors(name, maxArtists: 4) {
                    result.albums.append(contentsOf: records)
                }
            }
        }
        return result
    }

    static func neighbors(_ name: String, maxArtists: Int = 7) async throws -> [Record] {
        let request = MusicCatalogSearchRequest(term: name, types: [Artist.self])
        let matches = try await request.response()
        guard let artist = matches.artists.first(where: { $0.name.key == name.key }) else { throw CatalogIssue.empty }
        let source = try await artist.with([.similarArtists])
        guard let neighbors = source.similarArtists else { throw CatalogIssue.empty }
        var items = [Record]()
        for neighbor in neighbors.prefix(maxArtists) where neighbor.name.key != name.key {
            try Task.checkCancellation()
            guard let detailed = try? await neighbor.with([.albums]), let albums = detailed.albums else { continue }
            for album in albums.filter({ $0.isSingle != true }).prefix(3) {
                var choice = record(album)
                choice.relatedTo = artist.name
                items.append(choice)
            }
        }
        guard !items.isEmpty else { throw CatalogIssue.empty }
        return items
    }

    static func add(_ album: Record) async throws {
        guard await MusicAuthorization.request() == .authorized else { throw AppleIssue.denied }
        let request = MusicCatalogResourceRequest<Album>(matching: \.id, equalTo: MusicItemID(album.id))
        if let catalog = try? await request.response() {
            guard let item = catalog.items.first, item.id.rawValue == album.id else { throw AppleIssue.missing }
            try await MusicLibrary.shared.add(item)
        } else {
            // A second write is never attempted if the first write returns an error.
            let added = try await MPMediaLibrary.default().addItem(withProductID: album.id)
            guard !added.isEmpty else { throw AppleIssue.unconfirmed }
        }
    }
}
