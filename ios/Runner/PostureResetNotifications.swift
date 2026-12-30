import UIKit
import UserNotifications

/// The Lock Screen posture resets: notifications with Done and Another. Handled
/// natively because both are answered without opening the app, when no Flutter
/// engine may be running. The answers live on this phone only.
final class PostureResetNotifications {
  static let shared = PostureResetNotifications()

  private static let category = "posture-reset"
  private static let doneAction = "posture-reset-done"
  private static let anotherAction = "posture-reset-another"
  private static let moveIndexKey = "moveIndex"
  private static let enabledKey = "postureResetsEnabled"
  private static let doneAtKey = "postureResetsDoneAt"

  private var center: UNUserNotificationCenter { .current() }
  private var defaults: UserDefaults { .standard }

  /// On unless switched off in Settings.
  private var isEnabled: Bool {
    defaults.object(forKey: Self.enabledKey) as? Bool ?? true
  }

  private var plan: PostureResetPlan {
    PostureResetPlan(
      calendar: .current,
      now: Date(),
      doneAt: defaults.array(forKey: Self.doneAtKey) as? [Date] ?? []
    )
  }

  /// Registers the two buttons, and renews the plan each time the app comes
  /// forward. The first time, iOS asks to allow notifications.
  func start() {
    center.getNotificationCategories { [center] categories in
      let actions = [
        UNNotificationAction(identifier: Self.doneAction, title: "Done"),
        UNNotificationAction(identifier: Self.anotherAction, title: "Another"),
      ]
      let resetCategory = UNNotificationCategory(
        identifier: Self.category, actions: actions, intentIdentifiers: [])
      // Setting replaces the whole set, so keep what others registered.
      center.setNotificationCategories(categories.union([resetCategory]))
    }
    NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.renew {}
    }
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
        "doneToday": self.plan.doneToday,
      ])
    }
  }

  /// False when the response is not to a posture reset.
  func answer(_ response: UNNotificationResponse, completion: @escaping () -> Void) -> Bool {
    // iOS wants its completion handler called on the main thread.
    let finish = { DispatchQueue.main.async(execute: completion) }
    let content = response.notification.request.content
    guard content.categoryIdentifier == Self.category else { return false }
    let shownIdentifier = response.notification.request.identifier
    switch response.actionIdentifier {
    case Self.doneAction:
      let now = Date()
      let doneToday = (defaults.array(forKey: Self.doneAtKey) as? [Date] ?? [])
        .filter { Calendar.current.isDate($0, inSameDayAs: now) }
      defaults.set(doneToday + [now], forKey: Self.doneAtKey)
      center.removeDeliveredNotifications(withIdentifiers: [shownIdentifier])
      renew(completion: finish)
    case Self.anotherAction:
      let shownIndex = content.userInfo[Self.moveIndexKey] as? Int ?? 0
      center.removeDeliveredNotifications(withIdentifiers: [shownIdentifier])
      let request = UNNotificationRequest(
        identifier: "\(PostureResetPlan.identifierPrefix)another",
        content: notificationContent(
          moveIndex: (shownIndex + 1) % PostureMove.all.count, doneThatDay: plan.doneToday),
        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
      center.add(request) { _ in finish() }
    default:
      // Opened by tapping it: the app comes forward and renews the plan.
      finish()
    }
    return true
  }

  /// Replaces every pending reset with the current plan, or with none when
  /// switched off or not allowed.
  private func renew(completion: @escaping () -> Void) {
    center.getPendingNotificationRequests { [weak self] pending in
      guard let self else { return completion() }
      self.center.removePendingNotificationRequests(
        withIdentifiers: pending.map(\.identifier)
          .filter { $0.hasPrefix(PostureResetPlan.identifierPrefix) })
      guard self.isEnabled else { return completion() }
      self.center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
        guard granted else { return completion() }
        let added = DispatchGroup()
        for reset in self.plan.upcoming {
          added.enter()
          let request = UNNotificationRequest(
            identifier: reset.identifier,
            content: self.notificationContent(
              moveIndex: reset.moveIndex, doneThatDay: reset.doneThatDay),
            trigger: UNCalendarNotificationTrigger(dateMatching: reset.fireAt, repeats: false))
          self.center.add(request) { _ in added.leave() }
        }
        added.notify(queue: .main, execute: completion)
      }
    }
  }

  private func notificationContent(moveIndex: Int, doneThatDay: Int) -> UNNotificationContent {
    let move = PostureMove.all[moveIndex]
    let content = UNMutableNotificationContent()
    content.title = move.title
    content.subtitle = "1 minute reset for your \(move.posture) posture"
    content.body =
      doneThatDay == 0 ? move.how : "\(move.how) \(doneThatDay) done today."
    content.sound = .default
    content.categoryIdentifier = Self.category
    content.userInfo = [Self.moveIndexKey: moveIndex]
    return content
  }
}
