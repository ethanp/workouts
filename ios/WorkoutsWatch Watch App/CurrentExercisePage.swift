//
//  CurrentExercisePage.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// The current exercise in full: every set, then how to do it.
struct CurrentExercisePage: View {
    let session: SessionFromPhone?

    var body: some View {
        if let exercise = session?.currentExercise {
            CarouselScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    PageHeading(
                        title: exercise.name,
                        detail: [exercise.equipment, exercise.rest.map { "Rest \($0)" }]
                            .compactMap(\.self)
                            .filter { !$0.isEmpty }
                            .joined(separator: " · ")
                    )
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(exercise.sets.indices, id: \.self) { index in
                            setRow(exercise.sets[index], isCurrent: index == exercise.currentSetIndex)
                        }
                    }
                    if !exercise.cues.isEmpty {
                        cues(exercise.cues)
                    }
                }
            }
        } else {
            NoCurrentExercise(session: session)
        }
    }

    private func setRow(_ exerciseSet: SessionFromPhone.ExerciseSet, isCurrent: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            ProgressMark(isComplete: exerciseSet.isLogged, isCurrent: isCurrent)
            VStack(alignment: .leading, spacing: 0) {
                Text(exerciseSet.values.isEmpty ? exerciseSet.position : exerciseSet.values.joined(separator: " · "))
                    .font(.footnote.weight(isCurrent ? .semibold : .regular))
                if !exerciseSet.kind.isEmpty {
                    Text(exerciseSet.kind)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(isCurrent ? .primary : .secondary)
    }

    private func cues(_ cues: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            ForEach(cues, id: \.self) { cue in
                Text(cue)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
