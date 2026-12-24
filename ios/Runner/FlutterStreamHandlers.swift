import Flutter
import Foundation

final class HealthInventoryProgressStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  func send(_ payload: [String: Any]) {
    if Thread.isMainThread {
      eventSink?(payload)
      return
    }
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(payload)
    }
  }
}

final class HeartRateStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  func send(sample: [String: Any]) {
    eventSink?(sample)
  }
}

final class WatchCommandStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?

  /// Sets marked on the watch before Flutter listened. iOS can launch the app
  /// in the background just to receive one, and quit it before it is opened, so
  /// they are kept on disk. Main queue only.
  private var waitingSetMarks: [[String: Any]] {
    get { UserDefaults.standard.array(forKey: "waitingSetMarks") as? [[String: Any]] ?? [] }
    set { UserDefaults.standard.set(newValue, forKey: "waitingSetMarks") }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    waitingSetMarks.forEach { events($0) }
    waitingSetMarks = []
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  /// The other commands name no session, so one that waited could stop or pause
  /// a later session. Only set marks wait.
  func send(command: [String: Any]) {
    DispatchQueue.main.async { [self] in
      if let eventSink {
        eventSink(command)
      } else if command["command"] as? String == "markSet" {
        waitingSetMarks.append(command)
      }
    }
  }
}

final class WatchConnectivityStreamHandler: NSObject, FlutterStreamHandler {
  private var eventSink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    events(false)
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  func send(isConnected: Bool) {
    eventSink?(isConnected)
  }
}
