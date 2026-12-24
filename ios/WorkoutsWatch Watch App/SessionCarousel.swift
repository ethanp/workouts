//
//  SessionCarousel.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// The active session, one swipe apart from closest to widest: the current
/// set, its exercise, its block, the whole session.
struct SessionCarousel: View {
    enum Page: Hashable {
        case set, exercise, block, session
    }

    @ObservedObject var workoutManager: WorkoutManager
    @ObservedObject var connectivity: PhoneConnectivity
    @State private var page: Page = .set

    /// Nil until the phone has sent the session being recorded.
    private var session: SessionFromPhone? { connectivity.activeSession }

    var body: some View {
        NavigationStack {
            TabView(selection: $page) {
                CurrentSetPage(session: session, connectivity: connectivity).tag(Page.set)
                CurrentExercisePage(session: session).tag(Page.exercise)
                CurrentBlockPage(session: session).tag(Page.block)
                CurrentSessionPage(session: session, workoutManager: workoutManager)
                    .tag(Page.session)
            }
            .tabViewStyle(.page)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HeartRateCorner(
                        bpm: workoutManager.currentHeartRate,
                        zones: session?.heartRateZones ?? [],
                        isPhoneConnected: connectivity.isConnected,
                        hasHealthProblem: workoutManager.healthProblem != nil
                    )
                }
            }
        }
    }
}

/// Stands in for the set, exercise and block pages when there is no current
/// exercise to show.
struct NoCurrentExercise: View {
    let session: SessionFromPhone?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: session == nil ? "iphone" : "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(session == nil ? Color.secondary : Color.green)
            Text(session == nil ? "Waiting for the iPhone" : "Every set is done")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
