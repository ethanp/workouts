//
//  SessionFromPhone.swift
//  WorkoutsWatch Watch App
//

import Foundation

/// What the phone says about the active session, already worded for display.
/// Mirrors `SessionOnWatch.toJson` in `session_on_watch.dart`; the two change
/// together. Instants are seconds since 1970.
struct SessionFromPhone: Decodable, Equatable {
    let sessionId: String
    let clockStartedAt: Double
    let pausedAt: Double?
    let heartRateZones: [HeartRateZone]
    let blocks: [Block]
    /// Nil once every exercise is finished.
    let currentExercise: CurrentExercise?
    /// The set that undo would remove.
    let lastLoggedSet: SetReference?

    var currentBlock: Block? {
        blocks.first { $0.id == currentExercise?.blockId }
    }

    /// The set to do now.
    var nextSet: SetReference? {
        currentExercise.map {
            SetReference(blockId: $0.blockId, exerciseId: $0.exerciseId, setIndex: $0.currentSetIndex)
        }
    }

    func isLogged(_ set: SetReference) -> Bool {
        guard let exercise = exercise(of: set) else { return false }
        return exercise.loggedSets > set.setIndex
    }

    func exercise(of set: SetReference) -> Exercise? {
        blocks.first { $0.id == set.blockId }?.exercises.first { $0.id == set.exerciseId }
    }

    struct SetReference: Decodable, Equatable {
        let blockId: String
        let exerciseId: String
        /// Counts the exercise's logged sets from 0, sides separately.
        let setIndex: Int
    }

    struct HeartRateZone: Decodable, Equatable {
        let number: Int
        let lowerBpm: Int
        let rgb: Int
    }

    struct Block: Decodable, Equatable, Identifiable {
        let id: String
        let title: String
        let round: String?
        let isComplete: Bool
        let exercises: [Exercise]

        var finishedExerciseCount: Int { exercises.filter(\.isComplete).count }
    }

    struct Exercise: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let loggedSets: Int
        let plannedSets: Int
        let isComplete: Bool
    }

    struct CurrentExercise: Decodable, Equatable {
        let blockId: String
        let exerciseId: String
        let name: String
        let prescription: String
        let equipment: String?
        let rest: String?
        let cues: [String]
        let sets: [ExerciseSet]
        let currentSetIndex: Int
        let timer: IntervalTimer?

        var currentSet: ExerciseSet? {
            sets.indices.contains(currentSetIndex) ? sets[currentSetIndex] : nil
        }
    }

    struct ExerciseSet: Decodable, Equatable {
        /// "Set 2 of 4".
        let position: String
        /// "Warmup", "Side 1 of 2", both, or empty.
        let kind: String
        /// What was logged, or the target: "8 reps", "115lb".
        let values: [String]
        let intensity: String?
        let isLogged: Bool
    }

    /// Running when `endsAt` is set, paused when `pausedRemaining` is.
    struct IntervalTimer: Decodable, Equatable {
        enum Phase: String, Decodable {
            case idle, setup, go, work, rest, complete
        }

        let phase: Phase
        let endsAt: Double?
        let pausedRemaining: Int?
    }
}
