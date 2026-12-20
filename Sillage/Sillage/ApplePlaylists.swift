import Foundation
import MusicKit

enum StudioError: LocalizedError {
    case lost, unavailable, incomplete, duplicate, denied, noSongs, changed
    var errorDescription: String? {
        switch self {
        case .lost: return "Cette playlist est introuvable. Actualise ta bibliothèque ou exporte une nouvelle copie."
        case .unavailable: return "Vérifie ton accès Apple Music, ton abonnement et la signature MusicKit de l’app."
        case .incomplete: return "Un ou plusieurs titres ne sont plus disponibles. L’opération a été annulée."
        case .duplicate: return "Ce titre figure déjà dans cette playlist."
        case .denied: return "L’accès à Musique est désactivé pour Sillage."
        case .noSongs: return "Ajoute au moins un morceau avant de continuer."
        case .changed: return "Cette playlist a changé dans Apple Music. Rouvre-la avant de confirmer."
        }
    }
}

struct AppleShelf: Identifiable {
    let item: Playlist
    var id: String { item.id.rawValue }
    var name: String { item.name }
    var art: URL? { item.artwork?.url(width: 440, height: 440) }
    var library: Bool
}

@MainActor
enum AppleLists {
    static func access() async throws {
        guard await MusicAuthorization.request() == .authorized else { throw StudioError.denied }
    }

    static func allLists() async throws -> [AppleShelf] {
        try await access()
        var request = MusicLibraryRequest<Playlist>()
        request.limit = 100
        var rows = [AppleShelf]()
        var ids = Set<String>()
        while true {
            try Task.checkCancellation()
            let batch = try await request.response().items
            let count = rows.count
            for item in batch where ids.insert(item.id.rawValue).inserted {
                rows.append(AppleShelf(item: item, library: true))
            }
            if batch.isEmpty || rows.count == count || batch.count < request.limit { break }
            request.offset += batch.count
        }
        return rows.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func catalog(_ term: String) async throws -> [AppleShelf] {
        try await access()
        var request = MusicCatalogSearchRequest(term: term, types: [Playlist.self])
        request.limit = 20
        return try await request.response().playlists.map { AppleShelf(item: $0, library: false) }
    }

    static func fetch(_ id: String) async throws -> Playlist {
        try await access()
        var request = MusicLibraryRequest<Playlist>()
        request.filter(matching: \.id, equalTo: MusicItemID(id))
        guard let item = try await request.response().items.first else { throw StudioError.lost }
        return item
    }

    static func from(_ song: Song) -> MixTrack {
        MixTrack(id: song.id.rawValue, title: song.title, artist: song.artistName, album: song.albumTitle ?? "",
                 cover: song.artwork?.url(width: 360, height: 360), genre: song.genreNames.first ?? "",
                 year: song.releaseDate.map { Calendar.current.component(.year, from: $0) },
                 seconds: Int(song.duration ?? 0), explicit: song.contentRating.map { $0 == .explicit }, link: song.url)
    }

    static func libraryTracks() async throws -> [MixTrack] {
        try await access()
        var request = MusicLibraryRequest<Song>()
        request.limit = 250
        var tracks = [MixTrack]()
        var seen = Set<String>()
        while true {
            try Task.checkCancellation()
            let batch = try await request.response().items
            let count = tracks.count
            tracks.append(contentsOf: batch.filter { seen.insert($0.id.rawValue).inserted }.map(from))
            if tracks.count == count || batch.count < request.limit { break }
            request.offset += batch.count
        }
        return tracks
    }

    static func contents(_ list: AppleShelf) async throws -> (tracks: [MixTrack], skipped: Int) {
        let item = try await list.item.with([.tracks])
        var next = item.tracks
        var tracks = [MixTrack]()
        var skipped = 0
        while let batch = next {
            try Task.checkCancellation()
            for item in batch {
                switch item {
                case .song(let song): tracks.append(from(song))
                default: skipped += 1
                }
            }
            if !batch.hasNextBatch { break }
            next = try await batch.nextBatch()
        }
        return (tracks, skipped)
    }

    static func resolve(_ tracks: [MixTrack]) async throws -> [Song] {
        guard !tracks.isEmpty else { throw StudioError.noSongs }
        try await access()
        var resolved = [String:Song]()
        for library in [false, true] {
            let ids = tracks.map(\.id).filter { (Int64($0) == nil) == library }
            for start in stride(from: 0, to: ids.count, by: 50) {
                try Task.checkCancellation()
                let keys = ids[start..<min(start + 50,ids.count)].map { MusicItemID($0) }
                if library {
                    var request = MusicLibraryRequest<Song>()
                    request.filter(matching: \.id, memberOf: keys)
                    request.limit = 50
                    for song in try await request.response().items { resolved[song.id.rawValue] = song }
                } else {
                    let request = MusicCatalogResourceRequest<Song>(matching: \.id, memberOf: keys)
                    for song in try await request.response().items { resolved[song.id.rawValue] = song }
                }
            }
        }
        let songs = tracks.compactMap { resolved[$0.id] }
        guard songs.count == tracks.count else { throw StudioError.incomplete }
        return songs
    }

    static func play(_ tracks: [MixTrack]) async throws {
        let songs = try await resolve(tracks)
        guard try await MusicSubscription.current.canPlayCatalogContent else { throw StudioError.unavailable }
        let player = ApplicationMusicPlayer.shared
        player.queue = ApplicationMusicPlayer.Queue(for: songs)
        try await player.play()
    }

    static func save(_ list: StudioList, replacing current: Playlist?) async throws -> String {
        let songs = try await resolve(list.tracks)
        try Task.checkCancellation()
        if let current {
            guard list.linkedID == current.id.rawValue else { throw StudioError.lost }
            let latest = try await fetch(current.id.rawValue)
            guard latest.lastModifiedDate == current.lastModifiedDate, latest.name == current.name else { throw StudioError.changed }
            let saved = try await MusicLibrary.shared.edit(latest, name: list.name, items: songs)
            return saved.id.rawValue
        }
        let result = try await MusicLibrary.shared.createPlaylist(name: list.name, description: "Créée avec Sillage", items: songs)
        return result.id.rawValue
    }

    static func append(_ track: MixTrack, to list: AppleShelf) async throws {
        guard list.library, let song = try await resolve([track]).first else { throw StudioError.noSongs }
        let refreshed = try await fetch(list.id)
        let before = try await contents(AppleShelf(item: refreshed, library: true))
        guard !before.tracks.contains(where: { $0.id == track.id || $0.fingerprint == track.fingerprint }) else { throw StudioError.duplicate }
        try Task.checkCancellation()
        try await MusicLibrary.shared.add(song, to: refreshed)
    }
}
