import SwiftUI

// Colours live in Shared/Palette.swift, generated from design/tokens.json.
// The specs for these building blocks are in design/components.md.

extension Font {
    /// Serif for headlines, the clock and quotes; everything else uses the system font.
    static func serif(_ style: TextStyle, _ weight: Weight = .semibold) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

extension View {
    func card(highlight: Color? = nil) -> some View {
        background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(highlight ?? Palette.border, lineWidth: highlight == nil ? 1 : 2))
    }

    func screenBackground() -> some View {
        background(Palette.bg.ignoresSafeArea())
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.serif(.title3)).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
    }
}

struct Chip: View {
    let title: String
    var symbol: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.footnote) }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(selected ? Palette.accentFill : Palette.surfaceRaised, in: Capsule())
            .overlay { if selected { Capsule().strokeBorder(Palette.accent, lineWidth: 1) } }
            .foregroundStyle(selected ? Palette.onAccent : Palette.text)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Full-width main action.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(isEnabled ? Palette.onAccent : Palette.textMuted)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isEnabled ? Palette.accentFill : Palette.surfaceRaised, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// The speech bubble from the app icon, tail at the bottom left.
struct SpeechBubble: Shape {
    var radius: CGFloat = 28
    static let tail: CGFloat = 20

    func path(in r: CGRect) -> Path {
        let body = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - Self.tail)
        let bubble = Path(roundedRect: body, cornerRadius: min(radius, body.height / 2), style: .continuous)
        var tail = Path()
        let x = r.minX + min(radius, body.height / 2) + 8
        tail.move(to: CGPoint(x: x, y: body.maxY - 2))
        tail.addLine(to: CGPoint(x: x - 10, y: r.maxY))
        tail.addLine(to: CGPoint(x: x + 28, y: body.maxY - 2))
        tail.closeSubpath()
        return bubble.union(tail)
    }
}

/// Lays chips out in as many rows as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, arrange(subviews, width: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                       proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (points, maxX, y + rowHeight)
    }
}

struct SettingRow<Control: View>: View {
    let symbol: String
    let title: String
    @ViewBuilder let control: Control

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At accessibility text sizes the control moves below the title.
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Palette.textMuted).frame(minWidth: 28)
                Text(title)
            }
            if !large { Spacer(minLength: 8) }
            HStack(spacing: 12) { control }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, large ? 12 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 56)
    }
}

/// Deterministic random numbers for demo data.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 33) / Double(UInt32.max >> 1)
    }
}

#if DEBUG
/// All building blocks on one screen. Launch argument: -gallery
struct DesignGallery: View {
    @State private var on = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Bausteine").font(.serif(.largeTitle))
                Text("Sprechblase").font(.serif(.title2)).foregroundStyle(Palette.text)
                    .padding(20).padding(.bottom, SpeechBubble.tail)
                    .background(Palette.surfaceRaised, in: SpeechBubble())
                FlowLayout {
                    Chip(title: "Aus", symbol: "cup.and.saucer.fill", selected: false) {}
                    Chip(title: "An", symbol: "cup.and.saucer.fill", selected: true) {}
                    ForEach(EventKind.allCases) { Chip(title: $0.title, symbol: $0.symbol, selected: true) {} }
                }
                Button("Hauptaktion") {}.buttonStyle(PrimaryButtonStyle())
                Button("Deaktiviert") {}.buttonStyle(PrimaryButtonStyle()).disabled(true)
                SettingRow(symbol: "alarm", title: "Einstellung") { Toggle("", isOn: $on).labelsHidden() }.card()
                SectionTitle("Abschnitt").padding().frame(maxWidth: .infinity, alignment: .leading)
                    .card(highlight: Palette.talking)
                HStack { ForEach(EventKind.allCases) { StatTile(kind: $0, value: "3", unit: "×") } }
            }
            .padding()
        }
        .screenBackground()
    }
}
#endif
