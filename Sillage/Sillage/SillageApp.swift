import SwiftUI

@main
struct SillageApp: App {
    @StateObject private var room = ListeningRoom()
    var body: some Scene {
        WindowGroup {
            MusicRoot().environmentObject(room).task { room.start() }
        }
    }
}

struct MusicRoot: View {
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        TabView(selection: $room.tab) {
            SelectionView().tag(0).tabItem { Label("Sélection", systemImage: "opticaldisc.fill") }
            ArtistsView().tag(1).tabItem { Label("Artistes", systemImage: "person.2.fill") }
            PressView().tag(2).tabItem { Label("Presse", systemImage: "newspaper.fill") }
            ShelfView().tag(3).tabItem { Label("À écouter", systemImage: "bookmark.fill") }
        }
        .sheet(item: $room.detail) { album in AlbumView(album: album) }
        .sheet(isPresented: $room.account) { AccountView() }
        .sheet(isPresented: $room.filters) { TasteView() }
        .tint(.honey)
        .preferredColorScheme(.dark)
    }
}

extension Color {
    static let honey = Color(red: 1, green: 0.74, blue: 0.43)
    static let ink = Color(red: 0.044, green: 0.039, blue: 0.067)
}

extension View {
    @ViewBuilder func frosted() -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            self.background(.thinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.19)))
        }
    }
    func kicker() -> some View {
        self.font(.caption2.weight(.heavy)).tracking(1.7).foregroundStyle(Color.honey)
    }
    func roomSurface() -> some View {
        self.frame(maxWidth: 700).frame(maxWidth: .infinity)
            .background(LinearGradient(colors: [Color(red: 0.19, green: 0.117, blue: 0.17), .ink, .ink],
                                       startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
    }
}

struct RoundButton: View {
    let title: String
    let icon: String
    var active = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? Color.honey : Color.white)
                .frame(width: 46, height: 46).contentShape(Circle())
        }
        .buttonStyle(.plain).frosted().accessibilityLabel(title)
    }
}
struct GoldenButton: View {
    let title: String
    var icon: String?
    var progress = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if progress { ProgressView().tint(.black) }
                else if let icon { Image(systemName: icon) }
                Text(title).lineLimit(2).minimumScaleFactor(0.83)
            }
            .font(.subheadline.bold()).foregroundStyle(Color.ink)
            .padding(.horizontal, 18).frame(minHeight: 48)
            .frame(maxWidth: .infinity)
            .background(Color.honey.gradient, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.24)))
        }.buttonStyle(.plain).disabled(progress)
    }
}

struct Cover: View {
    let album: Record
    var radius: CGFloat = 9
    var body: some View {
        ZStack {
            LinearGradient(colors: [.purple.opacity(0.8), .orange.opacity(0.55), .ink],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
            Image(systemName: "waveform").font(.title2).foregroundStyle(.white.opacity(0.76))
            AsyncImage(url: album.art) { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.13)))
        .accessibilityHidden(true)
    }
}

struct Turntable: View {
    let album: Record
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var entered = false
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width * 0.746, proxy.size.height)
            let slip = (proxy.size.width - side) / 2
            ZStack {
                ZStack {
                    Circle().fill(AngularGradient(colors: [.black, .white.opacity(0.30), .black, .black,
                                                            .white.opacity(0.28), .black, .black], center: .center))
                        .background(.black, in: Circle())
                    Canvas { ctx, size in
                        for i in 1...58 {
                            let inset = size.width * (0.008 + CGFloat(i) * 0.0058)
                            let path = Path(ellipseIn: CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset))
                            ctx.stroke(path, with: .color(.white.opacity(i % 9 == 0 ? 0.26 : 0.085)), lineWidth: 0.6)
                        }
                    }
                    Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1)
                    Circle().fill(Color.honey.gradient).frame(width: side * 0.30)
                    Image(systemName: "waveform").foregroundStyle(Color.ink).offset(y: -side * 0.075)
                    Circle().fill(.black).frame(width: side * 0.029)
                }
                .frame(width: side * 0.97, height: side * 0.97)
                .rotationEffect(.degrees(entered || reduceMotion ? 0 : -62))
                .offset(x: entered || reduceMotion ? slip : -slip)
                Cover(album: album, radius: 11)
                    .frame(width: side, height: side)
                    .shadow(color: .black.opacity(0.5), radius: 18, y: 12)
                    .offset(x: -slip)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1.34, contentMode: .fit)
        .onAppear { withAnimation(.spring(duration: 0.82, bounce: 0.12)) { entered = true } }
        .accessibilityHidden(true)
    }
}

struct SmallRecord: View {
    let album: Record
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        Button { room.detail = album } label: {
            VStack(alignment: .leading, spacing: 5) {
                Cover(album: album).frame(width: 141, height: 141).padding(.bottom, 4)
                Text(album.title).font(.subheadline.bold()).lineLimit(1)
                Text(album.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }.frame(width: 141, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct Rail: View {
    let title: String
    let albums: [Record]
    var body: some View {
        if !albums.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                Text(title).font(.title3.bold()).padding(.horizontal, 22)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(albums) { SmallRecord(album: $0) }
                    }.padding(.horizontal, 22)
                }.scrollIndicators(.hidden)
            }
        }
    }
}

struct RecordLine: View {
    let album: Record
    var showPress = false
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        Button { room.detail = album } label: {
            HStack(spacing: 14) {
                Cover(album: album).frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(album.title).font(.headline).lineLimit(2)
                    Text(album.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    if showPress, let review = album.review {
                        Text("Pitchfork  ·  " + review.label).font(.caption.bold()).foregroundStyle(Color.honey)
                        if let rating = review.readerLabel { Text(rating).font(.caption2).foregroundStyle(.secondary) }
                    } else if room.known(album) {
                        Label("Déjà connu", systemImage: "checkmark.circle").font(.caption).foregroundStyle(Color.honey)
                    } else {
                        Text(album.genre).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct PageTitle: View {
    let tag: String
    let title: String
    @EnvironmentObject private var room: ListeningRoom
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text(tag.uppercased()).kicker()
                Text(title).font(.system(.largeTitle, design: .rounded, weight: .bold))
            }
            Spacer()
            RoundButton(title: "Mon compte", icon: "person.crop.circle", active: room.snapshot.state == .account) { room.account = true }
        }
    }
}
