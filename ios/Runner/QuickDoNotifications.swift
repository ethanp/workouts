import UIKit
import UserNotifications

/// The Lock Screen quick-dos: notifications with Done and Another. Handled
/// natively because both are answered without opening the app, when no Flutter
/// engine may be running. A Done is held here until the app saves it.
final class QuickDoNotifications {
  static let shared = QuickDoNotifications()

  private static let category = "quick-do"
  private static let doneAction = "quick-do-done"
  private static let anotherAction = "quick-do-another"
  private static let identifierPrefix = "quick-do-"
  /// Notifications scheduled by builds before the app owned the plan.
  private static let retiredPrefix = "posture-reset-"
  private static let slotKey = "slot"
  private static let moveKey = "move"
  private static let enabledKey = "postureResetsEnabled"
  private static let planKey = "quickDoPlan"
  private static let doneKey = "quickDoDoneAnswers"

  private var center: UNUserNotificationCenter { .current() }
  private var defaults: UserDefaults { .standard }

  /// On unless switched off in Settings.
  private var isEnabled: Bool {
    defaults.object(forKey: Self.enabledKey) as? Bool ?? true
  }

  private var plan: QuickDoPlan? {
    guard let stored = defaults.data(forKey: Self.planKey) else { return nil }
    return try? JSONDecoder().decode(QuickDoPlan.self, from: stored)
  }

  /// Done answers the app has not saved yet: id, move and done_at.
  var doneAnswers: [[String: String]] {
    defaults.array(forKey: Self.doneKey) as? [[String: String]] ?? []
  }

  func forgetDoneAnswers(ids: [String]) {
    defaults.set(doneAnswers.filter { !ids.contains($0["id"] ?? "") }, forKey: Self.doneKey)
  }

  /// Registers the two buttons.
  func start() {
    center.getNotificationCategories { [center] categories in
      let actions = [
        UNNotificationAction(identifier: Self.doneAction, title: "Done"),
        UNNotificationAction(identifier: Self.anotherAction, title: "Another"),
      ]
      let quickDoCategory = UNNotificationCategory(
        identifier: Self.category, actions: actions, intentIdentifiers: [])
      // Setting replaces the whole set, so keep what others registered.
      center.setNotificationCategories(categories.union([quickDoCategory]))
    }
  }

  /// Takes the app's plan and replaces every pending quick-do with it. The
  /// first time, iOS asks to allow notifications.
  func schedule(_ arguments: Any?, completion: @escaping () -> Void) throws {
    let json = try JSONSerialization.data(withJSONObject: arguments ?? [:])
    _ = try JSONDecoder().decode(QuickDoPlan.self, from: json)
    defaults.set(json, forKey: Self.planKey)
    renew(completion: completion)
  }

  func setEnabled(_ enabled: Bool, completion: @escaping () -> Void) {
    defaults.set(enabled, forKey: Self.enabledKey)
    renew(completion: completion)
  }

  func status(completion: @escaping ([String: Any]) -> Void) {
    center.getNotificationSettings { [weak self] settings in
      guard let self else { return }
      completion([
        "enabled": self.isEnabled,
        "notificationsDenied": settings.authorizationStatus == .denied,
      ])
    }
  }

  /// False when the response is not to a quick-do.
  func answer(_ response: UNNotificationResponse, completion: @escaping () -> Void) -> Bool {
    // iOS wants its completion handler called on the main thread.
    let finish = { DispatchQueue.main.async(execute: completion) }
    let content = response.notification.request.content
    guard content.categoryIdentifier == Self.category else { return false }
    let shownIdentifier = response.notification.request.identifier
    let slot = content.userInfo[Self.slotKey] as? String ?? ""
    let shownMove = content.userInfo[Self.moveKey] as? String ?? ""
    switch response.actionIdentifier {
    case Self.doneAction:
      let answered = [
        "id": slot, "move": shownMove, "done_at": ISO8601DateFormatter().string(from: Date()),
      ]
      defaults.set(doneAnswers.filter { $0["id"] != slot } + [answered], forKey: Self.doneKey)
      center.removeDeliveredNotifications(withIdentifiers: [shownIdentifier])
      renew(completion: finish)
    case Self.anotherAction:
      center.removeDeliveredNotifications(withIdentifiers: [shownIdentifier])
      guard let next = plan?.move(after: shownMove) else {
        finish()
        return true
      }
      let request = UNNotificationRequest(
        identifier: "\(Self.identifierPrefix)another",
        content: notificationContent(
          slot: slot, move: next.move, title: next.title, subtitle: next.subtitle, how: next.how,
          doneThatDay: 0),
        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
      center.add(request) { _ in finish() }
    default:
      // Opened by tapping it: the app comes forward and renews the plan.
      finish()
    }
    return true
  }

  /// Replaces every pending quick-do with the stored plan's unanswered ones, or
  /// with none when switched off or not allowed.
  private func renew(completion: @escaping () -> Void) {
    center.getPendingNotificationRequests { [weak self] pending in
      guard let self else { return completion() }
      self.center.removePendingNotificationRequests(
        withIdentifiers: pending.map(\.identifier).filter {
          $0.hasPrefix(Self.identifierPrefix) || $0.hasPrefix(Self.retiredPrefix)
        })
      guard self.isEnabled, let plan = self.plan else { return completion() }
      self.center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        guard granted else { return completion() }
        let answeredSlots = Set(self.doneAnswers.compactMap { $0["id"] })
        let added = DispatchGroup()
        for reminder in plan.reminders where !answeredSlots.contains(reminder.id) {
          added.enter()
          let day = String(reminder.id.prefix(10))
          let request = UNNotificationRequest(
            identifier: "\(Self.identifierPrefix)\(reminder.id)",
            content: self.notificationContent(
              slot: reminder.id, move: reminder.move, title: reminder.title,
              subtitle: reminder.subtitle, how: reminder.how,
              doneThatDay: reminder.doneThatDay
                + answeredSlots.filter { $0.hasPrefix(day) }.count),
            trigger: UNCalendarNotificationTrigger(dateMatching: reminder.fireAt, repeats: false))
          self.center.add(request) { _ in added.leave() }
        }
        added.notify(queue: .main, execute: completion)
      }
    }
  }

  private func notificationContent(
    slot: String, move: String, title: String, subtitle: String, how: String, doneThatDay: Int
  ) -> UNNotificationContent {
    let content = UNMutableNotificationContent()
    content.title = title
    content.subtitle = subtitle
    content.body = doneThatDay == 0 ? how : "\(how) \(doneThatDay) done today."
    content.sound = .default
    content.categoryIdentifier = Self.category
    content.userInfo = [Self.slotKey: slot, Self.moveKey: move]
    return content
  }
}
