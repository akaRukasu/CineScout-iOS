import Foundation

enum DiscoverySource: Int, CaseIterable {
    case movies, series, cinema, streamingMovies, streamingShows, anime, gems, older, related

    func endpoint(page: Int, seed: TMItem?, now: Date) -> URLComponents? {
        switch self {
        case .cinema: return TMDbCatalog.cinema(page: page, now: now)
        case .streamingMovies, .streamingShows:
            return TMDbCatalog.streaming(self == .streamingMovies ? .movie : .tv, provider: nil, page: page)
        case .related:
            guard let seed else { return nil }
            return TMDbCatalog.endpoint("\(seed.kind)/\(seed.id)/recommendations", [.init(name: "page", value: String(page))])
        default: break
        }
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        var filters = BrowseFilters()
        filters.kind = self == .series || self == .anime ? .tv : .movie
        filters.rating = self == .older ? 7.4 : 6.8
        filters.votes = filters.kind == .tv ? 50 : 150
        switch self {
        case .gems:
            filters.minYear = String(year - 24)
            filters.votes = 90
            filters.sort = .rating
        case .older:
            filters.maxYear = String(year - 15)
            filters.sort = .rating
            filters.votes = 800
        case .anime:
            filters.language = "ja"
            filters.included = [16]
        default: break
        }
        var parts = filters.endpoint(page: page, now: now)
        if self == .gems { parts.queryItems?.append(.init(name: "vote_count.lte", value: "1800")) }
        if self != .older {
            let field = filters.kind == .movie ? "primary_release_date.lte" : "first_air_date.lte"
            let today = now.formatted(Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash))
            parts.queryItems?.append(.init(name: field, value: today))
        }
        return parts
    }
}

struct DiscoveryShelf: Identifiable {
    enum Section: String, CaseIterable {
        case selection, related, streaming, cinema, gems, anime, older

        var sources: [DiscoverySource] {
            switch self {
            case .selection: [.movies, .series]
            case .related: [.related]
            case .streaming: [.streamingMovies, .streamingShows]
            case .cinema: [.cinema]
            case .gems: [.gems]
            case .anime: [.anime]
            case .older: [.older]
            }
        }

        var title: String {
            switch self {
            case .selection: "À voir ce soir"
            case .related: "Dans le même esprit"
            case .streaming: "En streaming"
            case .cinema: "En salles"
            case .gems: "Hors des radars"
            case .anime: "Animation japonaise"
            case .older: "Les incontournables"
            }
        }
    }

    let id: Section
    let items: [TMItem]
}

enum DiscoveryEngine {
    typealias Preferences = [String: [Int]]

    static func score(_ item: TMItem, preferences: Preferences, recent: Set<String>) -> Double {
        let votes = Double(max(0, item.vote_count ?? 0))
        let rating = item.vote_average ?? 0
        let reliable = (rating * votes + 6.4 * 120) / (votes + 120)
        let favorite = preferences[item.kind] ?? []
        let matches = favorite.filter { item.genre_ids?.contains($0) == true }.count
        let bonus = matches > 0 ? 0.62 + 0.16 * Double(matches - 1) : 0
        let artwork = item.poster_path == nil ? -0.65 : 0.0
        return reliable + bonus + artwork - (recent.contains(item.key) ? 4 : 0)
    }

    static func reason(_ item: TMItem, preferences: Preferences) -> String {
        if let match = preferences[item.kind]?.first(where: { item.genre_ids?.contains($0) == true }) {
            return "Selon tes goûts en " + CatalogGenre.name(match).lowercased()
        }
        if let count = item.vote_count, count > 0 {
            return "\(count.formatted(.number.locale(Locale(identifier: "fr_FR")))) votes sur TMDb"
        }
        return item.isAnime ? "Animation japonaise" : "Sélection CinéScout"
    }

    // Rerank after each pick so that equally good titles from different years and genres can surface.
    static func ranked(_ items: [TMItem], limit: Int, preferences: Preferences,
                       recent: Set<String>, excluding: Set<String>) -> [TMItem] {
        var seen = excluding
        var remaining = items.filter {
            !$0.titles.isEmpty && ["movie", "tv"].contains($0.kind) && seen.insert($0.key).inserted
        }.map { (item: $0, base: score($0, preferences: preferences, recent: recent)) }
        var output: [TMItem] = []
        var genres: [Int: Int] = [:]
        var years: [Int: Int] = [:]
        var kinds: [String: Int] = [:]
        while output.count < limit, !remaining.isEmpty {
            var best = 0
            var bestScore = -Double.infinity
            for (index, row) in remaining.enumerated() {
                let genreCount = row.item.genre_ids?.first.map { genres[$0, default: 0] } ?? 0
                let yearCount = row.item.year.map { years[$0, default: 0] } ?? 0
                let kindCount = kinds[row.item.kind, default: 0]
                let value = row.base - 0.44 * Double(genreCount) - 0.33 * Double(yearCount) - 0.18 * Double(kindCount)
                if value > bestScore { best = index; bestScore = value }
            }
            let pick = remaining.remove(at: best).item
            if let genre = pick.genre_ids?.first { genres[genre, default: 0] += 1 }
            if let year = pick.year { years[year, default: 0] += 1 }
            kinds[pick.kind, default: 0] += 1
            output.append(pick)
        }
        return output
    }

    static func shelves(_ pools: [DiscoverySource: [TMItem]], preferences: Preferences,
                        recent: Set<String>, excluding blocked: Set<String>) -> [DiscoveryShelf] {
        var seen = blocked
        var shelves: [DiscoveryShelf] = []
        for section in DiscoveryShelf.Section.allCases {
            let pool = section.sources.flatMap { pools[$0] ?? [] }
            let items = ranked(pool, limit: section == .selection ? 7 : 12, preferences: preferences,
                               recent: recent, excluding: seen)
            if !items.isEmpty {
                shelves.append(.init(id: section, items: items))
                seen.formUnion(items.map(\.key))
            }
        }
        return shelves
    }
}
