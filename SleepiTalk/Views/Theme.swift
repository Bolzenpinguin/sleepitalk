import SwiftUI

enum Theme {
    static let accent = Color(red: 0.18, green: 0.83, blue: 0.81)          // teal
    static let bgTop = Color(red: 0.04, green: 0.08, blue: 0.15)
    static let bgBottom = Color(red: 0.11, green: 0.29, blue: 0.53)
    static let card = Color(red: 0.06, green: 0.13, blue: 0.24)
    static let cardStroke = Color.white.opacity(0.08)
    static let secondaryText = Color(red: 0.56, green: 0.70, blue: 0.85)
    static let dialOuter = Color(red: 0.07, green: 0.16, blue: 0.29)
    static let dialInner = Color(red: 0.09, green: 0.20, blue: 0.35)
}

/// Night-sky gradient with deterministic little stars.
struct StarryBackground: View {
    var dimmed = false

    var body: some View {
        ZStack {
            LinearGradient(colors: dimmed ? [.black, Theme.bgTop] : [Theme.bgTop, Theme.bgBottom],
                           startPoint: .top, endPoint: .bottom)
            Canvas { ctx, size in
                var rng = SeededRandom(seed: 42)
                for _ in 0..<70 {
                    let p = CGPoint(x: rng.next() * size.width, y: rng.next() * size.height)
                    let r = 0.6 + rng.next() * 1.2
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: r, height: r)),
                             with: .color(.white.opacity(0.25 + rng.next() * 0.45)))
                }
                for _ in 0..<9 {
                    let p = CGPoint(x: rng.next() * size.width, y: rng.next() * size.height)
                    let l = 4 + rng.next() * 5
                    var path = Path()
                    path.move(to: CGPoint(x: p.x - l, y: p.y)); path.addLine(to: CGPoint(x: p.x + l, y: p.y))
                    path.move(to: CGPoint(x: p.x, y: p.y - l)); path.addLine(to: CGPoint(x: p.x, y: p.y + l))
                    ctx.stroke(path, with: .color(Theme.secondaryText.opacity(0.55)), lineWidth: 1)
                }
            }
            .opacity(dimmed ? 0.5 : 1)
        }
        .ignoresSafeArea()
    }
}

struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 33) / Double(UInt32.max >> 1)
    }
}

extension View {
    func themeCard(radius: CGFloat = 22, highlighted: Bool = false) -> some View {
        background(Theme.card.opacity(0.85), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(highlighted ? Theme.accent : Theme.cardStroke, lineWidth: highlighted ? 2 : 1)
            )
            .shadow(color: highlighted ? Theme.accent.opacity(0.35) : .clear, radius: 12)
    }

    func pill() -> some View {
        padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card.opacity(0.85), in: Capsule())
            .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
    }
}

struct Wordmark: View {
    var body: some View {
        Text("\(Text("sleepi").foregroundStyle(.white))\(Text("talk").foregroundStyle(Theme.accent))")
            .font(.system(size: 26, weight: .medium, design: .rounded))
            .tracking(2)
    }
}

/// A small two-line label used inside pills: caption on top, value below.
struct PillLabel: View {
    let icon: String
    let caption: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(caption).font(.caption.weight(.medium)).foregroundStyle(Theme.secondaryText)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(value).font(.headline).foregroundStyle(.white).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}
