import Foundation

/// A one-minute move as the app describes it.
struct QuickDoMove: Codable, Equatable {
  let move: String
  let title: String
  let subtitle: String
  let how: String
}

/// One quick-do still to be sent.
struct QuickDoReminder: Codable, Equatable {
  /// The day and slot, such as 2026-12-30-1.
  let id: String
  let year: Int
  let month: Int
  let day: Int
  let hour: Int
  let minute: Int
  let move: String
  let title: String
  let subtitle: String
  let how: String

  /// Already marked done on the day this one arrives.
  let doneThatDay: Int

  var fireAt: DateComponents {
    DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
  }
}

/// What the app last asked to have sent. The app decides which move comes when.
struct QuickDoPlan: Codable, Equatable {
  let reminders: [QuickDoReminder]

  /// What Another steps through.
  let moves: [QuickDoMove]

  func move(after shown: String) -> QuickDoMove? {
    let shownIndex = moves.firstIndex { $0.move == shown } ?? -1
    return moves.isEmpty ? nil : moves[(shownIndex + 1) % moves.count]
  }
}
