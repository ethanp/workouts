//
//  PhoneConnectivity.swift
//  WorkoutsWatch Watch App
//

import Combine
import Foundation
import WatchConnectivity
import WatchKit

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

    /// A set completed or undone here that the phone has not recorded yet.
    @Published private(set) var unconfirmedMark: SetMark?

    struct SetMark: Equatable {
        let set: SessionFromPhone.SetReference
        /// False when the set was undone.
        let isDone: Bool
        let markedAt: Date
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

    /// Asks the phone to log the set, or to remove its log. The page changes only
    /// once the phone answers with the new session. A mark made out of reach is
    /// queued by the system and arrives later; the phone ignores repeats.
    func markSet(_ set: SessionFromPhone.SetReference, isDone: Bool) {
        guard let sessionId = activeSessionId else { return }
        let mark = SetMark(set: set, isDone: isDone, markedAt: .now)
        unconfirmedMark = mark
        let message: [String: Any] = [
            "command": "markSet",
            "sessionId": sessionId,
            "blockId": set.blockId,
            "exerciseId": set.exerciseId,
            "setIndex": set.setIndex,
            "isDone": isDone,
            "markedAt": mark.markedAt.timeIntervalSince1970
        ]
        let session = WCSession.default
        guard canSendMessages(on: session) else {
            session.transferUserInfo(message)
            return
        }
        session.sendMessage(message, replyHandler: nil) { error in
            print("Queued a set mark: \(error.localizedDescription)")
            session.transferUserInfo(message)
        }
        giveUpOnUnconfirmedMarkAfterDelay()
    }

    /// The phone answers within a second or so. If it does not, or ignored the
    /// mark, let the user try again instead of waiting forever.
    private func giveUpOnUnconfirmedMarkAfterDelay() {
        guard let waitingFor = unconfirmedMark else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
            guard self.isConnected, self.unconfirmedMark == waitingFor else { return }
            self.unconfirmedMark = nil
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
            if self.isConnected { self.giveUpOnUnconfirmedMarkAfterDelay() }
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
            unconfirmedMark = nil
            return
        }
        do {
            latestSession = try JSONDecoder().decode(SessionFromPhone.self, from: Data(json.utf8))
        } catch {
            print("Failed to read the session from the phone: \(error)")
        }
        if let mark = unconfirmedMark, activeSession?.isLogged(mark.set) == mark.isDone {
            unconfirmedMark = nil
            WKInterfaceDevice.current().play(mark.isDone ? .success : .click)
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
