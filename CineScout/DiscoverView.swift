import SwiftUI

struct DiscoverView: View {
    @EnvironmentObject private var model: LibraryModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduced
    let openSettings: () -> Void
    let openSearch: () -> Void
    let openExplore: () -> Void
    @State private var selection = 0
    @State private var lastHidden: TMItem?
    @State private var scope = CatalogSearchScope.all

    private var shelves: [DiscoveryShelf] {
        model.shelves.compactMap { shelf in
            let titles = shelf.items.filter { model.canSuggest($0) && scope.includes($0) && !model.isWishlisted($0) }
            return titles.isEmpty ? nil : DiscoveryShelf(id: shelf.id, items: titles)
        }
    }

    var body: some View {
        NavigationStack {
            let rows = shelves
            let deck = Array((rows.first?.items ?? []).prefix(7))
            let current = deck.isEmpty ? nil : deck[selection % deck.count]
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    masthead
                    if let current {
                        PosterDeck(titles: deck, selection: $selection)
                        spotlight(current, from: rows.first?.id)
                    } else {
                        emptySelection
                    }
                    if let item = lastHidden {
                        HStack {
                            Text("« \(item.display) » masqué").lineLimit(1)
                            Spacer()
                            Button("Annuler") { model.setHidden(item, false); lastHidden = nil }
                        }
                        .font(.subheadline).padding(.horizontal, 22)
                    }
                    if !model.discoveryMessage.isEmpty {
                        Button { Task { await model.loadPicks() } } label: {
                            Label(model.discoveryMessage + " Réessayer", systemImage: "arrow.clockwise")
                        }.font(.footnote).padding(.horizontal, 20)
                    }
                    ForEach(rows.dropFirst()) { row in
                        shelf(row)
                    }
                    browseLinks
                }
                .padding(.top, 8).padding(.bottom, 28)
                .frame(maxWidth: 960).frame(maxWidth: .infinity)
            }
            .background { backdrop(current) }
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await model.loadPicks(refresh: true) }
            .onChange(of: deck.map(\.key)) { _, _ in selection = 0 }
        }
    }

    private func backdrop(_ item: TMItem?) -> some View {
        ZStack(alignment: .top) {
            CinemaBackground()
            if let path = item?.poster_path {
                GeometryReader { proxy in
                    Poster(path: path, cornerRadius: 0, ratio: 1)
                        .frame(width: proxy.size.width, height: proxy.size.width)
                        .scaleEffect(1.25).blur(radius: 56)
                        .opacity(scheme == .dark ? 0.39 : 0.29)
                        .mask(LinearGradient(colors: [.white, .white, .clear],
                                             startPoint: .top, endPoint: .bottom))
                }
            }
        }
        .ignoresSafeArea().allowsHitTesting(false)
    }

    private var masthead: some View {
        HStack(spacing: 10) {
            Menu {
                Picker("Sélection", selection: $scope) {
                    ForEach(CatalogSearchScope.allCases) { entry in Text(entry.label).tag(entry) }
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "camera.aperture").font(.title2.bold()).foregroundStyle(Color.accentColor)
                    Text(scope == .all ? "CinéScout" : scope.label)
                        .font(.system(.title2, design: .serif, weight: .bold)).foregroundStyle(.primary)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Image(systemName: "chevron.down").font(.caption2.bold()).foregroundStyle(.secondary)
                }.frame(minHeight: 44)
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
            GlassControlGroup(spacing: 8) {
                HStack(spacing: 8) {
                    Button("Renouveler", systemImage: "arrow.clockwise") {
                        Task { await model.loadPicks(refresh: true) }
                    }.glassButtonStyle().disabled(model.homeLoading || model.tmdbKey.isEmpty)
                    Button("Rechercher", systemImage: "magnifyingglass", action: openSearch)
                        .glassButtonStyle()
                    Button("Réglages", systemImage: "gearshape", action: openSettings)
                        .glassButtonStyle()
                }
                .labelStyle(.iconOnly).buttonBorderShape(.circle).controlSize(.large)
            }
        }
        .padding(.horizontal, 18)
    }

    private func spotlight(_ item: TMItem, from section: DiscoveryShelf.Section?) -> some View {
        VStack(spacing: 9) {
            Text(item.display).font(.system(.title, design: .serif, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                CinemaScore(item: item)
                Text([item.year.map(String.init), item.kindLabel, item.genre_ids?.first.map(CatalogGenre.name)]
                    .compactMap { $0 }.joined(separator: "  ·  ")).font(.subheadline.weight(.medium))
            }
            Text(section == .selection ? DiscoveryEngine.reason(item, preferences: model.currentPreferences)
                 : (section?.title ?? "Sélection CinéScout"))
                .font(.footnote).foregroundStyle(.secondary)
            GlassControlGroup(spacing: 10) {
                HStack(spacing: 12) {
                    Button("Masquer ce titre", systemImage: "eye.slash") { hide(item) }
                        .labelStyle(.iconOnly).buttonBorderShape(.circle).glassButtonStyle()
                    NavigationLink { DetailView(item: item) } label: {
                        Text("Voir la fiche").font(.headline).frame(minWidth: 108)
                            .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                    }.buttonBorderShape(.capsule).glassButtonStyle(prominent: true)
                    Button("Ajouter aux envies", systemImage: "bookmark") { model.toggle(item) }
                        .labelStyle(.iconOnly).buttonBorderShape(.circle).glassButtonStyle()
                }.controlSize(.large)
            }
            .padding(.top, 7)
            TorrentIndicator(item: item).font(.caption)
        }
        .padding(.horizontal, 16).frame(maxWidth: .infinity)
    }

    private func hide(_ item: TMItem) {
        withAnimation(reduced ? nil : .snappy) {
            model.setHidden(item, true)
            lastHidden = item
        }
    }

    @ViewBuilder private var emptySelection: some View {
        if model.homeLoading || model.syncing {
            ProgressView("Préparation de ta sélection…").frame(maxWidth: .infinity, minHeight: 170)
        } else {
            ContentUnavailableView {
                Label(model.tmdbKey.isEmpty ? "Découvre ton prochain film" : "Sélection épuisée", systemImage: "film.stack")
            } description: {
                Text(model.tmdbKey.isEmpty ? "Configure TMDb pour afficher des films, séries et animes."
                     : "Renouvelle les suggestions ou change de format.")
            } actions: {
                if model.tmdbKey.isEmpty {
                    Button("Configurer TMDb", action: openSettings).glassButtonStyle(prominent: true)
                } else {
                    Button("Renouveler") { Task { await model.loadPicks(refresh: true) } }.glassButtonStyle()
                }
            }
        }
    }

    private func shelf(_ row: DiscoveryShelf) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.id.title).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                    if row.id == .related, let seed = model.activeSeed {
                        Text(seed.display).font(.subheadline).foregroundStyle(.secondary)
                    } else if row.id == .streaming {
                        Text("En France · JustWatch via TMDb").font(.caption).foregroundStyle(.secondary)
                    } else if row.id == .gems {
                        Text("Bien notés, avec 1 800 votes au plus").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if row.id == .related && model.inspiration != nil {
                    Button("Retirer la référence", systemImage: "xmark.circle") {
                        Task { await model.suggestSimilar(to: nil) }
                    }.labelStyle(.iconOnly)
                } else if row.id == .streaming || row.id == .cinema || row.id == .older {
                    NavigationLink {
                        RecommendationView(section: row.id == .cinema ? .cinema : row.id == .older ? .classics : .streaming,
                                           openSettings: openSettings)
                    } label: { Image(systemName: "chevron.right").font(.subheadline.bold()).frame(width: 34, height: 34) }
                    .accessibilityLabel(row.id == .older ? "Lire les critiques" : "Voir tout")
                }
            }.padding(.horizontal, 20)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 13) {
                    ForEach(row.items, id: \.key) { title in
                        BrowsePoster(item: title, showTorrent: true, onHide: { hide(title) })
                            .frame(width: 128)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
        }
    }

    private var browseLinks: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Parcourir").font(.title3.bold())
            RecommendationLinks(openSettings: openSettings)
            Button { openExplore() } label: {
                Label("Explorer par genre", systemImage: "slider.horizontal.3").frame(maxWidth: .infinity)
            }.glassButtonStyle().controlSize(.large)
        }.padding(.horizontal, 20)
    }
}

private struct PosterDeck: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let titles: [TMItem]
    @Binding var selection: Int
    @GestureState private var translation: CGFloat = 0

    private var offsets: [Int] {
        titles.count == 1 ? [0] : titles.count == 2 ? [-1, 0] : [-1, 1, 0]
    }

    var body: some View {
        VStack(spacing: 18) {
            GeometryReader { area in
                let posterWidth = area.size.height / 1.5
                ZStack {
                    ForEach(offsets, id: \.self) { offset in
                        let index = (selection + offset + titles.count) % titles.count
                        let title = titles[index]
                        let shift = CGFloat(offset) + (reduced ? 0 : translation / max(1, area.size.width * 0.62))
                        let distance = min(1, abs(shift))
                        Poster(path: title.poster_path, cornerRadius: 18)
                            .frame(width: posterWidth, height: area.size.height)
                            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.28)) }
                            .shadow(color: .black.opacity(0.30), radius: 15, y: 12)
                            .scaleEffect(1 - distance * 0.22)
                            .rotationEffect(.degrees(Double(shift) * 11))
                            .offset(x: area.size.width * 0.334 * shift, y: 13 * distance)
                            .opacity(1 - 0.24 * Double(distance))
                            .onTapGesture { advance(offset == 0 ? 1 : offset) }
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: area.size.width, height: area.size.height)
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 16)
                    .updating($translation) { value, state, _ in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            state = min(115, max(-115, value.translation.width))
                        }
                    }
                    .onEnded { value in
                        let x = value.translation.width
                        if abs(x) > 30 && abs(x) > abs(value.translation.height) { advance(x < 0 ? 1 : -1) }
                    })
            }
            .aspectRatio(1.38, contentMode: .fit)
            .frame(maxWidth: 500)
            HStack(spacing: 6) {
                ForEach(titles.indices, id: \.self) { index in
                    Capsule().fill(index == selection % titles.count ? Color.primary : Color.secondary.opacity(0.32))
                        .frame(width: index == selection % titles.count ? 20 : 5, height: 5)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Suggestions")
        .accessibilityValue("\(titles[selection % titles.count].display), \(selection % titles.count + 1) sur \(titles.count)")
        .accessibilityAdjustableAction { direction in advance(direction == .increment ? 1 : -1) }
    }

    private func advance(_ offset: Int) {
        withAnimation(reduced ? nil : .snappy) { selection = (selection + offset + titles.count) % titles.count }
    }
}

struct BrowsePoster: View {
    @EnvironmentObject private var model: LibraryModel
    let item: TMItem
    let showTorrent: Bool
    var onHide: (() -> Void)? = nil

    var body: some View {
        NavigationLink { DetailView(item: item) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Poster(path: item.poster_path, cornerRadius: 14)
                    .overlay(alignment: .bottomLeading) { CinemaScore(item: item).padding(6) }
                Text(item.display).font(.subheadline.bold()).lineLimit(2).multilineTextAlignment(.leading)
                Text([item.year.map(String.init), item.genre_ids?.first.map(CatalogGenre.name) ?? item.kindLabel]
                    .compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if showTorrent { TorrentIndicator(item: item).font(.caption2) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(model.isWishlisted(item) ? "Retirer des envies" : "Ajouter aux envies", systemImage: "bookmark") {
                model.toggle(item)
            }
            Button("Plus comme ça", systemImage: "sparkles") { Task { await model.suggestSimilar(to: item) } }
            if let onHide { Button("Masquer ce titre", systemImage: "eye.slash", action: onHide) }
        }
    }
}
