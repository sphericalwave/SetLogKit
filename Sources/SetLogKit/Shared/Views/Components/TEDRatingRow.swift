//
//  TEDRatingRow.swift
//  SetLogKit
//
//  The one Technique / Effort / Discomfort picker: five levels, stepped by
//  description. `RatedSetForm` uses it, and an app with its own sheet can too.
//

import SwiftUI

/// The five rating levels on the stored 1–10 scale: level n is 2n, and any
/// stored value reads as the band it falls in (0, unrated, reads as 0).
public enum TEDLevel {
    public nonisolated static func level(_ value: Int) -> Int { value <= 0 ? 0 : min(5, (value + 1) / 2) }
    public nonisolated static func value(_ level: Int) -> Int { level * 2 }
}

/// One Technique, Effort or Discomfort picker, everywhere a set is
/// rated: a stepper through the five description bands, showing the
/// band's words (coloured on its scale) rather than a number. Stored on
/// the 1–10 scale as 2, 4, 6, 8, 10, so scores and progression read it
/// unchanged; an odd value already logged shows in its band and is kept
/// until stepped. `lowest: 0` lets Discomfort step down to none (0).
public struct TEDLevelStepper: View {
    let label: String
    @Binding var value: Int
    let colorFor: (Int) -> Color
    let describe: (Int) -> String
    let lowest: Int

    public init(label: String, value: Binding<Int>,
                colorFor: @escaping (Int) -> Color,
                describe: @escaping (Int) -> String,
                lowest: Int = 1) {
        self.label = label
        self._value = value
        self.colorFor = colorFor
        self.describe = describe
        self.lowest = lowest
    }

    private var level: Int { max(lowest, TEDLevel.level(value)) }
    private var words: String { level == 0 ? "none" : describe(value) }

    public var body: some View {
        VStack(spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(words)
                .font(.callout.weight(.semibold))
                .foregroundStyle(level == 0 ? Color.secondary : colorFor(value))
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.8)
            Stepper {
                EmptyView()
            } onIncrement: {
                if level < 5 { value = TEDLevel.value(level + 1) }
            } onDecrement: {
                if level > lowest { value = TEDLevel.value(level - 1) }
            }
            .labelsHidden()
            .accessibilityLabel(label)
            .accessibilityValue(words)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.vertical, 2)
    }
}

/// Technique, Effort and Discomfort side by side — the row every rated
/// set uses.
public struct TEDRatingRow: View {
    @Binding var rpt: Int
    @Binding var rpe: Int
    @Binding var rpd: Int
    /// 0 lets Discomfort step down to none.
    let lowestDiscomfort: Int

    public init(rpt: Binding<Int>, rpe: Binding<Int>, rpd: Binding<Int>, lowestDiscomfort: Int = 1) {
        self._rpt = rpt
        self._rpe = rpe
        self._rpd = rpd
        self.lowestDiscomfort = lowestDiscomfort
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 8) {
            TEDLevelStepper(label: "Technique", value: $rpt,
                            colorFor: FalseColor.technique, describe: TEDDescription.technique)
            TEDLevelStepper(label: "Effort", value: $rpe,
                            colorFor: FalseColor.exertion, describe: TEDDescription.exertion)
            TEDLevelStepper(label: "Discomfort", value: $rpd,
                            colorFor: FalseColor.discomfort, describe: TEDDescription.discomfort,
                            lowest: lowestDiscomfort)
        }
    }
}
