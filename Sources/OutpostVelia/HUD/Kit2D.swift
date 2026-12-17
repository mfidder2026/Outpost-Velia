import SwiftUI
import GameCore

extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
    static let ink = Color(hex: 0x2B2140), soft = Color(hex: 0x6B5F86), cream = Color(hex: 0xFFF8E6), sand = Color(hex: 0xF3E3C3)
    static let go = Color(hex: 0x16A37F), stop = Color(hex: 0xD6455D), sun = Color(hex: 0xFFC93A), sky = Color(hex: 0x2F8FFF)
    static func player(_ id: Int) -> Color { Color(hex: Paint.players[id % 4]) }
    static func resource(_ r: Resource) -> Color { Color(hex: Paint.resource(r)) }
}

extension Font {
    /// Nothing in the game is smaller than 15 points.
    static func round(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: max(15, size), weight: weight, design: .rounded) }
}

/// Cream card with a firm ink outline: readable on any background.
struct Card: ViewModifier {
    var fill = Color.cream
    var corner: CGFloat = 24
    var edge = Color.ink
    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color.ink.opacity(0.28)).offset(y: 6)
                    RoundedRectangle(cornerRadius: corner, style: .continuous).fill(fill)
                    RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(edge, lineWidth: 3.5)
                })
    }
}
extension View {
    func card(_ fill: Color = .cream, corner: CGFloat = 24, edge: Color = .ink) -> some View { modifier(Card(fill: fill, corner: corner, edge: edge)) }
    /// White type with an ink rim, for text straight on the scenery.
    func outlined(_ width: CGFloat = 2.5, _ color: Color = .ink) -> some View {
        background(ZStack {
            ForEach(0..<20) { i in
                let a = Double(i) / 20 * 2 * .pi
                color.mask(self).padding(-width * 2).offset(x: CGFloat(cos(a)) * width, y: CGFloat(sin(a)) * width + (i % 2 == 0 ? 0 : width * 0.8))
            }
        })
    }
}

struct KeyCap: View {
    var text: String
    var size: CGFloat = 18
    var body: some View {
        Text(text).font(.round(size, .black)).foregroundStyle(Color.ink).lineLimit(1).fixedSize()
            .padding(.horizontal, size * 0.6).padding(.vertical, size * 0.28)
            .background(ZStack {
                RoundedRectangle(cornerRadius: size * 0.5, style: .continuous).fill(Color(hex: 0xC9B79A)).offset(y: 4)
                RoundedRectangle(cornerRadius: size * 0.5, style: .continuous).fill(.white)
                RoundedRectangle(cornerRadius: size * 0.5, style: .continuous).strokeBorder(Color.ink, lineWidth: 2.5)
            })
    }
}

struct Chunky: View {
    var title: String
    var key: String? = nil
    var color = Color.go
    var size: CGFloat = 26
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(title).font(.round(size, .black)).foregroundStyle(.white).lineLimit(1).fixedSize()
                if let key { KeyCap(text: key, size: size * 0.62) }
            }
            .padding(.horizontal, size * 1.1).padding(.vertical, size * 0.5)
            .background(ZStack {
                Capsule().fill(Color.ink).offset(y: 6)
                Capsule().fill(color)
                Capsule().fill(LinearGradient(colors: [.white.opacity(0.32), .clear], startPoint: .top, endPoint: .center))
                Capsule().strokeBorder(Color.ink, lineWidth: 3.5)
            })
        }.buttonStyle(Press())
    }
}
private struct Press: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.offset(y: configuration.isPressed ? 4 : 0).contentShape(Rectangle()) } }
struct PlainPress: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1).contentShape(Rectangle()) } }

struct Face: View {
    var race: Race
    var player: Int
    var size: CGFloat = 64
    var body: some View {
        Image(nsImage: Portraits.face(race, player)).resizable().interpolation(.high).frame(width: size, height: size)
            .clipShape(Circle()).overlay(Circle().strokeBorder(Color.player(player), lineWidth: size * 0.075)).overlay(Circle().strokeBorder(Color.ink, lineWidth: 2.5))
    }
}

struct Goods: View {
    var r: Resource
    var size: CGFloat = 30
    var body: some View { Image(nsImage: Portraits.icon(r)).resizable().interpolation(.high).frame(width: size, height: size) }
}

/// A fat progress bar with an ink outline.
struct Meter: View {
    var value: Double
    var color: Color
    var height: CGFloat = 22
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xE4D3B2))
                Capsule().fill(color).frame(width: max(height, g.size.width * min(1, max(0, value))))
                Capsule().strokeBorder(Color.ink, lineWidth: 3)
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
