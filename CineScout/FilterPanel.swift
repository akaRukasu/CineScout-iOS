import SwiftUI

struct FilterPanel: View {
    @EnvironmentObject private var model: LibraryModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var draft: BrowseFilters
    @State private var removing = false
    @State private var providers: [WatchProvider] = []
    @State private var providerError: String?
    @State private var retry = 0
    let apply: (BrowseFilters) -> Void

    init(initial: BrowseFilters, apply: @escaping (BrowseFilters) -> Void) {
        _draft = State(initialValue: initial)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    genres
                    Divider()
                    period
                    Divider()
                    quality
                    Divider()
                    availability
                }
                .padding(20).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .background { CinemaBackground() }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Filtres · " + draft.kind.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Effacer") { draft = BrowseFilters(kind: draft.kind); removing = false }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    apply(draft)
                    dismiss()
                } label: {
                    Text("Afficher les résultats").font(.headline)
                        .foregroundStyle(scheme == .dark ? Color.black : Color.white)
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .disabled(!draft.validYears)
                .controlSize(.large).glassButtonStyle(prominent: true)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(.regularMaterial)
            }
        }
        .presentationDetents([.large])
    }

    private var genres: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Genres").font(.title2.bold())
                Spacer()
                Text("\(CatalogGenre.choices(draft.kind).count) genres").font(.footnote).foregroundStyle(.secondary)
            }
            Picker("Sélection", selection: $removing) {
                Text("Inclure (\(draft.included.count))").tag(false)
                Text("Exclure (\(draft.excluded.count))").tag(true)
            }.pickerStyle(.segmented)
            if !removing {
                Picker("Combinaison", selection: $draft.rule) {
                    ForEach(GenreRule.allCases) { mode in Text(mode.label).tag(mode) }
                }.pickerStyle(.segmented)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 139), spacing: 9)], spacing: 9) {
                ForEach(CatalogGenre.choices(draft.kind), id: \.self) { id in
                    genreTile(id)
                }
            }
            Text(removing ? "Un titre avec l’un des genres exclus est écarté."
                 : draft.rule == .all ? "Chaque titre doit réunir tous les genres choisis."
                 : "Un seul des genres choisis suffit.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func genreTile(_ id: Int) -> some View {
        let positive = draft.included.contains(id)
        let negative = draft.excluded.contains(id)
        let highlight = negative ? Color.red : Color.accentColor
        return Button {
            draft.toggle(id, excluding: removing)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: positive ? "checkmark.circle.fill" : negative ? "minus.circle.fill" : "circle")
                    .foregroundStyle(positive || negative ? highlight : .secondary.opacity(0.55))
                Text(CatalogGenre.name(id)).font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.leading).minimumScaleFactor(0.88)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(positive || negative ? highlight.opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground),
                        in: .rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(highlight.opacity(positive || negative ? 0.6 : 0)) }
        }
        .buttonStyle(.plain)
        .accessibilityValue(positive ? "Inclus" : negative ? "Exclu" : "Indifférent")
    }

    private var period: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Époque et langue").font(.title3.bold())
            ScrollView(.horizontal) {
                HStack {
                    ForEach([1980, 1990, 2000, 2010, 2020], id: \.self) { year in
                        Button("Années " + String(year)) {
                            draft.minYear = String(year)
                            draft.maxYear = String(year + 9)
                        }.glassButtonStyle()
                    }
                }
            }.scrollIndicators(.hidden)
            HStack {
                TextField("De", text: $draft.minYear).accessibilityLabel("Année de début")
                Text("–")
                TextField("À", text: $draft.maxYear).accessibilityLabel("Année de fin")
            }.keyboardType(.numberPad).textFieldStyle(.roundedBorder)
            if !draft.validYears { Text("Choisis des années entre 1874 et 2100, dans l’ordre.").foregroundStyle(.orange) }
            LabeledContent("Langue originale") {
                Picker("Langue originale", selection: $draft.language) {
                    ForEach(BrowseFilters.languages, id: \.0) { entry in Text(entry.1).tag(entry.0) }
                }.labelsHidden()
            }
            if draft.kind == .movie {
                LabeledContent("Durée maximale") {
                    Picker("Durée maximale", selection: $draft.maxRuntime) {
                        Text("Toutes").tag(0)
                        ForEach([60, 90, 105, 120, 150, 180], id: \.self) { minutes in Text("\(minutes) min").tag(minutes) }
                    }.labelsHidden()
                }
            }
        }
    }

    private var quality: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Avis du public").font(.title3.bold())
            LabeledContent("Note minimale", value: draft.rating == 0 ? "Toutes" : draft.rating.formatted() + "/10")
            Slider(value: $draft.rating, in: 0...10, step: 0.5).accessibilityLabel("Note minimale")
            LabeledContent("Nombre de votes") {
                Picker("Nombre minimal de votes", selection: $draft.votes) {
                    Text("Tous").tag(0)
                    ForEach([20, 50, 100, 500, 1000, 5000], id: \.self) { value in Text("≥ \(value)").tag(value) }
                }.labelsHidden()
            }
        }
    }

    private var availability: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("En streaming en France", isOn: $draft.streaming)
                .font(.headline)
                .onChange(of: draft.streaming) { _, enabled in if !enabled { draft.providers.removeAll() } }
            if draft.streaming {
                Text("Sur au moins une des plateformes choisies. Sans sélection, toutes sont acceptées.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let providerError {
                    Button(providerError + " Réessayer") { retry += 1 }.font(.footnote)
                } else if providers.isEmpty {
                    ProgressView("Plateformes…")
                }
                ForEach(providers) { provider in
                    Button {
                        if !draft.providers.insert(provider.id).inserted { draft.providers.remove(provider.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Poster(path: provider.logo_path, cornerRadius: 8, ratio: 1).frame(width: 32)
                            Text(provider.provider_name).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: draft.providers.contains(provider.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Text("Abonnements et offres gratuites, avec ou sans publicité. JustWatch via TMDb.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .task(id: draft.streaming ? retry : -1) {
            guard draft.streaming, providers.isEmpty else { return }
            providerError = nil
            do {
                let response: WatchProviderDirectory = try await model.catalog(TMDbCatalog.providers(draft.kind))
                try Task.checkCancellation()
                var seen = Set<Int>()
                providers = response.results.filter { seen.insert($0.id).inserted }.sorted {
                    ($0.display_priority ?? 999) < ($1.display_priority ?? 999)
                }
                if providers.isEmpty { providerError = "Aucune plateforme." }
            } catch { if !Task.isCancelled { providerError = "Plateformes indisponibles." } }
        }
    }
}
