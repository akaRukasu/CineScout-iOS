import SwiftUI
import Security

@main
struct CineScoutApp: App {
    @StateObject private var model = LibraryModel()
    var body: some Scene {
        WindowGroup { RootView().environmentObject(model).environmentObject(model.torrents) }
    }
}

enum Secrets {
    static func get(_ key: String) -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }
    static func set(_ value: String, for key: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        let attrs: [String: Any] = query.merging([kSecValueData as String: Data(value.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { _, new in new }
        SecItemAdd(attrs as CFDictionary, nil)
    }
}

struct AuthResponse: Decodable {
    let AccessToken: String
    let User: Account
    struct Account: Decodable { let Id: String }
}

@MainActor
final class LibraryModel: ObservableObject {
    @Published var server = UserDefaults.standard.string(forKey: "server") ?? "https://akarukasu.astra.usbx.me/jellyfin"
    @Published var username = UserDefaults.standard.string(forKey: "username") ?? ""
    @Published var connected = false
    @Published var library: [Media] = []
    @Published var message = ""
    @Published private(set) var discoveryMessage = ""
    @Published var busy = false
    @Published var homeLoading = false
    @Published var shelves: [DiscoveryShelf] = []
    @Published private(set) var currentPreferences: DiscoveryEngine.Preferences = [:]
    @Published private(set) var activeSeed: TMItem?
    @Published private(set) var inspiration: TMItem?
    @Published var personalized = UserDefaults.standard.object(forKey: "personalizePicks") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(personalized, forKey: "personalizePicks")
            rebuildShelves()
        }
    }
    @Published private(set) var hidden = (try? JSONDecoder().decode([TMItem].self, from: UserDefaults.standard.data(forKey: "hiddenTitles") ?? Data())) ?? []
    private var sources: [DiscoverySource: [TMItem]] = [:]
    private var recentPicks = Set(UserDefaults.standard.stringArray(forKey: "recentPicks") ?? [])
    private var homeRequest = UUID()
    private var homePage = 1
    @Published private(set) var wishlist = (try? JSONDecoder().decode([TMItem].self, from: UserDefaults.standard.data(forKey: "wishlist") ?? Data())) ?? []
    @Published private(set) var syncing = false
    @Published private(set) var synchronizedLibraries: [JellyfinInventory.Library] = []
    @Published private(set) var lastVerifiedSync: Date?
    private var syncTask: Task<Void, Never>?
    private(set) var inventoryRevision = UUID()
    var hasJellyfinSession: Bool { !token.isEmpty && !userId.isEmpty }
    private let deviceID: String = {
        if let existing = UserDefaults.standard.string(forKey: "deviceID") { return existing }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "deviceID")
        return id
    }()
    @Published var tmdbKey = Secrets.get("tmdb")
    let torrents = TorrentChecks()
    @Published private(set) var seerrAddress = UserDefaults.standard.string(forKey: "seerrAddress") ?? ""
    @Published private(set) var seerrRevision = 0
    private(set) var seerrKey = Secrets.get("seerrKey")

    func seerrClient() throws -> SeerrClient {
        try SeerrClient(address: seerrAddress, key: seerrKey)
    }

    func saveSeerr(address: String, key: String) {
        seerrKey = key
        Secrets.set(key, for: "seerrKey")
        seerrAddress = address
        UserDefaults.standard.set(address, forKey: "seerrAddress")
        seerrRevision += 1
    }
    private var token = Secrets.get("jellyfin")
    private var userId = UserDefaults.standard.string(forKey: "userId") ?? ""
    @Published private var ownership = (try? JSONDecoder().decode(
        LibraryOwnership.self, from: UserDefaults.standard.data(forKey: "jellyfinOwnership") ?? Data()
    )) ?? LibraryOwnership()
    private var sessionServer = UserDefaults.standard.string(forKey: "sessionServer") ?? UserDefaults.standard.string(forKey: "server") ?? "https://akarukasu.astra.usbx.me/jellyfin"
    private var jellyfinAuthorization: String {
        "MediaBrowser Client=\"CineScout\", Device=\"iPhone\", DeviceId=\"\(deviceID)\", Version=\"1.0\""
    }

    func owns(_ item: TMItem) -> Bool { ownership.contains(item) }

    func canSuggest(_ item: TMItem) -> Bool { !owns(item) && !hidden.contains { $0.key == item.key } }

    func requiresExternalIDCheck(_ item: TMItem) -> Bool {
        ownership.hasExternalIDs(kind: item.kind)
    }

    func owns(_ item: TMItem, externalIDs: TMDbExternalIDs) -> Bool {
        ownership.contains(kind: item.kind, externalIDs: externalIDs)
    }

    private func clearOwnership() {
        ownership = LibraryOwnership()
        lastVerifiedSync = nil
        synchronizedLibraries = []
        inventoryRevision = UUID()
        UserDefaults.standard.removeObject(forKey: "jellyfinOwnership")
    }

    private func preferredGenres(for kind: String) -> [Int] {
        let aliases: [String: Int] = [
            "action": kind == "tv" ? 10759 : 28, "adventure": kind == "tv" ? 10759 : 12,
            "aventure": kind == "tv" ? 10759 : 12, "animation": 16, "comedy": 35, "comedie": 35,
            "drama": 18, "drame": 18, "crime": 80, "documentary": 99, "documentaire": 99,
            "mystery": 9648, "mystere": 9648, "western": 37,
            "science fiction": kind == "tv" ? 10765 : 878, "fantasy": kind == "tv" ? 10765 : 14,
            "horreur": 27, "horror": 27, "thriller": 53, "romance": 10749,
            "histoire": 36, "history": 36, "musique": 10402, "music": 10402, "policier": 80,
            "guerre": kind == "tv" ? 10768 : 10752, "war": kind == "tv" ? 10768 : 10752,
            "fantastique": kind == "tv" ? 10765 : 14, "telefilm": 10770, "jeunesse": 10762
        ]
        var counts: [Int: Int] = [:]
        for item in library where item.mediaType == (kind == "tv" ? "Series" : "Movie") {
            let weight = item.UserData?.IsFavorite == true ? 3 : item.UserData?.Played == true ? 2 : 1
            let ids = Set((item.Genres ?? []).compactMap {
                aliases[$0.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                    .replacingOccurrences(of: "-", with: " ")]
            })
            for id in ids { counts[id, default: 0] += weight }
        }
        for item in wishlist where item.kind == kind {
            for id in item.genre_ids ?? [] { counts[id, default: 0] += 4 }
        }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(3).map(\.key)
    }
    func saveSettings() {
        server = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        UserDefaults.standard.set(server, forKey: "server")
        tmdbKey = tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
        Secrets.set(tmdbKey, for: "tmdb")
    }
    func login(password: String) async {
        guard !busy, !syncing else { return }
        busy = true; defer { busy = false }
        saveSettings()
        message = ""
        if let web = server.range(of: "/web/", options: .caseInsensitive) {
            server = String(server[..<web.lowerBound])
            saveSettings()
        } else if server.lowercased().hasSuffix("/web") {
            server = String(server.dropLast(4))
            saveSettings()
        }
        guard let base = URLComponents(string: server), base.scheme == "https", base.host != nil,
              base.user == nil, base.password == nil, base.query == nil, base.fragment == nil,
              let url = base.url?.appendingPathComponent("Users").appendingPathComponent("AuthenticateByName") else {
            message = "Saisis une URL HTTPS Jellyfin valide."
            return
        }
        let loginServer = server
        let loginUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(jellyfinAuthorization, forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["Username": loginUser, "Pw": password])
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 200: break
            case 401: message = "Jellyfin a refusé la connexion (401). Vérifie le nom d’utilisateur et le mot de passe."
            case 403: message = "Jellyfin refuse l’accès (403). Vérifie les droits de ton compte."
            case 404: message = "Jellyfin est introuvable à cette adresse (404). Vérifie le chemin du serveur."
            default: message = "Connexion Jellyfin indisponible (HTTP \(status))."
            }
            guard status == 200 else { return }
            let auth = try JSONDecoder().decode(AuthResponse.self, from: data)
            guard !auth.User.Id.isEmpty, !auth.AccessToken.isEmpty else { message = "Session Jellyfin invalide."; return }
            library = []
            clearOwnership()
            userId = auth.User.Id
            sessionServer = loginServer
            UserDefaults.standard.set(loginServer, forKey: "sessionServer")
            token = auth.AccessToken
            Secrets.set(token, for: "jellyfin")
            UserDefaults.standard.set(userId, forKey: "userId")
            UserDefaults.standard.set(loginUser, forKey: "username")
            connected = true; message = ""
            await refresh()
        } catch { message = "Erreur de connexion : \(error.localizedDescription)" }
    }
    func refresh() async {
        if let syncTask { await syncTask.value; return }
        guard hasJellyfinSession else { return }

        let sessionToken = token
        let client = JellyfinLibraryClient(server: sessionServer, userID: userId,
                                          authorization: "\(jellyfinAuthorization), Token=\"\(sessionToken)\"")
        syncing = true
        lastVerifiedSync = nil
        let task = Task {
            defer {
                syncing = false
                syncTask = nil
            }
            do {
                let inventory = try await client.inventory()
                guard token == sessionToken else { return }
                library = inventory.titles
                synchronizedLibraries = inventory.libraries
                ownership = LibraryOwnership(inventory.titles)
                if let data = try? JSONEncoder().encode(ownership) {
                    UserDefaults.standard.set(data, forKey: "jellyfinOwnership")
                }
                inventoryRevision = UUID()
                lastVerifiedSync = .now
                if !sources.isEmpty { rebuildShelves() }
                connected = true
                message = ""
            } catch {
                guard token == sessionToken else { return }
                if let failure = error as? JellyfinLibraryClient.Failure, case .http(401) = failure {
                    logout()
                    message = "Session Jellyfin expirée. Reconnecte-toi."
                } else {
                    message = "Bibliothèque : \(error.localizedDescription)"
                }
            }
        }
        syncTask = task
        await task.value
    }

    var discoveries: [TMItem] {
        shelves.flatMap(\.items).filter(canSuggest)
    }

    var preferences: DiscoveryEngine.Preferences {
        guard personalized else { return [:] }
        return ["movie": preferredGenres(for: "movie"), "tv": preferredGenres(for: "tv")]
    }

    func rebuildShelves() {
        let eligible = sources.mapValues { $0.filter(canSuggest) }
        let profile = preferences
        currentPreferences = profile
        shelves = DiscoveryEngine.shelves(eligible, preferences: profile, recent: recentPicks,
                                          excluding: Set(wishlist.map(\.key)))
    }

    func setHidden(_ item: TMItem, _ value: Bool) {
        hidden.removeAll { $0.key == item.key }
        if value { hidden.insert(item, at: 0) }
        if let data = try? JSONEncoder().encode(hidden) { UserDefaults.standard.set(data, forKey: "hiddenTitles") }
        rebuildShelves()
    }

    func loadPicks(refresh: Bool = false) async {
        let key = tmdbKey
        guard !key.isEmpty else { return }
        let id = UUID()
        homeRequest = id
        homeLoading = true
        defer { if homeRequest == id { homeLoading = false } }
        let nextPage = refresh ? homePage % 5 + 1 : 1
        let now = Date.now
        let seed = inspiration ?? (personalized ? wishlist.first : nil)
        let requests = DiscoverySource.allCases.compactMap { source -> (DiscoverySource, URLComponents)? in
            let page = source == .related ? 1 : nextPage
            guard let url = source.endpoint(page: page, seed: seed, now: now) else { return nil }
            return (source, url)
        }
        var fresh: [DiscoverySource: [TMItem]] = [:]
        var errorText: String?
        await withTaskGroup(of: (DiscoverySource, [TMItem]?, String?).self) { group in
            for (source, url) in requests {
                group.addTask {
                    do {
                        var response: TMPage = try await self.catalog(url)
                        if response.results.isEmpty, nextPage > 1, source != .related,
                           let first = source.endpoint(page: 1, seed: seed, now: now) {
                            response = try await self.catalog(first)
                        }
                        return (source, response.results, nil)
                    } catch { return (source, nil, error.localizedDescription) }
                }
            }
            for await (source, items, error) in group {
                if let items { fresh[source] = items }
                if let error { errorText = error }
            }
        }
        guard !Task.isCancelled, homeRequest == id, key == tmdbKey else { return }
        if fresh.isEmpty {
            discoveryMessage = errorText ?? "Aucune sélection disponible."
            return
        }
        if refresh {
            let recent = shelves.flatMap { $0.items.prefix(4).map(\.key) }
            let previous = UserDefaults.standard.stringArray(forKey: "recentPicks") ?? []
            var seen = Set<String>()
            let updated = Array((recent + previous).filter { seen.insert($0).inserted }.prefix(100))
            recentPicks = Set(updated)
            UserDefaults.standard.set(updated, forKey: "recentPicks")
        }
        homePage = nextPage
        activeSeed = seed
        sources = fresh
        discoveryMessage = errorText == nil ? "" : "Certaines sélections sont indisponibles pour le moment."
        rebuildShelves()
    }

    func suggestSimilar(to item: TMItem?) async {
        inspiration = item
        await loadPicks()
    }

    func metadata(for item: TMItem) async throws -> TitleMetadata {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "api.themoviedb.org"
        parts.path = "/3/\(item.kind)/\(item.id)"
        parts.queryItems = [.init(name: "language", value: "fr-FR"),
                            .init(name: "append_to_response", value: "credits,recommendations,similar")]
        return try await fetchTMDb(parts, key: tmdbKey)
    }

    func catalog<T: Decodable>(_ endpoint: URLComponents) async throws -> T {
        let key = tmdbKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw TMDbError(message: "Configure TMDb dans Réglages.") }
        return try await fetchTMDb(endpoint, key: key)
    }

    private func fetchTMDb<T: Decodable>(_ endpoint: URLComponents, key: String) async throws -> T {
        var parts = endpoint
        let legacyKey = key.count == 32 && key.allSatisfy(\.isHexDigit)
        if legacyKey { parts.queryItems = (parts.queryItems ?? []) + [.init(name: "api_key", value: key)] }
        guard let url = parts.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        if !legacyKey { request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw TMDbError(message: [401, 403].contains(status)
                            ? "TMDb a refusé le jeton ou la clé API." : "TMDb indisponible (HTTP \(status)).")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private struct TMDbError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    func isWishlisted(_ item: TMItem) -> Bool { wishlist.contains { $0.key == item.key } }

    func toggle(_ item: TMItem) {
        if isWishlisted(item) {
            wishlist.removeAll { $0.key == item.key }
        } else {
            wishlist.insert(item, at: 0)
        }
        if !sources.isEmpty { rebuildShelves() }
        if let data = try? JSONEncoder().encode(wishlist) { UserDefaults.standard.set(data, forKey: "wishlist") }
    }

    func logout() {
        syncTask?.cancel()
        token = ""
        Secrets.set("", for: "jellyfin")
        connected = false
        library = []
        clearOwnership()
        rebuildShelves()
    }
}

struct RootView: View {
    enum Tab: Hashable { case discover, explore, roulette, wishlist, library }
    private enum Panel: String, Identifiable {
        case settings, search
        var id: String { rawValue }
    }
    @EnvironmentObject var model: LibraryModel
    @State private var tab = Tab.discover
    @State private var panel: Panel?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TabView(selection: $tab) {
            DiscoverView(openSettings: { panel = .settings }, openSearch: { panel = .search },
                         openExplore: { tab = .explore })
                .tabItem { Label("Sélection", systemImage: "sparkles") }.tag(Tab.discover)
            ExplorerView(openSettings: { panel = .settings }, openSearch: { panel = .search })
                .tabItem { Label("Explorer", systemImage: "square.grid.2x2") }.tag(Tab.explore)
            NavigationStack { RouletteView(openSettings: { panel = .settings }) }
                .tabItem { Label("Roulette", systemImage: "circle.hexagongrid.fill") }.tag(Tab.roulette)
            WishlistView { tab = .discover }
                .tabItem { Label("Envies", systemImage: "bookmark") }.tag(Tab.wishlist)
            LibraryView { panel = .settings }
                .tabItem { Label("Jellyfin", systemImage: "rectangle.stack") }.tag(Tab.library)
        }
        .toolbarColorScheme(colorScheme, for: .tabBar)
        .sheet(item: $panel) { item in
            switch item {
            case .settings: SettingsView { panel = nil; tab = .discover }
            case .search: CatalogSearchView { panel = .settings }
            }
        }
        .task {
            await model.refresh()
            if !model.tmdbKey.isEmpty && model.shelves.isEmpty { await model.loadPicks() }
        }
    }
}
struct Poster: View {
    let path: String?
    var landscape = false
    var cornerRadius: CGFloat = 14
    var ratio: CGFloat? = nil
    var body: some View {
        Rectangle().fill(Color(uiColor: .tertiarySystemFill))
            .aspectRatio(ratio ?? (landscape ? 16.0/9 : 2.0/3), contentMode: .fit)
            .overlay {
                AsyncImage(url: path.flatMap { URL(string: "https://image.tmdb.org/t/p/\(landscape ? "w1280" : "w500")" + $0) }) { phase in
                    if let image = phase.image {
                        GeometryReader { size in
                            image.resizable().scaledToFill()
                                .frame(width: size.size.width, height: size.size.height)
                        }
                    } else {
                        Image(systemName: "film").font(.title2).foregroundStyle(.secondary)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .accessibilityHidden(true)
    }
}
