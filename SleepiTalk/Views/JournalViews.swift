import SwiftUI

/// Toggleable chips for everything that may influence a night.
struct FactorPicker: View {
    @Binding var selection: Set<Factor>

    var body: some View {
        FlowLayout {
            ForEach(Factor.allCases) { factor in
                let selected = selection.contains(factor)
                Chip(title: factor.title, symbol: factor.symbol, selected: selected) {
                    if selected { selection.remove(factor) } else { selection.insert(factor) }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Mood, factors and a free note for one night.
struct JournalCard: View {
    @Bindable var night: Night

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Wie bist du aufgewacht?")
            HStack {
                ForEach(Mood.allCases) { mood in
                    let selected = night.mood == mood
                    Button { night.mood = selected ? nil : mood } label: {
                        VStack(spacing: 4) {
                            Text(mood.emoji).font(.title)
                            Text(mood.title).font(.caption2)
                                .foregroundStyle(selected ? Palette.onAccent : Palette.textMuted)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? Palette.accentFill : .clear, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mood.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            SectionTitle("Was war an dem Abend?")
            FactorPicker(selection: $night.factors)
            TextField("Notiz", text: $night.note,
                      prompt: Text("Notiz, z. B. ein Traum").foregroundStyle(Palette.textMuted), axis: .vertical)
                .lineLimit(1...5)
                .padding(12)
                .background(Palette.surfaceRaised, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.borderInput))
        }
        .padding()
        .card()
    }
}
