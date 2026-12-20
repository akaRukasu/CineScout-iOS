import SwiftUI

struct RouletteView: View {
    @EnvironmentObject private var model: LibraryModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let openSettings: () -> Void
    @AppStorage("rouletteHistory") private var historyData = Data()
    @State private var formats = Set(RouletteFormat.allCases)
    @State private var genres = Set<CatalogGenre>()
    @State private var rule = GenreRule.any
    @State private var count = 3
    @State private var results: [TMItem] = []
    @State private var wheelCandidates: [TMItem] = []
    @State private var phase = RoulettePhase.idle
    @State private var note: String?
    @State private var showsReset = false
    @State private var drawID: UUID?
    @State private var isCheckingLibrary = false

    private var history: Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: historyData)) ?? []
    }

    private var canDraw: Bool { Roulette.canDraw(formats: formats, genres: genres, rule: rule) }
    private var recentYear: Int { Calendar.current.component(.year, from: .now) - 4 }
    private var visibleTitles: [TMItem] { results.filter(model.canSuggest) }
    private var stageCandidates: [TMItem] {
        let pool = wheelCandidates.isEmpty ? model.discoveries : wheelCandidates
        return Array(pool.filter(model.canSuggest).prefix(Roulette.Spin.sectorCount))
    }

    private var status: String {
        if isCheckingLibrary { return "Vérification de tes médiathèques" }
        switch phase {
        case .preparing: return "Recherche de titres inédits…"
        case .spinning: return reduceMotion ? "Tirage en cours…" : "La roue tourne…"
        case .revealed: return "Ton tirage"
        case .idle: return count == 1 ? "1 titre à découvrir" : "\(count) titres à découvrir"
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            rouletteScroll
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    RouletteActionBar(hasSession: model.hasJellyfinSession, hasCatalog: !model.tmdbKey.isEmpty,
                                      canDraw: canDraw, hasFormats: !formats.isEmpty, phase: phase,
                                      openSettings: openSettings) {
                        withAnimation(reduceMotion ? nil : .smooth) { proxy.scrollTo("reel", anchor: .top) }
                        phase = .preparing
                        results = []
                        wheelCandidates = []
                        drawID = UUID()
                    }
                }
        }
        .background { CinemaBackground() }
        .navigationTitle("Roulette")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: drawID) {
            if let drawID { await draw(drawID) }
        }
        .confirmationDialog("Réinitialiser l’historique ?", isPresented: $showsReset, titleVisibility: .visible) {
            Button("Réinitialiser", role: .destructive) {
                historyData = Data()
                note = nil
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Les titres déjà tirés pourront réapparaître, à l’exception de ceux présents dans Jellyfin.")
        }
    }

    private var rouletteScroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                RouletteStage(candidates: stageCandidates, winner: visibleTitles.first, phase: phase, status: status)
                    .id("reel")

                if let note {
                    Label(note, systemImage: "info.circle")
                        .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 4)
                }

                if phase == .revealed {
                    RouletteResults(titles: visibleTitles)
                }

                RouletteChoices(formats: $formats, genres: $genres, rule: $rule, count: $count)
                    .disabled(drawID != nil)

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "calendar").foregroundStyle(CinemaPalette.violet)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Un mélange d’époques").font(.subheadline.bold())
                        Text("Surtout 2000–\(recentYear.formatted(.number.grouping(.never))), avec quelques classiques et nouveautés.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("Notes TMDb dès 6,8/10, avec un minimum de votes.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 5)

                if !history.isEmpty {
                    Button("Réinitialiser l’historique des tirages", role: .destructive) { showsReset = true }
                        .font(.footnote).disabled(drawID != nil).padding(.horizontal, 5)
                }
            }
            .padding(16)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }

    private func draw(_ id: UUID) async {
        let quantity = count
        let wantedFormats = formats
        let wantedGenres = genres
        let wantedRule = rule
        isCheckingLibrary = true
        note = nil
        defer {
            if drawID == id {
                drawID = nil
                isCheckingLibrary = false
                if phase != .revealed {
                    phase = .idle
                    results = []
                    wheelCandidates = []
                }
            }
        }
        do {
            await model.refresh()
            try Task.checkCancellation()
            guard model.lastVerifiedSync != nil, model.hasJellyfinSession else {
                note = model.message.isEmpty ? "Synchronise Jellyfin avant de lancer le tirage." : model.message
                return
            }
            let revision = model.inventoryRevision
            isCheckingLibrary = false
            let excluded = history
            let draw = try await model.drawCandidates(formats: wantedFormats, genres: wantedGenres, rule: wantedRule,
                                                      excluding: excluded, count: quantity)
            try Task.checkCancellation()
            guard !draw.titles.isEmpty else {
                note = "Aucun nouveau titre trouvé pour ces filtres. Essaie d’autres genres ou formats."
                return
            }

            wheelCandidates = draw.candidates
            results = draw.titles
            // Give the new artwork a brief head start before the wheel accelerates.
            if !reduceMotion { try await Task.sleep(for: .milliseconds(350)) }
            phase = .spinning(.now)
            try await Task.sleep(for: .seconds(reduceMotion ? 0.25 : Roulette.Spin.duration + 0.18))
            try Task.checkCancellation()
            guard model.inventoryRevision == revision, model.lastVerifiedSync != nil else {
                note = "La bibliothèque a changé pendant le tirage. Relance la roulette."
                return
            }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.45)) {
                phase = .revealed
            }
            historyData = (try? JSONEncoder().encode(history.union(draw.titles.map(\.key)))) ?? historyData
            if draw.titles.count < quantity {
                note = "Le catalogue ne contient pas assez de nouveaux titres pour compléter ce tirage avec ces filtres."
            }
        } catch {
            if !Task.isCancelled { note = error.localizedDescription }
        }
    }
}

struct RouletteActionBar: View {
    @Environment(\.colorScheme) private var colorScheme
    let hasSession: Bool
    let hasCatalog: Bool
    let canDraw: Bool
    let hasFormats: Bool
    let phase: RoulettePhase
    let openSettings: () -> Void
    let start: () -> Void

    private var running: Bool { phase != .idle && phase != .revealed }

    var body: some View {
        VStack(spacing: 6) {
            if !hasSession || !hasCatalog {
                Button(action: openSettings) {
                    Label("Connecter mes services", systemImage: "link")
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                }
                .controlSize(.large).glassButtonStyle(prominent: true)
                Text(hasSession ? "TMDb permet de rechercher les titres." :
                        "Jellyfin permet d’exclure tes contenus déjà présents.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else {
                Button(action: start) {
                    Label(running ? "Tirage en cours…" : phase == .revealed ? "Relancer la roue" : "Faire tourner la roue",
                          systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        .foregroundStyle(colorScheme == .dark ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 27)
                }
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .glassButtonStyle(prominent: true)
                .disabled(running || !canDraw)
                if !canDraw {
                    Text(!hasFormats ? "Choisis au moins un format." :
                         "Ces genres ne sont pas disponibles pour les formats choisis.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .systemBackground), ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) { Divider() }
    }
}

struct RouletteResultCard: View {
    let item: TMItem

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Poster(path: item.poster_path, cornerRadius: 14)
                .frame(width: 88)
                .overlay(alignment: .topLeading) {
                    CinemaScore(item: item).padding(5)
                }
            VStack(alignment: .leading, spacing: 8) {
                Text(item.display).font(.headline).foregroundStyle(.primary)
                Text([item.kindLabel, item.year.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                if let overview = item.overview, !overview.isEmpty {
                    Text(overview).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                TorrentIndicator(item: item).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }
}

struct RouletteDraw {
    let titles: [TMItem]
    let candidates: [TMItem]
}

extension LibraryModel {
    func drawCandidates(formats: Set<RouletteFormat>, genres: Set<CatalogGenre>, rule: GenreRule,
                        excluding history: Set<String>, count: Int) async throws -> RouletteDraw {
        var results: [TMItem] = []
        var considered = history
        var preview: [TMItem] = []
        let now = Date.now
        let schedule = Roulette.eraSchedule(count: count)
        var discarded = Set<String>()
        for spread in [4, 16] {
            let queries = Roulette.queries(formats: formats, genres: genres, rule: rule, now: now)
            let allCandidates = try await withThrowingTaskGroup(of: [TMItem].self) { group in
                // Limit concurrent catalog requests to four.
                for index in 0..<min(queries.count, 4) {
                    let lane = stride(from: index, to: queries.count, by: 4).map { queries[$0] }
                    group.addTask {
                        var candidates: [TMItem] = []
                        for query in lane { candidates += try await self.drawPage(query, spread: spread) }
                        return candidates
                    }
                }
                var candidates: [TMItem] = []
                for try await page in group { candidates += page }
                return candidates
            }
            var ranked = Roulette.rank(allCandidates.filter(canSuggest), excluding: considered)
            for era in Roulette.Era.allCases {
                preview += ranked.filter { Roulette.era(for: $0, now: now) == era }.prefix(4)
            }
            while results.count < count, let candidate = Roulette.next(from: ranked, after: results, formats: formats, schedule: schedule, now: now) {
                try Task.checkCancellation()
                ranked.removeAll { $0.key == candidate.key }
                considered.insert(candidate.key)
                if requiresExternalIDCheck(candidate) {
                    let endpoint = TMDbCatalog.endpoint("\(candidate.kind)/\(candidate.id)/external_ids")
                    let external: TMDbExternalIDs = try await catalog(endpoint)
                    if owns(candidate, externalIDs: external) {
                        discarded.insert(candidate.key)
                        continue
                    }
                }
                results.append(candidate)
            }
            if results.count >= count { break }
        }
        var previewIDs = Set<String>()
        let pool = (results + preview.shuffled()).filter {
            !discarded.contains($0.key) && previewIDs.insert($0.key).inserted
        }
        let wheel = pool.prefix(Roulette.Spin.sectorCount).shuffled()
        return RouletteDraw(titles: results, candidates: wheel)
    }

    private func drawPage(_ query: Roulette.Query, spread: Int) async throws -> [TMItem] {
        let page = Int.random(in: 1...spread)
        let response: TMPage = try await catalog(query.endpoint(page: page))
        if response.results.isEmpty && page > 1 {
            let fallbackPage = Int.random(in: 1...max(1, min(spread, response.total_pages)))
            let fallback: TMPage = try await catalog(query.endpoint(page: fallbackPage))
            return fallback.results.filter(query.matches)
        }
        return response.results.filter(query.matches)
    }
}
