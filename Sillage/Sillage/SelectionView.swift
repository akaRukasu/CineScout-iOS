import SwiftUI

struct SelectionView: View {
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var offset = 0
    var items: [Suggestion] { Array(room.picks.prefix(10)) }
    var selected: Suggestion? { items.isEmpty ? nil : items[offset % max(1, items.count)] }

    var body: some View {
        ZStack {
            Color.ink.ignoresSafeArea()
            if let album = selected?.album {
                GeometryReader { proxy in
                    Cover(album: album).frame(width: proxy.size.width * 1.15)
                        .blur(radius: 66).opacity(0.65)
                        .offset(x: -proxy.size.width * 0.075, y: -70)
                        .mask(LinearGradient(colors: [.white, .white, .clear], startPoint: .top, endPoint: .bottom))
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            ScrollView {
                VStack(spacing: 24) {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform").font(.title2.bold()).foregroundStyle(Color.honey)
                        Text("Sillage").font(.system(size: 30, weight: .black, design: .rounded)).italic().tracking(-1.3)
                        Spacer()
                        RoundButton(title: "Filtrer", icon: "slider.horizontal.3", active: room.activeFilter) { room.filters = true }
                        RoundButton(title: "Mon compte Apple Music", icon: "person.crop.circle", active: room.snapshot.state == .account) { room.account = true }
                    }.padding(.horizontal, 22)
                    if let item = selected {
                        hero(item)
                    } else {
                        ContentUnavailableView {
                            Label("Le bac est vide", systemImage: "opticaldisc")
                        } description: {
                            Text("Change de genres ou réaffiche les albums masqués dans ton profil.")
                        } actions: {
                            Button("Modifier les filtres") { room.filters = true }
                        }
                    }
                    if room.snapshot.state == .guest || room.snapshot.state == .blocked {
                        Button { room.account = true } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "music.note").font(.title3.bold())
                                    .frame(width: 38, height: 38)
                                    .background(LinearGradient(colors: [.pink, .red], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Relier Apple Music").font(.subheadline.bold())
                                    Text("Des idées à partir de tes écoutes").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                            }.padding(15)
                            .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 20))
                        }.buttonStyle(.plain).padding(.horizontal, 22)
                    }
                    if let note = room.catalogNote {
                        Text(note).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
                    }
                    let remaining = room.picks.filter { $0.id != selected?.id }
                    Rail(title: "Pour aller plus loin", albums: Array(remaining.filter { $0.album.review == nil }.prefix(12).map(\.album)))
                    Rail(title: "Repérés par la presse", albums: Array(remaining.map(\.album).filter { $0.review != nil }.prefix(10)))
                    if room.updating { ProgressView("Mise à jour des sélections…").font(.caption) }
                }.padding(.top, 12).padding(.bottom, 30)
            }
            .frame(maxWidth: 650)
            .refreshable { room.reload(); room.shuffle(); offset = 0 }
        }
        .onChange(of: room.genres) { _,_ in offset = 0 }
    }

    private func hero(_ item: Suggestion) -> some View {
        let album = item.album
        return VStack(spacing: 0) {
            HStack {
                Text("DISQUE À DÉCOUVRIR").kicker()
                Spacer()
                Text(String(format: "%02d  /  %02d", offset % max(1, items.count) + 1, items.count))
                    .font(.caption.monospacedDigit().weight(.medium)).foregroundStyle(.secondary)
            }.padding(.bottom, 14)
            Button { room.detail = album } label: { Turntable(album: album).id(album.id) }
                .buttonStyle(.plain).accessibilityLabel("Découvrir " + album.title)
                .accessibilityHint("Balaye vers la gauche ou la droite pour changer d’album.")
                .accessibilityAdjustableAction { direction in move(direction == .increment ? 1 : -1) }
                .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
                    if abs(value.translation.width) > max(45, abs(value.translation.height)) {
                        move(value.translation.width < 0 ? 1 : -1)
                    }
                })
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(album.title).font(.system(size: 34, weight: .bold, design: .rounded)).tracking(-1.1)
                        .lineLimit(2).minimumScaleFactor(0.68)
                    Text(album.artist).font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.78)).lineLimit(2)
                }
                Spacer(minLength: 0)
                RoundButton(title: "Album suivant", icon: "forward.end.fill") { move(1) }
            }.padding(.top, 21)
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                Text(item.reason).lineLimit(2)
                Spacer(minLength: 0)
            }.font(.subheadline.weight(.medium)).foregroundStyle(Color.honey).padding(.top, 10)
            HStack(spacing: 13) {
                RoundButton(title: "Nouvelle sélection", icon: "shuffle") {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.35)) { offset = 0; room.shuffle() }
                }
                GoldenButton(title: "Découvrir l’album", icon: "opticaldisc") { room.detail = album }
                RoundButton(title: "Garder pour plus tard", icon: "bookmark") { room.save(album) }
            }.padding(.top, 22)
        }.padding(.horizontal, 22)
    }

    func move(_ step: Int) {
        guard !items.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            offset = (offset + step + items.count) % items.count
        }
    }
}
