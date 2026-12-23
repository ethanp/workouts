//
//  CurrentBlockPage.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// The current block's exercises, with the current one marked.
struct CurrentBlockPage: View {
    let session: SessionFromPhone?

    var body: some View {
        if let session, let block = session.currentBlock {
            ScrollViewReader { scroll in
                CarouselScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        PageHeading(
                            title: block.title,
                            detail: block.round
                                ?? "\(block.finishedExerciseCount) of \(block.exercises.count) exercises done"
                        )
                        ForEach(block.exercises) { exercise in
                            exerciseRow(
                                exercise,
                                isCurrent: exercise.id == session.currentExercise?.exerciseId
                            )
                            .id(exercise.id)
                        }
                    }
                }
                .onChange(of: session.currentExercise?.exerciseId) { _, exerciseId in
                    withAnimation { scroll.scrollTo(exerciseId, anchor: .center) }
                }
            }
        } else {
            NoCurrentExercise(session: session)
        }
    }

    private func exerciseRow(_ exercise: SessionFromPhone.Exercise, isCurrent: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            ProgressMark(isComplete: exercise.isComplete, isCurrent: isCurrent)
            Text(exercise.name)
                .font(.footnote.weight(isCurrent ? .semibold : .regular))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(exercise.loggedSets)/\(exercise.plannedSets)")
                .font(.footnote)
                .monospacedDigit()
        }
        .foregroundStyle(isCurrent ? .primary : .secondary)
    }
}
