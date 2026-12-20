import SwiftUI

enum Paint {
    static let sets: [[Color]] = [
        [Color(red:0.22,green:0.12,blue:0.67), Color(red:0.74,green:0.54,blue:1), .mint],
        [Color(red:0.4,green:0.035,blue:0.12), .orange, .pink],
        [Color(red:0.02,green:0.25,blue:0.3), .mint, Color.honey],
        [Color(red:0.07,green:0.12,blue:0.39), .blue, .cyan],
        [Color(red:0.38,green:0.08,blue:0.36), .pink, .orange],
        [Color(red:0.13,green:0.24,blue:0.09), .green, Color.honey]
    ]
    static func colors(_ id: Int) -> [Color] { sets[id % sets.count] }
}

struct Jacket: View {
    let url: URL?
    var radius: CGFloat = 9
    var body: some View {
        Color.white.opacity(0.08).aspectRatio(1, contentMode: .fit)
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { Image(systemName: "music.note").foregroundStyle(.secondary) }
                }
            }.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.15)))
            .accessibilityHidden(true)
    }
}

struct MixArt: View {
    let list: StudioList
    var radius: CGFloat = 17
    var body: some View {
        let c = Paint.colors(list.color)
        LinearGradient(colors: [c[1],c[0],.black], startPoint: .topLeading, endPoint: .bottomTrailing)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let size = geo.size.width
                    let covers = distinct()
                    ZStack {
                        ForEach(0..<15, id: \.self) { i in
                            Ellipse().stroke(c[2].opacity(0.42), lineWidth: 0.8)
                                .frame(width: size * (0.50 + Double(i) * 0.06), height: size * 0.88)
                                .rotationEffect(.degrees(Double(i) * 5 + 13))
                        }
                        if covers.isEmpty {
                            Image(systemName: list.smart ? "wand.and.stars" : "music.note.list")
                                .font(.system(size: size * 0.37, weight: .medium)).shadow(radius: 3)
                        } else {
                            ForEach(Array(covers.indices.reversed()), id: \.self) { i in
                                Jacket(url: covers[i], radius: size * 0.04)
                                    .frame(width: size * 0.67, height: size * 0.67)
                                    .shadow(color: .black.opacity(0.4), radius: size * 0.048, y: size * 0.03)
                                    .rotationEffect(.degrees(-11 + Double(i) * 13))
                                    .offset(x: size * (Double(i) - Double(covers.count-1)/2) * 0.11, y: -size * Double(i) * 0.022)
                            }
                        }
                    }.frame(width: size, height: size)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.15)))
            .accessibilityHidden(true)
    }
    private func distinct() -> [URL] {
        var seen = Set<URL>()
        return Array(list.tracks.compactMap(\.cover).filter { seen.insert($0).inserted }.prefix(3))
    }
}

struct MixShelf: View {
    let title: String
    let lists: [StudioList]
    @EnvironmentObject private var studio: PlaylistStudio
    var body: some View {
        if !lists.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text(title).font(.title3.bold())
                    Spacer()
                    Button { studio.reroll() } label: { Image(systemName: "shuffle").frame(width: 42, height: 36) }.accessibilityLabel("Varier les playlists")
                }.padding(.horizontal, 20)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(lists) { list in
                            Button { studio.showing = list } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    MixArt(list: list).frame(width: 144, height: 144).padding(.bottom, 5)
                                    Text(list.name).font(.subheadline.bold()).lineLimit(2)
                                    Text(list.info).font(.caption).foregroundStyle(.secondary)
                                }.frame(width: 144, alignment: .leading)
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 20)
                }.scrollIndicators(.hidden)
            }
        }
    }
}

struct MixLine: View {
    let item: StudioList
    var body: some View {
        HStack(spacing: 14) {
            MixArt(list: item, radius: 11).frame(width: 68, height: 68)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.name).font(.headline).lineLimit(2)
                HStack(spacing: 5) {
                    if item.pinned { Image(systemName: "pin.fill") }
                    if item.smart { Image(systemName: "wand.and.stars").foregroundStyle(Color.honey) }
                    if item.linkedID != nil { Image(systemName: "music.note") }
                    Text(item.info)
                }.font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.contentShape(Rectangle())
    }
}

struct SongLine: View {
    let track: MixTrack
    var body: some View {
        HStack(spacing: 11) {
            Jacket(url: track.cover, radius: 8).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.subheadline.bold()).lineLimit(2)
                Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if track.explicit == true { Image(systemName: "e.square.fill").font(.caption).foregroundStyle(.secondary) }
            Text(track.time).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }.contentShape(Rectangle())
    }
}
