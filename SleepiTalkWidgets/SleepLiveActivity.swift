import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct SleepiTalkWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SleepLiveActivity()
        SnoozeLiveActivity()
    }
}

/// Countdown shown by the system while the wake-up alarm is snoozed.
struct SnoozeLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<WakeAlarmMetadata>.self) { context in
            HStack {
                Label("Schlummern", systemImage: "zzz").font(.headline).foregroundStyle(.white)
                Spacer()
                SnoozeCountdown(state: context.state).font(.title2.weight(.semibold))
            }
            .padding(16)
            .activityBackgroundTint(LivePalette.background.opacity(0.92))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Label("Schlummern", systemImage: "zzz") }
                DynamicIslandExpandedRegion(.trailing) { SnoozeCountdown(state: context.state) }
            } compactLeading: {
                Image(systemName: "zzz").foregroundStyle(LivePalette.accent)
            } compactTrailing: {
                SnoozeCountdown(state: context.state).frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "zzz").foregroundStyle(LivePalette.accent)
            }
        }
    }
}

private struct SnoozeCountdown: View {
    let state: AlarmPresentationState

    var body: some View {
        if case .countdown(let c) = state.mode {
            Text(timerInterval: Date()...max(Date(), c.fireDate), countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .foregroundStyle(LivePalette.accent)
        }
    }
}

struct SleepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(LivePalette.background.opacity(0.92))
                .activitySystemActionForegroundColor(LivePalette.accent)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: s.isListening ? "waveform" : "moon.zzz.fill")
                        .font(.title2)
                        .foregroundStyle(LivePalette.accent)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    StatusText(state: s).font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if !s.isListening && !s.isProcessing {
                        Text(timerInterval: Date()...max(Date(), s.listenFrom), countsDown: true)
                            .monospacedDigit()
                            .font(.headline)
                            .frame(maxWidth: 70)
                            .foregroundStyle(LivePalette.accent)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Counts(state: s)
                        Spacer()
                        if !s.isProcessing { StopButton() }
                    }
                    .padding(.horizontal, 6)
                }
            } compactLeading: {
                Image(systemName: s.isListening ? "waveform" : "moon.zzz.fill")
                    .foregroundStyle(LivePalette.accent)
            } compactTrailing: {
                if s.isListening {
                    Text("\(s.talking + s.snoring + s.coughing)")
                        .monospacedDigit()
                        .foregroundStyle(LivePalette.accent)
                } else {
                    Text(timerInterval: Date()...max(Date(), s.listenFrom), countsDown: true)
                        .monospacedDigit()
                        .frame(maxWidth: 44)
                        .foregroundStyle(LivePalette.accent)
                }
            } minimal: {
                Image(systemName: s.isListening ? "waveform" : "moon.zzz.fill")
                    .foregroundStyle(LivePalette.accent)
            }
            .keylineTint(LivePalette.accent)
        }
    }
}

private struct LockScreenView: View {
    let state: SleepActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: state.isListening ? "waveform" : "moon.zzz.fill")
                    .font(.title2)
                    .foregroundStyle(LivePalette.accent)
                    .frame(width: 44, height: 44)
                    .background(LivePalette.accent.opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Text("sleepi").foregroundStyle(.white))\(Text("talk").foregroundStyle(LivePalette.accent))")
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                    StatusText(state: state)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                Spacer()
                if !state.isProcessing { StopButton() }
            }
            Counts(state: state)
        }
        .padding(16)
    }
}

private struct StatusText: View {
    let state: SleepActivityAttributes.ContentState

    var body: some View {
        if state.isProcessing {
            Text("Nacht wird ausgewertet …")
        } else if state.isListening {
            Text("Höre zu seit \(state.listenFrom.formatted(.dateTime.hour().minute()))")
        } else {
            HStack(spacing: 4) {
                Text("Aufnahme in")
                Text(timerInterval: Date()...max(Date(), state.listenFrom), countsDown: true)
                    .monospacedDigit()
            }
        }
    }
}

private struct Counts: View {
    let state: SleepActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            item("bubble.left.and.text.bubble.right.fill", state.talking, LivePalette.talking)
            item("zzz", state.snoring, LivePalette.snoring)
            item("lungs.fill", state.coughing, LivePalette.coughing)
        }
        .font(.subheadline.weight(.semibold))
    }

    private func item(_ icon: String, _ n: Int, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).foregroundStyle(color)
            Text("\(n)").monospacedDigit().foregroundStyle(.white)
        }
    }
}

private struct StopButton: View {
    var body: some View {
        Button(intent: StopRecordingIntent()) {
            Label("Beenden", systemImage: "sun.horizon.fill")
                .font(.caption.weight(.semibold))
        }
        .tint(LivePalette.accent)
        .buttonBorderShape(.capsule)
    }
}
