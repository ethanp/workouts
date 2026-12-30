import Foundation
import os
import WatchConnectivity

final class WatchSessionManager: NSObject, WCSessionDelegate {
  static let shared = WatchSessionManager()

  private weak var connectivityHandler: WatchConnectivityStreamHandler?
  private weak var heartRateHandler: HeartRateStreamHandler?
  private weak var watchCommandHandler: WatchCommandStreamHandler?
  private let dateFormatter = ISO8601DateFormatter()
  private let log = Logger(subsystem: "me.ethanp.workouts", category: "WatchConnectivity")

  /// The start command of the workout in progress on the phone. The watch app
  /// may be installed or opened after the workout began, so the command is
  /// re-sent each time the watch becomes reachable until the workout stops. The
  /// watch ignores a start for the session it is already recording. Touched on
  /// the main queue only.
  private var activeStartWorkoutMessage: [String: Any]?

  /// What the watch should show about the session. Kept so it can be sent again
  /// when the connection activates or the watch comes back. Main queue only.
  private var latestSessionMessage: [String: Any]?

  private override init() {
    super.init()
  }

  func configureSession(
    connectivityHandler: WatchConnectivityStreamHandler,
    heartRateHandler: HeartRateStreamHandler,
    watchCommandHandler: WatchCommandStreamHandler
  ) {
    self.connectivityHandler = connectivityHandler
    self.heartRateHandler = heartRateHandler
    self.watchCommandHandler = watchCommandHandler
    guard WCSession.isSupported() else {
      connectivityHandler.send(isConnected: false)
      return
    }
    let session = WCSession.default
    session.delegate = self
    session.activate()
    publishConnectionState(for: session)
  }

  /// Connected means the watch app can receive a command right now. A paired
  /// watch whose app is not open is not connected: a start sent to it is lost.
  private func publishConnectionState(for session: WCSession) {
    connectivityHandler?.send(isConnected: canSendMessages(on: session))
  }

  private func canSendMessages(on session: WCSession) -> Bool {
    guard session.activationState == .activated else {
      return false
    }
    return session.isReachable
  }

  func sendStartWorkout(sessionId: String, samplingIntervalSeconds: Double = 5.0, result: @escaping FlutterResult) {
    sendWorkoutCommand(
      "startWorkout",
      fields: ["sessionId": sessionId, "samplingIntervalSeconds": samplingIntervalSeconds],
      result: result
    )
  }

  /// Shows the session on the watch, or clears it when `json` is nil. The
  /// watch also pauses and resumes its recording to match. The
  /// application context carries the latest one to a watch that is not
  /// reachable; the message makes a reachable watch update at once. The watch
  /// uses `sentAt` to drop whichever arrives second or late.
  func showSession(json: String?) {
    var message: [String: Any] = ["sentAt": Date().timeIntervalSince1970]
    message["session"] = json
    latestSessionMessage = message
    sendLatestSession()
  }

  private func sendLatestSession() {
    let session = WCSession.default
    guard let message = latestSessionMessage, session.activationState == .activated else { return }
    do {
      try session.updateApplicationContext(message)
    } catch {
      log.info("Session not kept for the watch: \(error.localizedDescription)")
    }
    if canSendMessages(on: session) {
      deliver(message)
    }
  }

  func sendStopWorkout(result: @escaping FlutterResult) {
    sendWorkoutCommand("stopWorkout", result: result)
  }

  private func sendWorkoutCommand(
    _ command: String,
    fields: [String: Any] = [:],
    result: @escaping FlutterResult
  ) {
    var message = fields
    message["command"] = command
    if command == "stopWorkout" {
      activeStartWorkoutMessage = nil
    }
    if command == "startWorkout" {
      activeStartWorkoutMessage = message
    }
    guard canSendMessages(on: WCSession.default) else {
      result(FlutterError(code: "watch_unreachable", message: "Watch is not reachable", details: nil))
      return
    }
    deliver(message)
    result(nil)
  }

  private func deliver(_ message: [String: Any]) {
    WCSession.default.sendMessage(message, replyHandler: nil) { [log] error in
      log.error("Watch command failed: \(error.localizedDescription)")
    }
  }

  private func resendActiveWorkout(on session: WCSession) {
    DispatchQueue.main.async { [self] in
      sendLatestSession()
      guard let message = activeStartWorkoutMessage, canSendMessages(on: session) else {
        return
      }
      deliver(message)
    }
  }

  func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
    publishConnectionState(for: session)
    DispatchQueue.main.async { self.sendLatestSession() }
  }

  func sessionDidBecomeInactive(_ session: WCSession) {
    publishConnectionState(for: session)
  }

  func sessionDidDeactivate(_ session: WCSession) {
    connectivityHandler?.send(isConnected: false)
    session.activate()
  }

  func sessionReachabilityDidChange(_ session: WCSession) {
    publishConnectionState(for: session)
    resendActiveWorkout(on: session)
  }

  func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
    if let command = message["command"] as? String {
      if command == "workoutStopped" {
        DispatchQueue.main.async { self.activeStartWorkoutMessage = nil }
      }
      watchCommandHandler?.send(command: message)
      return
    }
    if let samples = message["samples"] as? [[String: Any]] {
      samples.forEach { sendHeartRateSample($0) }
      return
    }
    if let sample = message["sample"] as? [String: Any] {
      sendHeartRateSample(sample)
      return
    }
    sendHeartRateSample(message)
  }

  /// Set marks made while the phone was out of reach.
  func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
    watchCommandHandler?.send(command: userInfo)
  }

  private func sendHeartRateSample(_ payload: [String: Any]) {
    guard let bpm = payload["bpm"] as? Int else { return }
    let sessionId = payload["sessionId"] as? String ?? "unknown"
    let source = payload["source"] as? String ?? "watch"
    let energyKcal = payload["energyKcal"] as? Double

    let timestamp: String
    if let raw = payload["timestamp"] as? String {
      timestamp = raw
    } else {
      timestamp = dateFormatter.string(from: Date())
    }

    heartRateHandler?.send(sample: [
      "id": payload["id"] as? String ?? UUID().uuidString,
      "sessionId": sessionId,
      "timestamp": timestamp,
      "bpm": bpm,
      "energyKcal": energyKcal as Any,
      "source": source
    ])
  }
}
