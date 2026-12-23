//
//  CurrentSessionPage.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// The whole session: time, energy, pause and stop, then every block.
struct CurrentSessionPage: View {
    let session: SessionFromPhone?
    @ObservedObject var workoutManager: WorkoutManager

    var body: some View {
        CarouselScrollView {
            VStack(alignment: .leading, spacing: 8) {
                timeAndEnergy
                if let healthProblem = workoutManager.healthProblem {
                    HealthProblemText(problem: healthProblem)
                }
                controls
                if let session {
                    ForEach(session.blocks) { block in
                        blockRow(block, isCurrent: block.id == session.currentExercise?.blockId)
                    }
                }
            }
        }
    }

    private var timeAndEnergy: some View {
        HStack(alignment: .firstTextBaseline) {
            if let session {
                Text(
                    timerInterval: Date(timeIntervalSince1970: session.clockStartedAt)...Date.distantFuture,
                    pauseTime: session.pausedAt.map(Date.init(timeIntervalSince1970:)),
                    countsDown: false
                )
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(session.pausedAt == nil ? Color.primary : Color.yellow)
            }
            Spacer(minLength: 4)
            Text("\(Int(workoutManager.totalCalories)) kcal")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button {
                if workoutManager.isPaused {
                    workoutManager.resumeWorkout(notifyPhone: true)
                } else {
                    workoutManager.pauseWorkout(notifyPhone: true)
                }
            } label: {
                Image(systemName: workoutManager.isPaused ? "play.fill" : "pause.fill")
            }
            .tint(workoutManager.isPaused ? .green : .yellow)
            .accessibilityLabel(workoutManager.isPaused ? "Resume" : "Pause")

            Button {
                workoutManager.stopWorkout(notifyPhone: true)
            } label: {
                Image(systemName: "stop.fill")
            }
            .tint(.red)
            .accessibilityLabel("Finish session")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func blockRow(_ block: SessionFromPhone.Block, isCurrent: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            ProgressMark(isComplete: block.isComplete, isCurrent: isCurrent)
            VStack(alignment: .leading, spacing: 0) {
                Text(block.title)
                    .font(.footnote.weight(isCurrent ? .semibold : .regular))
                if let round = block.round {
                    Text(round)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Text("\(block.finishedExerciseCount)/\(block.exercises.count)")
                .font(.footnote)
                .monospacedDigit()
        }
        .foregroundStyle(isCurrent ? .primary : .secondary)
    }
}
