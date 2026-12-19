import SwiftUI

/// Round dial: drag around the ring to set the falling-asleep delay (0–60 min),
/// tap the centre to start recording.
struct DelayDial: View {
    @Binding var minutes: Int
    let onStart: () -> Void

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let arcRadius = radius * 0.86
            let fraction = Double(minutes) / 60

            ZStack {
                // Outer disc + ring track
                Circle().fill(Theme.dialOuter)
                Circle().fill(Theme.dialInner).padding(size * 0.06)

                ticks(radius: radius)
                labels(radius: radius)

                Circle()
                    .stroke(Color.white.opacity(0.06), lineWidth: 12)
                    .frame(width: arcRadius * 2, height: arcRadius * 2)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: arcRadius * 2, height: arcRadius * 2)
                    .shadow(color: Theme.accent.opacity(0.6), radius: 8)

                knob
                    .offset(x: arcRadius * sin(fraction * 2 * .pi),
                            y: -arcRadius * cos(fraction * 2 * .pi))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    update(from: value.location, center: CGPoint(x: size / 2, y: size / 2), radius: radius)
                }
            )
            .overlay { startButton(size: size * 0.5) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .sensoryFeedback(.selection, trigger: minutes)
    }

    private var knob: some View {
        Image(systemName: minutes == 0 ? "bolt.fill" : "moon.zzz.fill")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Theme.dialOuter)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.white))
            .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
    }

    private func ticks(radius: CGFloat) -> some View {
        ForEach(0..<60) { i in
            let major = i % 5 == 0
            Capsule()
                .fill(Color.white.opacity(major ? 0.35 : 0.12))
                .frame(width: major ? 2 : 1.5, height: major ? 10 : 5)
                .offset(y: -radius * 0.66)
                .rotationEffect(.degrees(Double(i) * 6))
        }
    }

    private func labels(radius: CGFloat) -> some View {
        ForEach([0, 10, 20, 30, 40, 50], id: \.self) { m in
            let a = Double(m) / 60 * 2 * .pi
            Text("\(m)")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.secondaryText)
                .offset(x: radius * 0.56 * sin(a), y: -radius * 0.56 * cos(a))
        }
    }

    private func startButton(size: CGFloat) -> some View {
        Button(action: onStart) {
            VStack(spacing: 4) {
                Text("Start")
                    .font(.system(size: size * 0.26, weight: .bold, design: .rounded))
                Text(minutes == 0 ? "sofort" : "nach \(minutes) Min.")
                    .font(.system(size: size * 0.09, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.secondaryText)
            }
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                Circle().fill(LinearGradient(colors: [Color(red: 0.16, green: 0.25, blue: 0.37),
                                                      Color(red: 0.05, green: 0.11, blue: 0.21)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        }
        .buttonStyle(.plain)
    }

    private func update(from location: CGPoint, center: CGPoint, radius: CGFloat) {
        let dx = location.x - center.x, dy = location.y - center.y
        guard hypot(dx, dy) > radius * 0.5 else { return }   // centre belongs to the button
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += 2 * .pi }
        var m = Int((angle / (2 * .pi) * 60 / 5).rounded()) * 5
        if m >= 60 { m = minutes >= 30 ? 60 : 0 }
        // Don't jump across the top from 55 → 0 or 5 → 60 accidentally.
        if minutes >= 50 && m <= 10 { m = 60 }
        if minutes <= 10 && m >= 50 { m = 0 }
        minutes = m
    }
}
