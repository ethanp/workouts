//
//  PhoneConnectivity.swift
//  WorkoutsWatch Watch App
//

import Combine
import Foundation
import WatchConnectivity

/// Handles communication with the iPhone app via WatchConnectivity.
final class PhoneConnectivity: NSObject, ObservableObject {
    static let shared = PhoneConnectivity()
    
    @Published private(set) var isConnected = false
    @Published private(set) var activeSessionId: String?
    @Published private(set) var samplingIntervalSeconds: TimeInterval = 5.0
    
    /// The latest session the phone sent, whichever session that was.
    @Published private var latestSession: SessionFromPhone?
    private var latestSessionSentAt: Double = 0

    /// What the phone says about the session being recorded; nil until it has
    /// said something about that one.
    var activeSession: SessionFromPhone? {
        latestSession?.sessionId == activeSessionId ? latestSession : nil
    }

    private override init() {
        super.init()
    }
    
    func activate() {
        guard WCSession.isSupported() else {
            isConnected = false
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    private func canSendMessages(on session: WCSession) -> Bool {
        guard session.activationState == .activated else {
            return false
        }
        return session.isReachable
    }
    
    /// Send a heart rate sample to the phone.
    func sendHeartRateSample(
        id: String,
        sessionId: String,
        bpm: Int,
        timestamp: Date,
        energyKcal: Double?,
        source: String = "watch"
    ) {
        let session = WCSession.default
        guard canSendMessages(on: session) else { return }
        
        let formatter = ISO8601DateFormatter()
        var payload: [String: Any] = [
            "id": id,
            "sessionId": sessionId,
            "bpm": bpm,
            "timestamp": formatter.string(from: timestamp),
            "source": source
        ]
        if let energy = energyKcal {
            payload["energyKcal"] = energy
        }
        
        session.sendMessage(["sample": payload], replyHandler: nil) { error in
            print("Failed to send HR sample: \(error.localizedDescription)")
        }
    }
    
    /// Tell the phone what the user just did on the Watch: `workoutStopped`,
    /// `workoutPaused` or `workoutResumed`.
    func sendCommandToPhone(_ command: String) {
        let session = WCSession.default
        guard canSendMessages(on: session) else { return }
        session.sendMessage(["command": command], replyHandler: nil) { error in
            print("Failed to send \(command): \(error.localizedDescription)")
        }
    }

    /// Send buffered samples (e.g., after reconnect).
    func sendBufferedSamples(_ samples: [[String: Any]]) {
        let session = WCSession.default
        guard canSendMessages(on: session), !samples.isEmpty else { return }
        session.sendMessage(["samples": samples], replyHandler: nil) { error in
            print("Failed to send buffered samples: \(error.localizedDescription)")
        }
    }
}

extension PhoneConnectivity: WCSessionDelegate {
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            self.isConnected = activationState == .activated && session.isReachable
            self.receiveSession(from: session.receivedApplicationContext)
        }
    }
    
    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            self.isConnected = session.isReachable
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        DispatchQueue.main.async { self.receiveSession(from: context) }
    }

    /// The phone sends each session both as a message and as the application
    /// context, so the same one arrives twice and an old one can arrive late.
    private func receiveSession(from message: [String: Any]) {
        guard let sentAt = message["sentAt"] as? Double, sentAt > latestSessionSentAt else { return }
        latestSessionSentAt = sentAt
        let previousPausedAt = activeSession?.pausedAt
        guard let json = message["session"] as? String else {
            latestSession = nil
            return
        }
        do {
            latestSession = try JSONDecoder().decode(SessionFromPhone.self, from: Data(json.utf8))
        } catch {
            print("Failed to read the session from the phone: \(error)")
        }
        // Only a change counts: a session sent before the phone heard about a
        // pause made here still says running, and must not undo that pause.
        guard let activeSession, activeSession.pausedAt != previousPausedAt else { return }
        NotificationCenter.default.post(name: .phonePauseChanged, object: nil)
    }

    func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        self.session(session, didReceiveMessage: message)
        replyHandler([:])
    }
    
    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        DispatchQueue.main.async {
            self.receiveSession(from: message)
            if let command = message["command"] as? String {
                switch command {
                case "startWorkout":
                    self.activeSessionId = message["sessionId"] as? String
                    NotificationCenter.default.post(name: .startWorkout, object: nil, userInfo: message)
                case "stopWorkout":
                    self.activeSessionId = nil
                    NotificationCenter.default.post(name: .stopWorkout, object: nil)
                default:
                    break
                }
            }
            if let interval = message["samplingIntervalSeconds"] as? TimeInterval {
                self.samplingIntervalSeconds = interval
            }
        }
    }
}

extension Notification.Name {
    static let startWorkout = Notification.Name("startWorkout")
    static let stopWorkout = Notification.Name("stopWorkout")
    static let phonePauseChanged = Notification.Name("phonePauseChanged")
}
