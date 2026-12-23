//
//  CurrentSetPage.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// What to do right now: the exercise, which set, its target, and the
/// countdown when one is running.
struct CurrentSetPage: View {
    let session: SessionFromPhone?

    var body: some View {
        if let exercise = session?.currentExercise {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
                if let currentSet = exercise.currentSet {
                    setPosition(currentSet)
                    Spacer(minLength: 0)
                    target(currentSet, orElse: exercise.prescription)
                }
                Spacer(minLength: 0)
                if let timer = exercise.timer {
                    IntervalCountdown(timer: timer)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
        } else {
            NoCurrentExercise(session: session)
        }
    }

    private func setPosition(_ currentSet: SessionFromPhone.ExerciseSet) -> some View {
        Text([currentSet.position, currentSet.kind].filter { !$0.isEmpty }.joined(separator: " · "))
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func target(
        _ currentSet: SessionFromPhone.ExerciseSet, orElse prescription: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(currentSet.values.isEmpty ? prescription : currentSet.values.joined(separator: " · "))
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .lineLimit(currentSet.values.isEmpty ? 2 : 1)
                .minimumScaleFactor(0.4)
            if let intensity = currentSet.intensity, !intensity.isEmpty {
                Text(intensity)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// The phone's interval timer. The Watch counts to `endsAt` itself, and says
/// what comes next once that passes, since a locked phone may not send it.
private struct IntervalCountdown: View {
    let timer: SessionFromPhone.IntervalTimer

    var body: some View {
        if let endsAt = timer.endsAt.map(Date.init(timeIntervalSince1970:)) {
            TimelineView(.explicit([.now, endsAt])) { _ in
                if Date.now < endsAt {
                    row(timer.phase.label) {
                        Text(timerInterval: Date.distantPast...endsAt, countsDown: true)
                    }
                } else {
                    row(timer.phase.labelWhenOver) { EmptyView() }
                }
            }
        } else if let pausedRemaining = timer.pausedRemaining {
            row(timer.phase.label, isPaused: true) {
                Text(Duration.seconds(pausedRemaining), format: .time(pattern: .minuteSecond))
            }
        }
    }

    private func row(_ label: String, isPaused: Bool = false, @ViewBuilder time: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(timer.phase.color)
            if isPaused {
                Image(systemName: "pause.fill")
                    .font(.footnote)
                    .foregroundStyle(timer.phase.color)
                    .accessibilityLabel("Paused")
            }
            Spacer(minLength: 4)
            time()
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .background(timer.phase.color.opacity(0.2), in: .capsule)
    }
}

private extension SessionFromPhone.IntervalTimer.Phase {
    var label: String {
        switch self {
        case .setup: "Get ready"
        case .rest: "Rest"
        case .work: "Work"
        case .idle, .go, .complete: ""
        }
    }

    var labelWhenOver: String {
        switch self {
        case .setup, .go: "Go"
        case .rest: "Rest is up"
        case .work, .complete, .idle: "Time's up"
        }
    }

    var color: Color {
        switch self {
        case .setup: .yellow
        case .rest: .cyan
        case .work, .go, .complete, .idle: .green
        }
    }
}
