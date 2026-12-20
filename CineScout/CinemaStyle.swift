import SwiftUI

enum CinemaPalette {
    static let ink = Color(red: 0.035, green: 0.035, blue: 0.075)
    static let violet = Color(red: 0.53, green: 0.39, blue: 0.98)
    static let coral = Color(red: 0.98, green: 0.43, blue: 0.34)
    static let gold = Color(red: 1, green: 0.77, blue: 0.38)
}

struct CinemaBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: scheme == .dark
                ? [CinemaPalette.ink, Color(red: 0.065, green: 0.055, blue: 0.11), .black]
                : [Color(red: 0.95, green: 0.94, blue: 1), Color(uiColor: .systemGroupedBackground)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

struct CinemaScore: View {
    let item: TMItem

    var body: some View {
        if let score = item.vote_average, score > 0 {
            Label(score.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                .font(.caption.weight(.bold))
                .foregroundStyle(CinemaPalette.gold)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(.black.opacity(0.72), in: Capsule())
                .accessibilityLabel("\(score.formatted(.number.precision(.fractionLength(1)))) sur 10 sur TMDb")
        }
    }
}

struct RouletteEntryCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Roulette").font(.title2.bold())
                Image(systemName: "arrow.up.right").font(.subheadline.bold()).accessibilityHidden(true)
            }
            Text("De 1 à 10 titres au hasard").font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.82))
        }
        .foregroundStyle(.white)
        .padding(.leading, 22)
        .padding(.trailing, dynamicType.isAccessibilitySize ? 22 : 134)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .background(alignment: .trailing) {
            if !dynamicType.isAccessibilitySize {
                RouletteDisc(candidates: [], artwork: [:])
                    .frame(width: 174, height: 174)
                    .rotationEffect(.degrees(-14))
                    .shadow(color: .black.opacity(0.6), radius: 14, y: 7)
                    .offset(x: 48, y: 11)
            }
        }
        .background {
            ZStack {
                LinearGradient(colors: [Color(red: 0.18, green: 0.10, blue: 0.36),
                                        Color(red: 0.32, green: 0.19, blue: 0.65), CinemaPalette.ink],
                               startPoint: .bottomLeading, endPoint: .topTrailing)
                RadialGradient(colors: [Color.pink.opacity(0.46), .clear],
                               center: .bottomTrailing, startRadius: 2, endRadius: 215)
                ForEach(0..<4, id: \.self) { ring in
                    Circle().strokeBorder(.white.opacity(0.12), lineWidth: 0.8)
                        .frame(width: CGFloat(206 + 29 * ring), height: CGFloat(206 + 29 * ring))
                        .offset(x: 14, y: 16)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .clipShape(.rect(cornerRadius: 26))
        .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(.white.opacity(0.18)) }
        .accessibilityElement(children: .combine)
    }
}
