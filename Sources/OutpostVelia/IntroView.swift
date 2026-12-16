import SwiftUI

/// Animated title sequence: starfield → planet Velia rises → the colony
/// ship (a very polite UFO) descends → title → "found the colony".
/// Click or press the button to continue; everything is procedural.
struct IntroView: View {
    var onFinish: () -> Void

    @State private var planetRisen = false
    @State private var titleVisible = false
    @State private var shipLanded = false
    @State private var promptVisible = false

    private struct Star: Identifiable {
        let id: Int
        let x: Double   // 0...1
        let y: Double   // 0...1
        let size: Double
        let phase: Double
    }

    private let stars: [Star] = {
        var rng = SeededRandom(seed: 20261215)
        return (0..<160).map { i in
            Star(id: i, x: rng.next(), y: rng.next(),
                 size: 1 + rng.next() * 2.2, phase: rng.next() * .pi * 2)
        }
    }()

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                Color.black

                // Twinkling starfield.
                Canvas { context, size in
                    for star in stars {
                        let twinkle = 0.45 + 0.55 * sin(t * 1.8 + star.phase)
                        context.opacity = twinkle
                        context.fill(
                            Path(ellipseIn: CGRect(x: star.x * size.width,
                                                   y: star.y * size.height,
                                                   width: star.size, height: star.size)),
                            with: .color(.white))
                    }
                }
                .ignoresSafeArea()

                // Planet Velia rising from below.
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color(red: 0.90, green: 0.60, blue: 0.32),
                                     Color(red: 0.55, green: 0.28, blue: 0.14),
                                     Color(red: 0.20, green: 0.10, blue: 0.06)],
                            center: .init(x: 0.38, y: 0.32),
                            startRadius: 10, endRadius: 260))
                        .frame(width: 480, height: 480)
                    Circle()
                        .stroke(Color.orange.opacity(0.25), lineWidth: 6)
                        .frame(width: 500, height: 500)
                    // A couple of "continents".
                    Ellipse()
                        .fill(Color.green.opacity(0.25))
                        .frame(width: 150, height: 70)
                        .offset(x: -90, y: -60)
                    Ellipse()
                        .fill(Color.green.opacity(0.18))
                        .frame(width: 110, height: 90)
                        .offset(x: 110, y: 40)
                }
                .offset(y: planetRisen ? 300 : 900)
                .animation(.easeOut(duration: 2.2), value: planetRisen)

                // The colony ship descends and lands on the planet.
                Text("🛸")
                    .font(.system(size: 64))
                    .rotationEffect(.degrees(shipLanded ? 0 : -12))
                    .offset(y: shipLanded ? 20 : -500)
                    .opacity(shipLanded || titleVisible ? 1 : 0)
                    .animation(.easeIn(duration: 1.7), value: shipLanded)
                    .animation(.linear(duration: 0.4), value: titleVisible)

                // Title.
                VStack(spacing: 10) {
                    Text("O U T P O S T")
                        .font(.system(size: 58, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                        .shadow(color: .orange.opacity(0.4), radius: 18)
                    Text("The Founding of Velia")
                        .font(.system(size: 20, weight: .light, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.9))
                    Text("four settlers · one fragile colony · infinite squeezing of the market")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .offset(y: -180)
                .opacity(titleVisible ? 1 : 0)
                .scaleEffect(titleVisible ? 1 : 0.85)
                .animation(.easeOut(duration: 0.9), value: titleVisible)

                // Continue prompt.
                if promptVisible {
                    VStack {
                        Spacer()
                        Button(action: finish) {
                            Text("⏎  Found the Colony")
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 26)
                                .padding(.vertical, 12)
                                .background(Color.white.opacity(0.12))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(Color.white.opacity(0.4), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 60)
                    }
                    .transition(.opacity)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { finish() }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { planetRisen = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { titleVisible = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { shipLanded = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.4) {
                withAnimation { promptVisible = true }
            }
        }
    }

    private func finish() {
        guard promptVisible || titleVisible else { return }
        onFinish()
    }
}

/// Tiny deterministic RNG for the starfield.
private struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 12345 : seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 33) % 10000) / 10000
    }
}