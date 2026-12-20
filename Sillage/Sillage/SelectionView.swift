import SwiftUI

struct SelectionView: View {
    @EnvironmentObject private var room: ListeningRoom
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var offset = 0
    var items: [Suggestion] { Array(room.picks.prefix(10)) }
    var selected: Suggestion? { items.isEmpty ? nil : items[offset % items.count] }

    @EnvironmentObject private var studio: PlaylistStudio
    var body: some View {
        ZStack {
            Color.ink.ignoresSafeArea()
            if let album = selected?.album {
                GeometryReader { geo in
                    Cover(album: album).frame(width: geo.size.width * 1.25)
                        .blur(radius: 66).opacity(0.65).offset(x: -geo.size.width * 0.1, y: -70)
                        .mask(LinearGradient(colors: [.white, .white, .clear], startPoint: .top, endPoint: .bottom))
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 21) {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform").font(.title2.bold()).foregroundStyle(Color.honey)
                        Text("Sillage").font(.system(size: 32, weight: .black, design: .rounded)).italic().tracking(-1.3)
                        Spacer()
                        RoundButton(title: "Filtres", icon: "slider.horizontal.3", active: room.activeFilter) { room.filters = true }
                        RoundButton(title: "Apple Music", icon: "person.crop.circle", active: room.snapshot.state == .account) { room.account = true }
                    }.padding(.horizontal, 20)
                    if let item = selected {
                        hero(item)
                    } else {
                        ContentUnavailableView {
                            Label("Aucun disque pour ces choix", systemImage: "opticaldisc")
                        } description: { Text("Modifie tes filtres ou tes artistes masqués.") } actions: {
                            Button("Modifier les filtres") { room.filters = true }
                        }
                    }
                    MixShelf(title:"Les mixes pour toi",lists: studio.feature)
                    HStack(spacing:12) {
                        shortcut("Mixtape", "music.note.list", .honey) { room.buildTape() }
                            .disabled(room.picks.isEmpty)
                        shortcut("La presse","newspaper",.mint) { room.tab = 1; room.pressVisible = true }
                        shortcut("Univers","circle.hexagongrid",.purple) { room.tab = 3 }
                    }.padding(.horizontal,20)
                    let other = room.picks.filter { $0.id != selected?.id }
                    let close = other.filter { $0.album.relatedTo != nil || $0.album.personal == true || $0.reason.contains("comme ") }
                    Rail(title: "À partir de tes goûts", albums: Array(close.prefix(10).map(\.album)))
                    let unused = other.filter { choice in !close.prefix(10).contains { $0.id == choice.id } }
                    let known = Set(room.artists.map(\.key))
                    Rail(title: "Hors de tes habitudes", albums: Array(unused.filter { $0.album.review == nil && !known.contains($0.album.artist.key) }.prefix(12).map(\.album)))
                    Rail(title: "Le choix de la presse", albums: Array(unused.filter { $0.album.review != nil }.prefix(10).map(\.album)))
                    if room.snapshot.state == .guest || room.snapshot.state == .blocked {
                        Button { room.account = true } label: {
                            Label("Personnaliser avec Apple Music", systemImage: "music.note")
                                .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 48).frosted()
                        }.padding(.horizontal,21)
                    }
                    if let note = room.catalogNote { Text(note).font(.footnote).foregroundStyle(.secondary).padding(.horizontal) }
                    if room.updating { ProgressView("D’autres découvertes arrivent…").font(.caption).padding(.horizontal) }
                }.padding(.top, 12).padding(.bottom, 30)
            }.frame(maxWidth: 650).refreshable { room.reload(); room.shuffle(); studio.reroll(); offset = 0 }
        }.onChange(of: room.filter) { _,_ in offset = 0 }
    }
    private func shortcut(_ label: String, _ symbol: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing:8) {
                Image(systemName:symbol).font(.title3.weight(.medium)).foregroundStyle(color)
                Text(label).font(.caption.bold())
            }.frame(maxWidth:.infinity,minHeight:77)
                .background(color.opacity(0.115),in:RoundedRectangle(cornerRadius:20))
        }.buttonStyle(.plain)
    }

    private func hero(_ item: Suggestion) -> some View {
        let album = item.album
        return VStack(alignment:.leading,spacing:13) {
            HStack {
                Text("DISQUE EN ROTATION").kicker()
                Spacer()
                Text(String(format:"%02d / %02d",offset % max(1,items.count) + 1,items.count)).font(.caption.monospacedDigit().bold()).foregroundStyle(.secondary)
                Button { offset = 0; room.shuffle() } label: {
                    Image(systemName:"shuffle").frame(width:35,height:34)
                }.accessibilityLabel("Renouveler les albums")
            }
            ZStack {
                Canvas { context,size in
                    for i in 0..<18 {
                        let top = size.height * (0.28 + 0.0105 * CGFloat(i))
                        var path = Path()
                        path.move(to:CGPoint(x:4,y:top))
                        path.addCurve(to: CGPoint(x:size.width - 4,y:top + size.height * 0.22),
                                      control1:CGPoint(x:size.width * 0.36,y:size.height * 1.18),
                                      control2:CGPoint(x:size.width * 0.68,y:-size.height * 0.2))
                        context.stroke(path,with:.color(Color.honey.opacity(0.15)),lineWidth:0.6)
                    }
                }
                GeometryReader { proxy in
                    let side = proxy.size.height
                    let width = proxy.size.width
                    ZStack {
                        if items.count > 1 {
                            ForEach([-1,1],id:\.self) { direction in
                                let i = (offset + direction + items.count) % items.count
                                Button { move(direction) } label: {
                                    Cover(album:items[i].album,radius:12).frame(width:side*0.67,height:side*0.67)
                                        .overlay(.black.opacity(0.26),in:RoundedRectangle(cornerRadius:12))
                                        .rotationEffect(.degrees(Double(direction)*12))
                                }.buttonStyle(.plain).offset(x:CGFloat(direction)*width*0.26,y:6)
                                    .accessibilityLabel(direction == 1 ? "Album suivant" : "Album précédent")
                            }
                        }
                        Button { room.detail = album } label: {
                            Cover(album:album,radius:15).frame(width:side,height:side)
                                .shadow(color:.black.opacity(0.55),radius:16,y:8).id(album.id)
                        }.buttonStyle(.plain).accessibilityLabel("Découvrir " + album.title)
                    }.frame(width:width,height:side)
                }
            }.aspectRatio(1.70,contentMode:.fit)
                .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { v in
                    if abs(v.translation.width) > max(45,abs(v.translation.height)) { move(v.translation.width < 0 ? 1 : -1) }
                })
            HStack {
                VStack(alignment:.leading,spacing:4) {
                    Text(album.title).font(.system(size:30,weight:.bold,design:.rounded)).tracking(-0.9).minimumScaleFactor(0.7).lineLimit(2)
                    Text(album.artist + (album.year.map { "  ·  " + String($0) } ?? "")).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Menu {
                    Button("Déjà écouté",systemImage:"checkmark.circle") { room.review(album,stars:nil,note:"",date:.now) }
                    Button("Plus comme ça",systemImage:"waveform") { room.openNeighbors = true; room.tab = 1; room.find(album.artist,similar:true) }
                    Button("Ma radio d’artiste",systemImage:"music.note.list") {
                        studio.showing = studio.draft(name:"Autour de " + album.artist,rule:MixRule(artists:[album.artist]),color:2)
                    }
                    Button("Masquer ce disque",systemImage:"eye.slash") { room.hide(album) }
                    Button("Masquer " + album.artist,systemImage:"person.crop.circle.badge.minus",role:.destructive) { room.mute(album.artist) }
                } label: { Image(systemName:"ellipsis").frame(width:44,height:44).frosted() }.accessibilityLabel("Plus d’actions")
            }.padding(.top,4)
            Label(item.reason,systemImage:"sparkles").font(.footnote.weight(.medium)).foregroundStyle(Color.honey).lineLimit(2)
            HStack(spacing:12) {
                RoundButton(title:"Donner mon avis",icon:"star") { room.pendingOpinion = album }
                GoldenButton(title:"Découvrir le disque",icon:"headphones") { room.detail = album }
                RoundButton(title:"À écouter",icon:"bookmark") { room.save(album) }
            }
        }.padding(.horizontal,20)
    }
    private func move(_ step: Int) {
        guard !items.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { offset = (offset + step + items.count) % items.count }
    }
}
