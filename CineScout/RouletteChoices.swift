import SwiftUI

struct RouletteChoices: View {
    @Binding var formats: Set<RouletteFormat>
    @Binding var genres: Set<CatalogGenre>
    @Binding var rule: GenreRule
    @Binding var count: Int
    @State private var editing: Filter?

    private enum Filter: String, Identifiable {
        case formats = "Formats"
        case genres = "Genres"
        var id: String { rawValue }
    }

    private var formatText: String {
        if formats.isEmpty { return "Aucun format" }
        if formats.count == RouletteFormat.allCases.count { return "Tous les formats" }
        return RouletteFormat.allCases.filter(formats.contains).map(\.label).joined(separator: ", ")
    }

    private var genreText: String {
        genres.isEmpty ? "Tous les genres" : CatalogGenre.allCases.filter(genres.contains)
            .map(\.label).joined(separator: rule == .any ? " ou " : " et ")
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nombre de titres").font(.headline)
                Picker("Nombre de titres", selection: $count) {
                    ForEach([1, 3, 5, 10], id: \.self) { value in Text("\(value)").tag(value) }
                }
                .pickerStyle(.segmented)
            }
            .padding(.vertical, 16)
            Divider()
            filterButton(.formats, symbol: "rectangle.stack.fill", tint: .indigo, value: formatText)
            Divider()
            filterButton(.genres, symbol: "theatermasks.fill", tint: .pink, value: genreText)
        }
        .padding(.horizontal, 18)
        .background(Color(uiColor: .secondarySystemGroupedBackground).opacity(0.82), in: .rect(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(.primary.opacity(0.07)) }
        .sheet(item: $editing) { filter in
            NavigationStack {
                List {
                    switch filter {
                    case .formats:
                        Button(formats.count == RouletteFormat.allCases.count ? "Tout désélectionner" : "Tout sélectionner") {
                            formats = formats.count == RouletteFormat.allCases.count ? [] : Set(RouletteFormat.allCases)
                        }
                        ForEach(RouletteFormat.allCases) { format in
                            option(format.label, selected: formats.contains(format)) {
                                if !formats.insert(format).inserted { formats.remove(format) }
                            }
                        }
                    case .genres:
                        Picker("Correspondance", selection: $rule) {
                            ForEach(GenreRule.allCases) { mode in Text(mode.label).tag(mode) }
                        }.pickerStyle(.segmented)
                        option("Tous les genres", selected: genres.isEmpty) { genres.removeAll() }
                        ForEach(CatalogGenre.allCases.filter { $0 != .animation }) { genre in
                            let supported = formats.contains { format in format.kinds.contains { genre.code(for: $0) != nil } }
                            option(genre.label, selected: genres.contains(genre)) {
                                if !genres.insert(genre).inserted { genres.remove(genre) }
                            }
                            .disabled(!supported && !genres.contains(genre))
                        }
                    }
                }
                .navigationTitle(filter.rawValue)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Terminé") { editing = nil } }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func filterButton(_ filter: Filter, symbol: String, tint: Color, value: String) -> some View {
        Button { editing = filter } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.subheadline)
                    .foregroundStyle(.white).frame(width: 32, height: 32)
                    .background(tint.gradient, in: .rect(cornerRadius: 10))
                    .accessibilityHidden(true)
                Text(value).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filter.rawValue)
        .accessibilityValue(value)
    }

    private func option(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct RouletteResults: View {
    @EnvironmentObject private var model: LibraryModel
    let titles: [TMItem]

    var body: some View {
        if let winner = titles.first {
            VStack(spacing: 12) {
                GlassControlGroup {
                    HStack(spacing: 10) {
                        NavigationLink { DetailView(item: winner) } label: {
                            Label("Voir la fiche", systemImage: "info.circle")
                        }
                        .glassButtonStyle()
                        Button { model.toggle(winner) } label: {
                            Image(systemName: model.isWishlisted(winner) ? "bookmark.fill" : "bookmark")
                        }
                        .buttonBorderShape(.circle).glassButtonStyle()
                        .accessibilityLabel(model.isWishlisted(winner) ? "Retirer des envies" : "Ajouter aux envies")
                    }
                    .controlSize(.large)
                }
                TorrentIndicator(item: winner).font(.caption)
            }
            .frame(maxWidth: .infinity)

            if titles.count > 1 {
                Text("Les autres découvertes").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                ForEach(titles.dropFirst(), id: \.key) { item in
                    NavigationLink { DetailView(item: item) } label: { RouletteResultCard(item: item) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}
