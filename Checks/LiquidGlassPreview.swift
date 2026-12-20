import Foundation
import SwiftUI

@main
@MainActor
struct LiquidGlassPreview: App {
    @StateObject private var model: LibraryModel
    private let showsDetail = ProcessInfo.processInfo.arguments.contains("--detail")
    private static let titles = try! JSONDecoder().decode([TMItem].self, from: Data("""
    [
      {"id":157336,"title":"Interstellar","genre_ids":[878,12,18],"release_date":"2014-11-05","vote_average":8.5,
       "backdrop_path":"/xJHokMbljvjADYdit5fK5VQsXEG.jpg","poster_path":"/gEU2QniE6E77NI6lCU6MxlNBvIx.jpg",
       "overview":"Une équipe d’explorateurs franchit un trou de ver pour chercher un nouveau foyer à l’humanité."},
      {"id":693134,"title":"Dune : Deuxième partie","genre_ids":[878,12],"vote_count":6420,"release_date":"2024-02-28","vote_average":8.2,
       "poster_path":"/1pdfLvkbY9ohJlCjQH2CZjjYVvJ.jpg"},
      {"id":27205,"title":"Inception","release_date":"2010-07-21","vote_average":8.4,
       "poster_path":"/9gk7adHYeDvHkCSEqAvQNLV5Uge.jpg"},
      {"id":129,"title":"Le Voyage de Chihiro","release_date":"2001-07-20","vote_average":8.5,
       "genre_ids":[16,14],"original_language":"ja","poster_path":"/39wmItIWsg5sZMyRUHLkWBcuVCM.jpg"},
      {"id":155,"title":"The Dark Knight","release_date":"2008-07-16","vote_average":8.5,
       "poster_path":"/qJ2tW6WMUDux911r6m7haRef0WH.jpg"},
      {"id":238,"title":"Le Parrain","release_date":"1972-03-14","vote_average":8.7,
       "poster_path":"/3bhkrj58Vtu7enYsRolD1fZdja1.jpg"},
      {"id":550,"title":"Fight Club","release_date":"1999-10-15","vote_average":8.4,
       "poster_path":"/pB8BM7pdSp6B6Ih7QZ4DrQ3PmJK.jpg"},
      {"id":299536,"title":"Avengers : Infinity War","release_date":"2018-04-25","vote_average":8.2,
       "poster_path":"/7WsyChQLEftFiDOVTGkv3hFpyyt.jpg"},
      {"id":603,"title":"Matrix","release_date":"1999-03-31","vote_average":8.2,
       "poster_path":"/f89U3ADr1oiB1s9GkdPOEpXUk5H.jpg"},
      {"id":872585,"title":"Oppenheimer","release_date":"2023-07-19","vote_average":8.0,
       "poster_path":"/8b8R8l88Qje9dn9OE8PY05Nxl1X.jpg"}
    ]
    """.utf8))

    init() {
        let fixture = LibraryModel()
        fixture.shelves = [
            DiscoveryShelf(id: .selection, items: [Self.titles[1], Self.titles[2], Self.titles[0]]),
            DiscoveryShelf(id: .streaming, items: Array(Self.titles.dropFirst(3).prefix(4))),
            DiscoveryShelf(id: .older, items: Array(Self.titles.suffix(3)))
        ]
        fixture.tmdbKey = showsDetail || ProcessInfo.processInfo.arguments.contains("--classics")
            ? "" : "simulator-fixture"
        _model = StateObject(wrappedValue: fixture)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if ProcessInfo.processInfo.arguments.contains("--roulette-motion") {
                    RouletteMotionPreview(titles: Self.titles)
                } else if ProcessInfo.processInfo.arguments.contains("--filters") {
                    FilterPanel(initial: BrowseFilters(included: [28, 12, 878], excluded: [27], rule: .all)) { _ in }
                } else if ProcessInfo.processInfo.arguments.contains("--roulette") {
                    NavigationStack { RouletteView(openSettings: {}) }
                } else if ProcessInfo.processInfo.arguments.contains("--catalog-search") {
                    CatalogSearchView(openSettings: {})
                } else if ProcessInfo.processInfo.arguments.contains("--classics") {
                    NavigationStack { RecommendationView(section: .classics, openSettings: {}) }
                } else if showsDetail {
                    NavigationStack { DetailView(item: Self.titles[0]) }
                } else {
                    RootView()
                }
            }
            .environmentObject(model)
            .environmentObject(model.torrents)
        }
    }
}

private struct RouletteMotionPreview: View {
    let titles: [TMItem]
    @State private var phase = RoulettePhase.idle
    private var selection: [TMItem] { [titles[3], titles[0], titles[1]] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    RouletteStage(candidates: titles, winner: selection.first, phase: phase,
                                  status: phase == .idle ? "3 titres à découvrir" : "La roue tourne…")
                    if phase == .revealed {
                        RouletteResults(titles: selection)
                    }
                    RouletteChoices(formats: .constant(Set(RouletteFormat.allCases)),
                                    genres: .constant([]), rule: .constant(.any), count: .constant(3))
                        .disabled(phase != .idle && phase != .revealed)
                }
                .padding(16)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                RouletteActionBar(hasSession: true, hasCatalog: true, canDraw: true, hasFormats: true,
                                  phase: phase, openSettings: {}, start: {})
            }
            .background { CinemaBackground() }
            .navigationTitle("Roulette")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                do {
                    let trigger = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("roulette-start")
                    while !FileManager.default.fileExists(atPath: trigger.path) {
                        try await Task.sleep(for: .milliseconds(150))
                    }
                    try Task.checkCancellation()
                    phase = .spinning(.now)
                    try await Task.sleep(for: .seconds(Roulette.Spin.duration + 0.18))
                    withAnimation(.spring(duration: 0.45)) { phase = .revealed }
                } catch {}
            }
        }
    }
}
