import SwiftUI

struct SelectionView: View {
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var offset = 0
    var items: [Suggestion] { Array(room.picks.prefix(10)) }
    var selected: Suggestion? { items.isEmpty ? nil : items[offset % items.count] }

    var body: some View {
        ZStack {
            Color.ink.ignoresSafeArea()
            if let album = selected?.album {
                GeometryReader { geo in
                    Cover(album: album).frame(width: geo.size.width * 1.24)
                        .blur(radius: 64).opacity(0.58).offset(x: -geo.size.width * 0.1, y: -94)
                        .mask(LinearGradient(colors: [.white, .white, .clear], startPoint: .top, endPoint: .bottom))
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform").font(.title2.bold()).foregroundStyle(Color.honey)
                        Text("Sillage").font(.system(size: 30, weight: .black, design: .rounded)).italic().tracking(-1.3)
                        Spacer()
                        RoundButton(title: "Filtres", icon: "slider.horizontal.3", active: room.activeFilter) { room.filters = true }
                        RoundButton(title: "Apple Music", icon: "person.crop.circle", active: room.snapshot.state == .account) { room.account = true }
                    }.padding(.horizontal, 20)
                    HStack {
                        Text("Ta rotation").font(.system(.title, design: .serif, weight: .bold))
                        Spacer()
                        Button { offset = 0; room.shuffle() } label: {
                            Label("Renouveler", systemImage: "shuffle").font(.footnote.weight(.semibold))
                        }.frame(minHeight: 40)
                    }.padding(.horizontal, 21)
                    if let item = selected {
                        hero(item)
                        HStack(spacing: 12) {
                            Button { room.buildTape() } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Image(systemName: "music.note.list").font(.title2).foregroundStyle(Color.honey)
                                    Text("Ma mixtape").font(.headline)
                                    Text("Jusqu’à 10 titres").font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(15)
                                    .background(Color.honey.opacity(0.115), in: RoundedRectangle(cornerRadius: 19))
                            }
                            Button { room.tab = 2 } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Image(systemName: "circle.hexagongrid.fill").font(.title2).foregroundStyle(.mint)
                                    Text("Les univers").font(.headline)
                                    Text("\(room.guides.count) scènes musicales").font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(15)
                                    .background(Color.mint.opacity(0.1), in: RoundedRectangle(cornerRadius: 19))
                            }
                        }.buttonStyle(.plain).padding(.horizontal, 20)
                        let other = room.picks.filter { $0.id != item.id }
                        let close = other.filter { $0.album.relatedTo != nil || $0.album.personal == true || $0.reason.contains("comme ") }
                        Rail(title: "À partir de tes goûts", albums: Array(close.prefix(10).map(\.album)))
                        let unused = other.filter { choice in !close.prefix(10).contains { $0.id == choice.id } }
                        Rail(title: "Hors de tes habitudes", albums: Array(unused.filter { $0.album.review == nil && !room.artists.contains($0.album.artist) }.prefix(12).map(\.album)))
                        Rail(title: "Le choix de la presse", albums: Array(unused.filter { $0.album.review != nil }.prefix(10).map(\.album)))
                    } else {
                        ContentUnavailableView {
                            Label("Aucun disque pour ces choix", systemImage: "opticaldisc")
                        } description: { Text("Modifie les filtres ou tes artistes masqués.") } actions: {
                            Button("Modifier les filtres") { room.filters = true }
                        }
                    }
                    if room.snapshot.state == .guest || room.snapshot.state == .blocked {
                        Button { room.account = true } label: {
                            Label("Personnaliser avec Apple Music", systemImage: "music.note")
                                .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 48).frosted()
                        }.padding(.horizontal, 21)
                    }
                    if let note = room.catalogNote { Text(note).font(.footnote).foregroundStyle(.secondary).padding(.horizontal) }
                    if room.updating { ProgressView("D’autres découvertes arrivent…").font(.caption).padding(.horizontal) }
                }.padding(.top, 12).padding(.bottom, 30)
            }.frame(maxWidth: 650).refreshable { room.reload(); room.shuffle(); offset = 0 }
        }.onChange(of: room.filter) { _,_ in offset = 0 }
    }

    private func hero(_ item: Suggestion) -> some View {
        let album = item.album
        return VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                Cover(album: album, radius: 0).id(album.id)
                LinearGradient(stops: [.init(color: .clear, location: 0.31), .init(color: .black.opacity(0.18), location: 0.52), .init(color: .black.opacity(0.97), location: 1)], startPoint: .top, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(String(format: "%02d / %02d", offset % max(1,items.count) + 1, items.count))
                            .font(.caption.monospacedDigit().bold()).padding(.horizontal, 13).frame(height: 34)
                            .background(.black.opacity(0.54), in: Capsule())
                        Spacer()
                        RoundButton(title: "Suivant", icon: "arrow.right") { move(1) }
                    }
                    Spacer()
                    Text(album.title).font(.system(size: 34, weight: .bold, design: .rounded)).tracking(-1)
                        .lineLimit(2).minimumScaleFactor(0.63)
                    Text(album.artist + (album.year.map { "  ·  " + String($0) } ?? "")).font(.headline).lineLimit(1)
                    Label(item.reason, systemImage: "sparkles").font(.footnote.weight(.medium)).foregroundStyle(Color.honey).lineLimit(2)
                }.padding(18)
            }.aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.17)))
                .contentShape(Rectangle()).onTapGesture { room.detail = album }
                .accessibilityAction(named: "Ouvrir l’album") { room.detail = album }
                .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { v in
                    if abs(v.translation.width) > max(45, abs(v.translation.height)) { move(v.translation.width < 0 ? 1 : -1) }
                }).albumMenu(album)
            HStack(spacing: 12) {
                RoundButton(title: "Donner mon avis", icon: "star") { room.pendingOpinion = album }
                GoldenButton(title: "Découvrir", icon: "headphones") { room.detail = album }
                RoundButton(title: "À écouter", icon: "bookmark") { room.save(album) }
                Menu {
                    Button("Déjà écouté", systemImage: "checkmark.circle") { room.review(album, stars: nil, note: "", date: .now) }
                    Button("Plus comme ça", systemImage: "waveform") { room.tab = 1; room.find(album.artist, similar: true) }
                    Button("Masquer ce disque", systemImage: "eye.slash") { room.hide(album) }
                    Button("Masquer " + album.artist, systemImage: "person.crop.circle.badge.minus", role: .destructive) { room.mute(album.artist) }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 46).frosted() }.accessibilityLabel("Autres actions")
            }.padding(.top, 15)
        }.padding(.horizontal, 20)
    }
    private func move(_ step: Int) {
        guard !items.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { offset = (offset + step + items.count) % items.count }
    }
}
