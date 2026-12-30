//
//  ContentView.swift
//  WorkoutsWatch Watch App
//
//  Created by Ethan Petuchowski on 1/19/26.
//

import SwiftUI

struct ContentView: View {
    @ObservedObject private var connectivity = PhoneConnectivity.shared
    @ObservedObject private var workoutManager = WorkoutManager.shared
    @State private var hasRequestedAuth = false
    
    var body: some View {
        Group {
            if workoutManager.isActive {
                SessionCarousel(workoutManager: workoutManager, connectivity: connectivity)
            } else {
                WorkoutIdleView(
                    connectivity: connectivity,
                    healthProblem: workoutManager.healthProblem
                )
            }
        }
        .onAppear {
            connectivity.activate()
            requestHealthKitAuth()
        }
    }
    
    private func requestHealthKitAuth() {
        guard !hasRequestedAuth else { return }
        hasRequestedAuth = true
        Task {
            _ = await workoutManager.requestAuthorization()
        }
    }
}

/// Displayed when no workout is active
struct WorkoutIdleView: View {
    @ObservedObject var connectivity: PhoneConnectivity
    let healthProblem: String?
    
    var body: some View {
        if let healthProblem {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Not recording", systemImage: "heart.slash.fill")
                        .font(.headline)
                    HealthProblemText(problem: healthProblem)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
            }
        } else {
            readyForWorkout
        }
    }

    private var readyForWorkout: some View {
        VStack(spacing: 12) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.largeTitle)
                .foregroundColor(.accentColor)
            
            if connectivity.activeSessionId != nil {
                Text("Workout starting...")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                Text("Start a workout\non your iPhone")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Label(
                connectivity.isConnected ? "iPhone connected" : "iPhone not connected",
                systemImage: connectivity.isConnected ? "iphone" : "iphone.slash"
            )
            .font(.caption2)
            .foregroundColor(connectivity.isConnected ? .green : .secondary)
        }
        .frame(maxHeight: .infinity)
    }
}

#Preview {
    ContentView()
}
