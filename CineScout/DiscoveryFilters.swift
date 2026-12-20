import Foundation

enum GenreRule: String, CaseIterable, Identifiable, Codable {
    case any, all
    var id: Self { self }
    var label: String { self == .any ? "Au moins un" : "Tous ensemble" }

    func encode(_ ids: Set<Int>) -> String {
        ids.sorted().map(String.init).joined(separator: self == .any ? "|" : ",")
    }

    func accepts(_ ids: Set<Int>, of item: TMItem) -> Bool {
        guard !ids.isEmpty else { return true }
        let actual = Set(item.genre_ids ?? [])
        return self == .any ? !actual.isDisjoint(with: ids) : ids.isSubset(of: actual)
    }
}

enum CatalogGenre: String, CaseIterable, Identifiable, Hashable {
    case action, adventure, animation, comedy, crime, documentary, drama, family,
         fantasy, war, history, horror, music, mystery, romance, scienceFiction, tvMovie, thriller, western
    case children, news, reality, soap, talk

    var id: Self { self }
    var label: String {
        switch self {
        case .action: "Action"
        case .adventure: "Aventure"
        case .animation: "Animation"
        case .comedy: "Comédie"
        case .crime: "Policier"
        case .documentary: "Documentaire"
        case .drama: "Drame"
        case .family: "Famille"
        case .fantasy: "Fantastique"
        case .war: "Guerre"
        case .history: "Histoire"
        case .horror: "Horreur"
        case .music: "Musique"
        case .mystery: "Mystère"
        case .romance: "Romance"
        case .scienceFiction: "Science-fiction"
        case .tvMovie: "Téléfilm"
        case .thriller: "Thriller"
        case .western: "Western"
        case .children: "Jeunesse"
        case .news: "Actualités"
        case .reality: "Téléréalité"
        case .soap: "Feuilleton"
        case .talk: "Talk-show"
        }
    }

    func code(for kind: StreamingMedia) -> Int? {
        switch self {
        case .action: kind == .movie ? 28 : 10759
        case .adventure: kind == .movie ? 12 : 10759
        case .animation: 16
        case .comedy: 35
        case .crime: 80
        case .documentary: 99
        case .drama: 18
        case .family: 10751
        case .fantasy: kind == .movie ? 14 : 10765
        case .war: kind == .movie ? 10752 : 10768
        case .history: kind == .movie ? 36 : nil
        case .horror: kind == .movie ? 27 : nil
        case .music: kind == .movie ? 10402 : nil
        case .mystery: 9648
        case .romance: kind == .movie ? 10749 : nil
        case .scienceFiction: kind == .movie ? 878 : 10765
        case .tvMovie: kind == .movie ? 10770 : nil
        case .thriller: kind == .movie ? 53 : nil
        case .western: 37
        case .children: kind == .tv ? 10762 : nil
        case .news: kind == .tv ? 10763 : nil
        case .reality: kind == .tv ? 10764 : nil
        case .soap: kind == .tv ? 10766 : nil
        case .talk: kind == .tv ? 10767 : nil
        }
    }

    static func choices(_ kind: StreamingMedia) -> [Int] {
        var seen = Set<Int>()
        return allCases.compactMap { $0.code(for: kind) }.filter { seen.insert($0).inserted }
            .sorted { name($0).localizedStandardCompare(name($1)) == .orderedAscending }
    }

    static func name(_ code: Int) -> String {
        switch code {
        case 10759: return "Action et aventure"
        case 10765: return "SF et fantastique"
        case 10768: return "Guerre et politique"
        default: return allCases.first { $0.code(for: .movie) == code || $0.code(for: .tv) == code }?.label ?? "Autre"
        }
    }
}

enum BrowseSort: String, CaseIterable, Identifiable {
    case popular = "Popularité", rating = "Mieux notés", votes = "Nombre de votes", latest = "Plus récents"
    var id: Self { self }

    func code(_ kind: StreamingMedia) -> String {
        switch self {
        case .popular: "popularity.desc"
        case .rating: "vote_average.desc"
        case .votes: "vote_count.desc"
        case .latest: kind == .movie ? "primary_release_date.desc" : "first_air_date.desc"
        }
    }
}

struct BrowseFilters: Equatable {
    var kind = StreamingMedia.movie
    var included = Set<Int>()
    var excluded = Set<Int>()
    var rule = GenreRule.any
    var minYear = ""
    var maxYear = ""
    var rating = 0.0
    var votes = 0
    var language = ""
    var maxRuntime = 0
    var streaming = false
    var providers = Set<Int>()
    var sort = BrowseSort.popular

    var validYears: Bool {
        let start = minYear.isEmpty ? 1874 : Int(minYear) ?? 0
        let end = maxYear.isEmpty ? 2100 : Int(maxYear) ?? 0
        return start >= 1874 && start <= end && end <= 2100
    }

    var activeCount: Int {
        let options = [!minYear.isEmpty || !maxYear.isEmpty, rating > 0, votes > 0,
                       !language.isEmpty, maxRuntime > 0, streaming || !providers.isEmpty]
        return included.count + excluded.count + options.filter { $0 }.count
    }

    mutating func toggle(_ id: Int, excluding: Bool = false) {
        if excluding {
            included.remove(id)
            if !excluded.insert(id).inserted { excluded.remove(id) }
        } else {
            excluded.remove(id)
            if !included.insert(id).inserted { included.remove(id) }
        }
    }

    func matches(_ item: TMItem) -> Bool {
        guard kind.rawValue == item.kind, !item.titles.isEmpty,
              rule.accepts(included, of: item), excluded.isDisjoint(with: item.genre_ids ?? []),
              (item.vote_average ?? 0) >= rating, (item.vote_count ?? 0) >= votes,
              language.isEmpty || item.original_language == language else { return false }
        if let lower = Int(minYear), (item.year ?? 0) < lower { return false }
        if let upper = Int(maxYear), (item.year ?? Int.max) > upper { return false }
        return true
    }

    func endpoint(page: Int, now: Date = .now) -> URLComponents {
        let date = kind == .movie ? "primary_release_date" : "first_air_date"
        let today = now.formatted(Date.ISO8601FormatStyle().year().month().day().dateSeparator(.dash))
        var query = [
            URLQueryItem(name: "include_adult", value: "false"),
            .init(name: "page", value: String(page)),
            .init(name: "sort_by", value: sort.code(kind)),
            .init(name: "vote_average.gte", value: String(rating)),
            .init(name: "vote_count.gte", value: String(votes))
        ]
        if !included.isEmpty { query.append(.init(name: "with_genres", value: rule.encode(included))) }
        if !excluded.isEmpty { query.append(.init(name: "without_genres", value: GenreRule.all.encode(excluded))) }
        if !minYear.isEmpty { query.append(.init(name: date + ".gte", value: minYear + "-01-01")) }
        if !maxYear.isEmpty || sort == .latest {
            let end = maxYear.isEmpty ? today : maxYear + "-12-31"
            query.append(.init(name: date + ".lte", value: sort == .latest ? min(end, today) : end))
        }
        if !language.isEmpty { query.append(.init(name: "with_original_language", value: language)) }
        if maxRuntime > 0 && kind == .movie {
            query.append(.init(name: "with_runtime.gte", value: "1"))
            query.append(.init(name: "with_runtime.lte", value: String(maxRuntime)))
        }
        if streaming || !providers.isEmpty {
            query += [.init(name: "watch_region", value: TMDbCatalog.market),
                      .init(name: "with_watch_monetization_types", value: "flatrate|free|ads")]
            if !providers.isEmpty { query.append(.init(name: "with_watch_providers", value: GenreRule.any.encode(providers))) }
        }
        return TMDbCatalog.endpoint("discover/\(kind.rawValue)", query)
    }
}
