//
//  WorkoutManager.swift
//  WorkoutsWatch Watch App
//

import Combine
import Foundation
import HealthKit

/// Manages an HKWorkoutSession to stream live heart rate data.
final class WorkoutManager: NSObject, ObservableObject {
    static let shared = WorkoutManager()
    
    private let healthStore = HKHealthStore()
    private var workoutSession: HKWorkoutSession?
    private var workoutBuilder: HKLiveWorkoutBuilder?
    private var cancellables = Set<AnyCancellable>()
    
    @Published private(set) var currentHeartRate: Int = 0
    @Published private(set) var isActive = false
    /// What was last asked for, here or on the phone. HealthKit catches up a
    /// moment later, through `matchHealthKitToPause`.
    @Published private(set) var isPaused = false
    @Published private(set) var elapsedSeconds: Int = 0
    @Published private(set) var totalCalories: Double = 0
    /// What HealthKit last refused to do for this workout.
    @Published private(set) var healthProblem: String?
    
    /// True from asking HealthKit to start, pause or resume until it answers.
    /// It rejects a second request made before then.
    private var isAwaitingHealthKit = false
    private var sessionId: String = ""
    private var sampleBuffer: [[String: Any]] = []
    private var samplingTimer: Timer?
    
    private override init() {
        super.init()
        setupNotificationObservers()
    }
    
    private func setupNotificationObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStartWorkout(_:)),
            name: .startWorkout,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleStopWorkout),
            name: .stopWorkout,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(followPhonePause),
            name: .phonePauseChanged,
            object: nil
        )
    }
    
    func requestAuthorization() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        
        let typesToShare: Set<HKSampleType> = [HKObjectType.workoutType()]
        let typesToRead: Set<HKObjectType> = [
            HKQuantityType.quantityType(forIdentifier: .heartRate)!,
            HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned)!
        ]
        
        do {
            try await healthStore.requestAuthorization(toShare: typesToShare, read: typesToRead)
            return true
        } catch {
            print("HealthKit authorization failed: \(error)")
            return false
        }
    }
    
    @objc private func handleStartWorkout(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let sessionId = userInfo["sessionId"] as? String else { return }
        // A session begun before the Health prompt is answered collects no heart rate.
        Task { @MainActor in
            _ = await requestAuthorization()
            startWorkout(sessionId: sessionId)
        }
    }
    
    @objc private func handleStopWorkout() {
        stopWorkout()
    }
    
    /// Pauses or resumes to match the session on the phone. Does nothing until
    /// the phone has sent the session being recorded.
    @objc private func followPhonePause() {
        guard let session = PhoneConnectivity.shared.activeSession else { return }
        isPaused = session.pausedAt != nil
        matchHealthKitToPause()
    }
    
    /// Asks HealthKit to pause or resume when the workout is not already as
    /// `isPaused` says. While a request is unanswered this does nothing, and the
    /// answer calls it again.
    private func matchHealthKitToPause() {
        guard let workoutSession, !isAwaitingHealthKit else { return }
        switch workoutSession.state {
        case .running where isPaused:
            isAwaitingHealthKit = true
            workoutSession.pause()
        case .paused where !isPaused:
            isAwaitingHealthKit = true
            workoutSession.resume()
        default:
            break
        }
    }
    
    func startWorkout(sessionId: String) {
        if self.sessionId == sessionId, let workoutSession, workoutSession.state != .ended {
            return
        }
        stopWorkout()
        self.sessionId = sessionId
        isPaused = false
        
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        
        do {
            let session = try HKWorkoutSession(healthStore: healthStore, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            workoutSession = session
            workoutBuilder = builder
            
            session.delegate = self
            builder.delegate = self
            builder.dataSource = HKLiveWorkoutDataSource(
                healthStore: healthStore,
                workoutConfiguration: configuration
            )
            
            let startDate = Date()
            isAwaitingHealthKit = true
            session.startActivity(with: startDate)
            followPhonePause()
            builder.beginCollection(withStart: startDate) { [weak self] success, error in
                DispatchQueue.main.async {
                    guard let self, self.workoutSession === session else { return }
                    guard success else {
                        self.healthProblem = "Heart rate: \(error?.localizedDescription ?? "collection failed")"
                        return
                    }
                    self.isActive = true
                    self.elapsedSeconds = 0
                    self.startSamplingTimer()
                }
            }
        } catch {
            print("Failed to start workout: \(error)")
            healthProblem = "Workout: \(error.localizedDescription)"
        }
    }
    
    /// Ends and saves the workout being recorded. Does nothing when there is
    /// none: the phone answers a stop made here with a stop of its own.
    func stopWorkout(notifyPhone: Bool = false) {
        healthProblem = nil
        guard let session = workoutSession, let builder = workoutBuilder else { return }
        workoutSession = nil
        workoutBuilder = nil
        samplingTimer?.invalidate()
        samplingTimer = nil
        isAwaitingHealthKit = false
        isActive = false
        isPaused = false
        currentHeartRate = 0
        totalCalories = 0
        flushBuffer()
        
        // HealthKit ends a workout itself when another app starts one.
        if session.state != .ended { session.end() }
        builder.endCollection(withEnd: Date()) { _, _ in
            builder.finishWorkout { _, _ in
                guard notifyPhone else { return }
                DispatchQueue.main.async {
                    PhoneConnectivity.shared.sendCommandToPhone("workoutStopped")
                }
            }
        }
    }
    
    func pauseWorkout(notifyPhone: Bool = false) {
        isPaused = true
        matchHealthKitToPause()
        if notifyPhone {
            PhoneConnectivity.shared.sendCommandToPhone("workoutPaused")
        }
    }

    func resumeWorkout(notifyPhone: Bool = false) {
        isPaused = false
        matchHealthKitToPause()
        if notifyPhone {
            PhoneConnectivity.shared.sendCommandToPhone("workoutResumed")
        }
    }
    
    private func startSamplingTimer() {
        samplingTimer?.invalidate()
        let interval = PhoneConnectivity.shared.samplingIntervalSeconds
        samplingTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.sendCurrentHeartRate()
        }
    }
    
    private func sendCurrentHeartRate() {
        guard currentHeartRate > 0, !sessionId.isEmpty else { return }
        
        let sample: [String: Any] = [
            "id": UUID().uuidString,
            "sessionId": sessionId,
            "bpm": currentHeartRate,
            "timestamp": ISO8601DateFormatter().string(from: Date()),
            "energyKcal": totalCalories,
            "source": "watch"
        ]
        
        if PhoneConnectivity.shared.isConnected {
            PhoneConnectivity.shared.sendHeartRateSample(
                id: sample["id"] as! String,
                sessionId: sessionId,
                bpm: currentHeartRate,
                timestamp: Date(),
                energyKcal: totalCalories
            )
        } else {
            sampleBuffer.append(sample)
        }
    }
    
    private func flushBuffer() {
        guard !sampleBuffer.isEmpty else { return }
        PhoneConnectivity.shared.sendBufferedSamples(sampleBuffer)
        sampleBuffer.removeAll()
    }
    
    private func updateHeartRate(from statistics: HKStatistics?) {
        guard let statistics = statistics,
              let quantity = statistics.mostRecentQuantity() else { return }
        let bpm = Int(quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute())))
        DispatchQueue.main.async {
            self.currentHeartRate = bpm
        }
    }
    
    private func updateCalories(from statistics: HKStatistics?) {
        guard let statistics = statistics,
              let quantity = statistics.sumQuantity() else { return }
        let kcal = quantity.doubleValue(for: .kilocalorie())
        DispatchQueue.main.async {
            self.totalCalories = kcal
        }
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async {
            // A workout that was stopped or replaced still reports its end.
            guard workoutSession === self.workoutSession else { return }
            switch toState {
            case .running, .paused:
                self.isActive = true
                if self.isAwaitingHealthKit {
                    self.isAwaitingHealthKit = false
                    self.matchHealthKitToPause()
                } else {
                    // Nobody asked here, so the Watch itself paused or resumed.
                    self.isPaused = toState == .paused
                }
            case .ended:
                self.isAwaitingHealthKit = false
                self.isActive = false
                self.isPaused = false
            default:
                break
            }
        }
    }
    
    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        print("Workout session failed: \(error)")
        DispatchQueue.main.async {
            guard workoutSession === self.workoutSession else { return }
            self.healthProblem = "Workout: \(error.localizedDescription)"
            self.isAwaitingHealthKit = false
            self.isPaused = workoutSession.state == .paused
        }
    }
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        for type in collectedTypes {
            guard let quantityType = type as? HKQuantityType else { continue }
            let statistics = workoutBuilder.statistics(for: quantityType)
            
            switch quantityType {
            case HKQuantityType.quantityType(forIdentifier: .heartRate):
                updateHeartRate(from: statistics)
            case HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned):
                updateCalories(from: statistics)
            default:
                break
            }
        }
    }
    
    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {
        // Handle workout events if needed
    }
}
