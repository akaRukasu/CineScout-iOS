import SwiftUI

enum RoulettePhase: Equatable {
    case idle
    case preparing
    case spinning(Date)
    case revealed
}

struct RouletteStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let candidates: [TMItem]
    let winner: TMItem?
    let phase: RoulettePhase
    let status: String
    @State private var artwork: [String: UIImage] = [:]

    private var paths: [String] {
        Array(Set(candidates.prefix(Roulette.Spin.sectorCount).compactMap(\.poster_path))).sorted()
    }

    private var spin: Roulette.Spin {
        let index = candidates.firstIndex { $0.key == winner?.key } ?? 0
        return Roulette.Spin(winningIndex: index)
    }

    private var running: Bool {
        if case .spinning = phase { return !reduceMotion }
        return false
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let diameter = proxy.size.width
                let disc = RouletteDisc(candidates: candidates, artwork: artwork).drawingGroup()
                let motion = spin
                ZStack {
                    Circle().fill(CinemaPalette.violet.opacity(0.28))
                        .blur(radius: 32)
                    TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !running)) { context in
                        disc.rotationEffect(.degrees(angle(at: context.date, motion: motion)))
                            .transaction { $0.animation = nil }
                    }
                    .shadow(color: .black.opacity(0.32), radius: 14, y: 8)
                    if phase == .revealed, let winner {
                        Circle().fill(.black.opacity(0.52))
                        winningPoster(winner, diameter: diameter)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.65).combined(with: .opacity))
                    }
                }
                .overlay(alignment: .top) {
                    if phase != .revealed {
                        WheelPointer()
                            .frame(width: diameter * 0.096, height: diameter * 0.108)
                            .offset(y: -diameter * 0.032)
                    }
                }
                .accessibilityHidden(true)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 350)
            .padding(.top, 12)
            .padding(.horizontal, 12)

            if phase == .revealed, let winner {
                VStack(spacing: 6) {
                    Text(winner.display).font(.title2.bold()).multilineTextAlignment(.center)
                    HStack(spacing: 8) {
                        CinemaScore(item: winner)
                        Text([winner.kindLabel, winner.year.map(String.init)].compactMap { $0 }.joined(separator: " · "))
                            .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            } else {
                HStack(spacing: 8) {
                    if phase == .preparing { ProgressView().controlSize(.small) }
                    Text(status).font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
                }
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: paths) { await loadArtwork(paths) }
        .sensoryFeedback(.success, trigger: phase) { _, new in new == .revealed }
    }

    private func angle(at now: Date, motion: Roulette.Spin) -> Double {
        switch phase {
        case .idle, .preparing: return 0
        case .spinning(let start): return reduceMotion ? 0 : motion.angle(elapsed: now.timeIntervalSince(start))
        case .revealed: return motion.destination
        }
    }

    private func winningPoster(_ item: TMItem, diameter: CGFloat) -> some View {
        let width = diameter * 0.49
        return Group {
            if let path = item.poster_path, let image = artwork[path] {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Poster(path: item.poster_path, cornerRadius: 0)
            }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(.rect(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(WheelMetal.gold, lineWidth: 2) }
        .shadow(color: .black.opacity(0.6), radius: 16, y: 12)
    }

    private func loadArtwork(_ paths: [String]) async {
        artwork = artwork.filter { paths.contains($0.key) }
        await withTaskGroup(of: (String, Data?).self) { group in
            for path in paths where artwork[path] == nil {
                group.addTask {
                    guard let url = URL(string: "https://image.tmdb.org/t/p/w342" + path) else { return (path, nil) }
                    let data = try? await URLSession.shared.data(from: url).0
                    return (path, data)
                }
            }
            for await (path, data) in group {
                guard !Task.isCancelled else { return }
                if let data, let image = UIImage(data: data) { artwork[path] = image }
            }
        }
    }
}

private enum WheelMetal {
    static let gold = LinearGradient(
        colors: [Color(red: 1, green: 0.96, blue: 0.78), CinemaPalette.gold,
                 Color(red: 0.79, green: 0.45, blue: 0.18), Color(red: 1, green: 0.89, blue: 0.64)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

private struct WheelPointer: View {
    var body: some View {
        Image(systemName: "arrowtriangle.down.fill")
            .resizable().scaledToFit().foregroundStyle(WheelMetal.gold)
            .shadow(color: .black.opacity(0.8), radius: 3, y: 3)
            .shadow(color: CinemaPalette.gold.opacity(0.45), radius: 8)
    }
}

// One poster fills each sector of the disc. Only the disc rotates.
private struct FilmSector: Shape {
    func path(in rect: CGRect) -> Path {
        let half = Roulette.Spin.step / 2 - 0.5
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(-90 - half),
                    endAngle: .degrees(-90 + half), clockwise: false)
        path.closeSubpath()
        return path
    }
}

struct RouletteDisc: View {
    let candidates: [TMItem]
    let artwork: [String: UIImage]
    private static let tones: [Color] = [
        .indigo, .teal, .purple, .orange, .blue, .pink, .indigo, .cyan, .purple, .red
    ]
    private static let symbols = ["film.fill", "tv.fill", "sparkles", "theatermasks.fill", "ticket.fill"]

    var body: some View {
        GeometryReader { geometry in
            let side = geometry.size.width
            let field = side * 0.90
            ZStack {
                Circle().fill(Color(red: 0.13, green: 0.11, blue: 0.21))
                Circle().strokeBorder(WheelMetal.gold, lineWidth: side * 0.009)
                Circle().inset(by: side * 0.043).strokeBorder(WheelMetal.gold, lineWidth: side * 0.005)
                ForEach(0..<Roulette.Spin.sectorCount, id: \.self) { index in
                    sector(index, size: field)
                        .rotationEffect(.degrees(Double(index) * Roulette.Spin.step))
                }
                ForEach(0..<40, id: \.self) { index in
                    Circle()
                        .fill(index.isMultiple(of: 4) ? Color.white : CinemaPalette.gold)
                        .frame(width: side * (index.isMultiple(of: 4) ? 0.016 : 0.009))
                        .offset(y: -side * 0.474)
                        .rotationEffect(.degrees(Double(index) * 9))
                }
                hub(side: side)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func sector(_ index: Int, size: CGFloat) -> some View {
        let item = index < candidates.count ? candidates[index] : nil
        let tone = Self.tones[index]
        return ZStack(alignment: .top) {
            LinearGradient(colors: [tone, tone.opacity(0.5), CinemaPalette.ink],
                           startPoint: .top, endPoint: .center)
            if let path = item?.poster_path, let image = artwork[path] {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: size * 0.31, height: size * 0.46)
                    .clipped()
            } else {
                Image(systemName: Self.symbols[index % Self.symbols.count])
                    .font(.system(size: size * 0.069, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.top, size * 0.103)
            }
            LinearGradient(colors: [.white.opacity(0.09), .clear, .black.opacity(0.68)],
                           startPoint: .top, endPoint: .center)
        }
        .frame(width: size, height: size)
        .clipShape(FilmSector())
        .overlay { FilmSector().stroke(.white.opacity(0.25), lineWidth: 0.65) }
    }

    private func hub(side: CGFloat) -> some View {
        ZStack {
            Circle().fill(CinemaPalette.ink)
            Circle().strokeBorder(WheelMetal.gold, lineWidth: side * 0.009)
            Circle().inset(by: side * 0.021).stroke(.white.opacity(0.20), lineWidth: 1)
            Image(systemName: "film.stack.fill")
                .font(.system(size: side * 0.105, weight: .medium))
                .foregroundStyle(WheelMetal.gold)
        }
        .frame(width: side * 0.27, height: side * 0.27)
        .shadow(color: .black.opacity(0.46), radius: 7, y: 3)
    }
}
