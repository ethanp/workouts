//
//  PageParts.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// A page that may be taller than the screen. It ends above the page dots, so
/// text never runs through them.
struct CarouselScrollView<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
        }
        .clipped()
        .endingAbovePageDots()
    }
}

extension View {
    /// Uses the space down to the carousel's page dots, and no further.
    func endingAbovePageDots() -> some View {
        padding(.bottom, 14).ignoresSafeArea(edges: .bottom)
    }
}

/// The title of a carousel page and the line under it.
struct PageHeading: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .lineLimit(3)
                .minimumScaleFactor(0.7)
            if !detail.isEmpty {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A HealthKit failure in full. Place it in a scroll view: the text can be
/// taller than the screen.
struct HealthProblemText: View {
    let problem: String

    var body: some View {
        Text(problem)
            .font(.footnote)
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Leads a row for a set, exercise or block: done, current, or still ahead.
struct ProgressMark: View {
    let isComplete: Bool
    let isCurrent: Bool

    var body: some View {
        Image(systemName: isComplete ? "checkmark.circle.fill" : isCurrent ? "circle.inset.filled" : "circle")
            .font(.footnote)
            .foregroundStyle(isComplete ? Color.green : isCurrent ? Color.accentColor : Color.secondary)
            .accessibilityLabel(isComplete ? "Done" : isCurrent ? "Current" : "Ahead")
    }
}
