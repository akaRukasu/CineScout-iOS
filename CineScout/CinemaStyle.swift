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
