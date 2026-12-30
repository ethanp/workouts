//
//  HeartRateCorner.swift
//  WorkoutsWatch Watch App
//

import SwiftUI

/// Heart rate and its zone number, beside the clock on every page.
struct HeartRateCorner: View {
    /// Zero until the first reading arrives.
    let bpm: Int
    let zones: [SessionFromPhone.HeartRateZone]
    let isPhoneConnected: Bool
    let hasHealthProblem: Bool

    private var zone: SessionFromPhone.HeartRateZone? {
        zones.last { bpm >= $0.lowerBpm }
    }

    private var zoneColor: Color {
        guard let zone else { return .secondary }
        return Color(rgb: zone.rgb)
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: hasHealthProblem ? "heart.slash.fill" : "heart.fill")
                .font(.system(size: 12))
                .foregroundStyle(.red)
            Text(bpm > 0 ? "\(bpm)" : "--")
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
            if bpm > 0, !zones.isEmpty {
                Text(zone.map { "Z\($0.number)" } ?? "<Z1")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(zone == nil ? Color.secondary : Color.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(zone == nil ? Color.clear : zoneColor, in: .capsule)
            }
            if !isPhoneConnected {
                Image(systemName: "iphone.slash")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize()
        // Toolbar items sit lower than the clock; this lines the two up.
        .offset(y: -8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    private var spokenLabel: String {
        guard bpm > 0 else { return "No heart rate yet" }
        guard !zones.isEmpty else { return "Heart rate \(bpm)" }
        return "Heart rate \(bpm), " + (zone.map { "zone \($0.number)" } ?? "below zone 1")
    }
}

extension Color {
    init(rgb: Int) {
        self.init(
            red: Double(rgb >> 16 & 0xFF) / 255,
            green: Double(rgb >> 8 & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}
