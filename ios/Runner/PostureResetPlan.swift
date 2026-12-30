import Foundation

/// A one-minute move for the upper or lower crossed posture goal.
struct PostureMove: Equatable {
  let title: String
  let posture: String
  let how: String

  /// Upper and lower alternate, so moves in a row never work the same half.
  static let all: [PostureMove] = [
    PostureMove(
      title: "Doorway pec stretch", posture: "upper",
      how: "Forearms on the frame, step through, breathe for 60 s."),
    PostureMove(
      title: "Half-kneeling hip flexor stretch", posture: "lower",
      how: "Tuck your pelvis under and ease forward, 30 s each side."),
    PostureMove(
      title: "Chin tucks", posture: "upper",
      how: "Draw your chin straight back, hold, let go. Keep going for 60 s."),
    PostureMove(
      title: "Glute bridge", posture: "lower",
      how: "Ribs down, squeeze up, lower slowly. Keep going for 60 s."),
    PostureMove(
      title: "Wall slides", posture: "upper",
      how: "Back and arms on the wall, slide up and down for 60 s."),
    PostureMove(
      title: "Dead bug", posture: "lower",
      how: "Low back pressed down, reach opposite arm and leg for 60 s."),
  ]
}

struct PlannedPostureReset {
  let identifier: String
  let fireAt: DateComponents
  let moveIndex: Int

  /// Resets already marked done on the day this one arrives.
  let doneThatDay: Int

  var move: PostureMove { PostureMove.all[moveIndex] }
}

/// Which move arrives when: three a day, for the next two weeks. iOS keeps 64
/// pending notifications per app, so the plan stays well under that and is
/// renewed whenever the app is opened or a reset is answered.
struct PostureResetPlan {
  static let timesOfDay: [(hour: Int, minute: Int)] = [(10, 30), (14, 0), (17, 30)]
  static let daysAhead = 14
  static let identifierPrefix = "posture-reset-"

  let calendar: Calendar
  let now: Date
  let doneAt: [Date]

  var doneToday: Int {
    doneAt.filter { calendar.isDate($0, inSameDayAs: now) }.count
  }

  /// Only times still ahead of `now`.
  var upcoming: [PlannedPostureReset] {
    let today = calendar.startOfDay(for: now)
    return (0..<Self.daysAhead).flatMap { daysFromToday -> [PlannedPostureReset] in
      guard let day = calendar.date(byAdding: .day, value: daysFromToday, to: today) else {
        return []
      }
      return Self.timesOfDay.enumerated().compactMap { slot, time in
        var fireAt = calendar.dateComponents([.year, .month, .day], from: day)
        fireAt.hour = time.hour
        fireAt.minute = time.minute
        guard let fireDate = calendar.date(from: fireAt), fireDate > now else { return nil }
        return PlannedPostureReset(
          identifier: "\(Self.identifierPrefix)\(fireAt.year!)-\(fireAt.month!)-\(fireAt.day!)-\(slot)",
          fireAt: fireAt,
          moveIndex: moveIndex(day: day, slot: slot),
          doneThatDay: daysFromToday == 0 ? doneToday : 0
        )
      }
    }
  }

  /// Counts on from a fixed day, so the rotation does not restart each time the
  /// plan is renewed.
  private func moveIndex(day: Date, slot: Int) -> Int {
    let firstDay = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
    let dayNumber = calendar.dateComponents([.day], from: firstDay, to: day).day!
    let turn = dayNumber * Self.timesOfDay.count + slot
    let count = PostureMove.all.count
    return (turn % count + count) % count
  }
}
