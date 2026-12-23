import SwiftUI
import GameCore

extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
    static let ink = Color(hex: 0x17212A), soft = Color(hex: 0x56626A), cream = Color(hex: 0xF7F3EA), sand = Color(hex: 0xE3DCCD)
    static let go = Color(hex: 0x1A6A60), stop = Color(hex: 0xA6341F), sun = Color(hex: 0xE0A63A), sky = Color(hex: 0x24566B), rust = Color(hex: 0xB34A22)
    /// Dark enough to read gold on paper.
    static let brass = Color(hex: 0x8E6412)
    static func player(_ id: Int) -> Color { Color(hex: Paint.players[id % 4]) }
    static func resource(_ r: Resource) -> Color { Color(hex: Paint.resource(r)) }
}

extension Font {
    /// Reading type. Nothing in the game is smaller than 15 points.
    static func text(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .custom(weight == .semibold || weight == .bold ? "AvenirNext-Medium" : "AvenirNext-DemiBold", fixedSize: max(15, size))
    }
    /// Headlines and big figures, in the face of old space programmes.
    static func sign(_ size: CGFloat) -> Font { .custom("Futura-Medium", fixedSize: max(15, size * 0.94)) }
}

/// A sheet of paper that floats over the scenery. `edge` marks whose it is,
/// with a line of their colour along the top.
struct Card: ViewModifier {
    var fill = Color.cream
    var corner: CGFloat = 10
    var edge: Color?
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner + 2, style: .continuous)
        content
            .background(
                shape.fill(fill.opacity(0.965))
                    .overlay(alignment: .top) { if let edge { Rectangle().fill(edge).frame(height: 5) } }
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
                    .shadow(color: Color(hex: 0x0B141B, 0.10), radius: 1, y: 1)
                    .shadow(color: Color(hex: 0x0B141B, 0.30), radius: 16, y: 7))
    }
}

/// Comes in softly from just below its place.
struct Arrive: ViewModifier {
    /// Pictures taken by a rehearsal show everything already in place.
    nonisolated(unsafe) static var instantly = false
    var after: Double
    @State private var there = Arrive.instantly
    func body(content: Content) -> some View {
        content.opacity(there ? 1 : 0).offset(y: there ? 0 : 16)
            .onAppear { withAnimation(.timingCurve(0.16, 0.84, 0.30, 1, duration: 0.55).delay(after)) { there = true } }
    }
}

extension View {
    func card(_ fill: Color = .cream, corner: CGFloat = 10, edge: Color? = nil) -> some View { modifier(Card(fill: fill, corner: corner, edge: edge)) }
    func arrive(_ after: Double = 0) -> some View { modifier(Arrive(after: after)) }
    /// Light type straight on the scenery, on a band of shade as in a film title.
    func titled(_ strength: Double = 0.62) -> some View {
        foregroundStyle(Color.cream).shadow(color: .ink.opacity(0.6), radius: 5, y: 1)
            .padding(.horizontal, 130).padding(.vertical, 9)
            .background(LinearGradient(stops: [.init(color: .ink.opacity(0), location: 0), .init(color: .ink.opacity(strength), location: 0.24), .init(color: .ink.opacity(strength), location: 0.76), .init(color: .ink.opacity(0), location: 1)], startPoint: .leading, endPoint: .trailing).blur(radius: 14))
    }
}

/// A heading in small capitals, for what a number or a row of buttons means.
struct Caption: View {
    var text: String
    var color = Color.soft
    init(_ text: String, color: Color = .soft) { self.text = text; self.color = color }
    var body: some View { Text(text.uppercased()).font(.text(15, .black)).tracking(1.6).foregroundStyle(color).lineLimit(1).fixedSize() }
}

struct KeyCap: View {
    var text: String
    var size: CGFloat = 18
    /// On a coloured button.
    var light = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
        Text(text).font(.text(size * 0.92)).tracking(0.5).foregroundStyle(light ? Color.white : .ink).lineLimit(1).fixedSize()
            .padding(.horizontal, size * 0.55).padding(.vertical, size * 0.22)
            .background(shape.fill(light ? Color.white.opacity(0.16) : .white).shadow(color: .ink.opacity(light ? 0 : 0.22), radius: 1, y: 1))
            .overlay(shape.strokeBorder(light ? Color.white.opacity(0.38) : .ink.opacity(0.22), lineWidth: 1))
    }
}

/// A button. Plain paper for the quiet ones, colour for the one that matters.
struct Push: View {
    var title: String = ""
    var symbol: String? = nil
    var key: String? = nil
    var color = Color.go
    var size: CGFloat = 26
    var action: () -> Void
    @State private var over = false
    private var quiet: Bool { color == .soft }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button(action: action) {
            HStack(spacing: size * 0.55) {
                if let symbol { Image(systemName: symbol).font(.system(size: size * 0.8, weight: .medium)) }
                if !title.isEmpty { Text(title).font(.text(size * 0.88)).tracking(0.3).lineLimit(1).fixedSize() }
                if let key { KeyCap(text: key, size: max(15, size * 0.60), light: !quiet) }
            }
            .foregroundStyle(quiet ? Color.ink : .white)
            .padding(.horizontal, size * 0.95).frame(height: size * 2.05)
            .background(shape.fill(quiet ? Color.cream : color)
                .overlay(shape.fill(LinearGradient(colors: [.white.opacity(over ? 0.20 : 0.10), .clear], startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(quiet ? Color.ink.opacity(0.16) : .white.opacity(0.20), lineWidth: 1))
                .shadow(color: Color(hex: 0x0B141B, 0.28), radius: over ? 12 : 8, y: over ? 6 : 4))
        }.buttonStyle(PlainPress()).onHover { over = $0 }.animation(.easeOut(duration: 0.15), value: over)
    }
}
struct PlainPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(configuration.isPressed ? -0.05 : 0).scaleEffect(configuration.isPressed ? 0.985 : 1).animation(.easeOut(duration: 0.10), value: configuration.isPressed).contentShape(Rectangle())
    }
}

struct Face: View {
    var race: Race
    var player: Int
    var size: CGFloat = 64
    var body: some View {
        Image(nsImage: Portraits.face(race, player)).resizable().interpolation(.high).frame(width: size, height: size)
            .clipShape(Circle()).overlay(Circle().strokeBorder(Color.player(player), lineWidth: max(2, size * 0.045)))
            .padding(1.5).background(Circle().fill(Color.white))
    }
}

/// Whose it is, as a small disc.
struct Dot: View {
    var player: Int
    var size: CGFloat = 16
    var body: some View { Circle().fill(Color.player(player)).frame(width: size, height: size).padding(2).background(Circle().fill(.white)).overlay(Circle().strokeBorder(Color.ink.opacity(0.18), lineWidth: 1)) }
}

struct Goods: View {
    var r: Resource
    var size: CGFloat = 30
    var body: some View { Image(nsImage: Portraits.icon(r)).resizable().interpolation(.high).frame(width: size, height: size) }
}

/// A slim gauge.
struct Meter: View {
    var value: Double
    var color: Color
    var height: CGFloat = 9
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.ink.opacity(0.13))
                Capsule().fill(color).frame(width: max(height, g.size.width * min(1, max(0, value))))
            }
        }.frame(height: height)
    }
}

func money(_ n: Int) -> String {
    let digits = String(abs(n))
    var out = ""
    for (i, c) in digits.enumerated() { if i > 0 && (digits.count - i) % 3 == 0 { out += "," }; out.append(c) }
    return (n < 0 ? "-$" : "$") + out
}
