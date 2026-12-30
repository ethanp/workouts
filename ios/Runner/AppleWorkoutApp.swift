import Foundation
import HealthKit
import os
import WorkoutKit

/// Puts the suggested walk-jog in Apple's Workout app on the Watch, which leads
/// and records it. At most one run of ours is there at a time.
@MainActor
final class AppleWorkoutApp {
  static let shared = AppleWorkoutApp()

  /// Lengths in whole seconds. Sent by `apple_workout_app.dart`, so the two
  /// change together.
  struct WalkJog {
    let title: String
    let openingWalkSeconds: Int
    let rounds: Int
    let jogSeconds: Int
    let walkSeconds: Int
    let closingWalkSeconds: Int

    init?(arguments: [String: Any]) {
      guard let title = arguments["title"] as? String,
            let openingWalkSeconds = arguments["openingWalkSeconds"] as? Int,
            let rounds = arguments["rounds"] as? Int,
            let jogSeconds = arguments["jogSeconds"] as? Int,
            let walkSeconds = arguments["walkSeconds"] as? Int,
            let closingWalkSeconds = arguments["closingWalkSeconds"] as? Int
      else { return nil }
      self.title = title
      self.openingWalkSeconds = openingWalkSeconds
      self.rounds = rounds
      self.jogSeconds = jogSeconds
      self.walkSeconds = walkSeconds
      self.closingWalkSeconds = closingWalkSeconds
    }

    var customWorkout: CustomWorkout {
      var round = [IntervalStep(.work, step: step("Jog", seconds: jogSeconds))]
      if walkSeconds > 0 {
        round.append(IntervalStep(.recovery, step: step("Walk", seconds: walkSeconds)))
      }
      return CustomWorkout(
        activity: .running,
        location: .outdoor,
        displayName: title,
        warmup: step("Warm-up walk", seconds: openingWalkSeconds),
        blocks: [IntervalBlock(steps: round, iterations: rounds)],
        cooldown: step("Easy walk", seconds: closingWalkSeconds)
      )
    }

    private func step(_ name: String, seconds: Int) -> WorkoutStep {
      WorkoutStep(goal: .time(Double(seconds), .seconds), displayName: name)
    }
  }

  private let log = Logger(subsystem: "me.ethanp.workouts", category: "AppleWorkoutApp")
  private var latestOffer: Task<String, Never>?

  private init() {}

  /// Offers `walkJog` for today in place of any run offered before, or none
  /// when it is nil. Does nothing until the person has allowed it. Returns an
  /// `AppleWorkoutAccess` name.
  func offer(_ walkJog: WalkJog?) async -> String {
    // One at a time: two at once could each add a run.
    let offer = Task { [latestOffer] in
      _ = await latestOffer?.value
      let access = await self.access
      if access == "allowed" { await self.replaceOfferedRun(with: walkJog) }
      return access
    }
    latestOffer = offer
    return await offer.value
  }

  /// Shows the system prompt the first time only.
  func requestAccess() async -> String {
    guard WorkoutScheduler.isSupported else { return "unavailable" }
    _ = await WorkoutScheduler.shared.requestAuthorization()
    return await access
  }

  private var access: String {
    get async {
      guard WorkoutScheduler.isSupported else { return "unavailable" }
      switch await WorkoutScheduler.shared.authorizationState {
      case .authorized: return "allowed"
      case .notDetermined: return "notAsked"
      case .denied, .restricted: return "denied"
      @unknown default: return "denied"
      }
    }
  }

  private func replaceOfferedRun(with walkJog: WalkJog?) async {
    let scheduler = WorkoutScheduler.shared
    let offered = await scheduler.scheduledWorkouts
    guard let walkJog else {
      if !offered.isEmpty { await scheduler.removeAllWorkouts() }
      return
    }
    let calendar = Calendar.current
    let wanted = WorkoutPlan.Workout.custom(walkJog.customWorkout)
    let today = calendar.dateComponents([.year, .month, .day], from: .now)
    // Left alone when it is there already, done or not, so opening the app
    // does not offer a finished run a second time.
    if offered.count == 1, let only = offered.first, only.plan.workout == wanted,
       only.date.year == today.year, only.date.month == today.month, only.date.day == today.day {
      log.notice("Already offered \(walkJog.title, privacy: .public)")
      return
    }
    if !offered.isEmpty { await scheduler.removeAllWorkouts() }
    await scheduler.schedule(
      WorkoutPlan(wanted),
      at: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: .now)
    )
    // Scheduling reports no failure of its own.
    let kept = await scheduler.scheduledWorkouts.count
    log.notice("Offered \(walkJog.title, privacy: .public), \(kept) scheduled")
  }
}
