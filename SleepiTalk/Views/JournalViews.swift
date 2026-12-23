import SwiftUI

/// Toggleable chips for everything that may influence a night.
struct FactorPicker: View {
    @Binding var selection: Set<Factor>

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Factor.allCases) { factor in
                    let selected = selection.contains(factor)
                    Button {
                        if selected { selection.remove(factor) } else { selection.insert(factor) }
                    } label: {
                        Label(factor.title, systemImage: factor.symbol)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(selected ? Theme.accent.opacity(0.18) : Theme.card.opacity(0.85), in: Capsule())
                            .overlay(Capsule().stroke(selected ? Theme.accent : Theme.cardStroke, lineWidth: 1))
                            .foregroundStyle(selected ? Theme.accent : .white)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(2)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Mood, factors and a free note for one night.
struct JournalCard: View {
    @Bindable var night: Night

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Wie bist du aufgewacht?")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            HStack {
                ForEach(Mood.allCases) { mood in
                    let selected = night.mood == mood
                    Button { night.mood = selected ? nil : mood } label: {
                        VStack(spacing: 4) {
                            Text(mood.emoji).font(.title)
                            Text(mood.title).font(.caption2)
                                .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(selected ? Theme.accent.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 14))
                        .opacity(night.mood == nil || selected ? 1 : 0.5)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mood.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            Text("Was war an dem Abend?")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            FactorPicker(selection: $night.factors)
            TextField("Notiz, z. B. ein Traum", text: $night.note, axis: .vertical)
                .lineLimit(1...5)
                .padding(12)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding()
        .themeCard()
    }
}
