//
//  WeightSetupEquipment.swift
//  SetLogKit
//
//  Shared EquipmentModel: added load (lbs), a free-text setup note (box
//  height, band, deficit), and an optional equipment angle (degrees).
//  Plugs into RatedSetForm. Payload is a transport only — host apps store
//  the fields on their own SetLog (no persistence opinion here).
//  `weightLbs` is signed: positive is added load, negative is assistance
//  (band/machine-assisted reps). `angleDeg` is signed: positive is incline,
//  negative is decline.
//

import SwiftUI
import EquipmentKit
import SwKeyboard

/// Context for the weight/angle input, injected by the host app's set-log
/// sheet. `bodyweightLoaded` shows a total-with-bodyweight readout and a
/// None/Added/Assist choice for lifts where you hoist your own bodyweight;
/// None hides the load rows.
/// `trackAngle` shows the Incline/Decline angle field for equipment where
/// angle matters (incline/decline bench press). `missingBodyweightHint`
/// is shown in place of the %-of-bodyweight stepper while `bodyweightLbs`
/// is 0, telling the user where to set it; nil hides the row silently.
/// `previousSet` is the last recorded set for this exercise (the host app
/// looks it up); when present the Weight row shows the % change in load
/// against it. Nil hides the readout.
/// `prefilledWeightLbs` is the load the host put in the payload itself, rather
/// than one the user entered: until they change it, the Weight field shows it
/// as grey placeholder text, and clearing the field goes back to it. Nil shows
/// the payload's weight as entered text.
public struct WeightSetupContext: Equatable {
    public var bodyweightLoaded: Bool
    public var bodyweightLbs: Double
    public var trackAngle: Bool
    public var missingBodyweightHint: String?
    public var previousSet: WeightSetupPreviousSet?
    public var prefilledWeightLbs: Double?

    public init(bodyweightLoaded: Bool = false, bodyweightLbs: Double = 0, trackAngle: Bool = false,
                missingBodyweightHint: String? = nil, previousSet: WeightSetupPreviousSet? = nil,
                prefilledWeightLbs: Double? = nil) {
        self.bodyweightLoaded = bodyweightLoaded
        self.bodyweightLbs = bodyweightLbs
        self.trackAngle = trackAngle
        self.missingBodyweightHint = missingBodyweightHint
        self.previousSet = previousSet
        self.prefilledWeightLbs = prefilledWeightLbs
    }
}

/// The last recorded set for an exercise, as the Weight row compares against
/// it. `weightLbs` is signed like the payload's (negative is assistance).
/// `bodyweightLbs` is the bodyweight logged with that set, for bodyweight
/// lifts; 0 means unknown and the current bodyweight stands in.
public struct WeightSetupPreviousSet: Equatable, Sendable {
    public var weightLbs: Double
    public var reps: Int
    public var bodyweightLbs: Double

    public init(weightLbs: Double, reps: Int, bodyweightLbs: Double = 0) {
        self.weightLbs = weightLbs
        self.reps = reps
        self.bodyweightLbs = bodyweightLbs
    }
}

/// The set's current rep count, handed from the form to the equipment input
/// so the vs-last readout can mention a rep change.
private struct RatedSetCurrentRepsKey: EnvironmentKey {
    static let defaultValue: Int? = nil
}

extension EnvironmentValues {
    var ratedSetCurrentReps: Int? {
        get { self[RatedSetCurrentRepsKey.self] }
        set { self[RatedSetCurrentRepsKey.self] = newValue }
    }
}

private struct WeightSetupContextKey: EnvironmentKey {
    static let defaultValue = WeightSetupContext()
}

public extension EnvironmentValues {
    var weightSetupContext: WeightSetupContext {
        get { self[WeightSetupContextKey.self] }
        set { self[WeightSetupContextKey.self] = newValue }
    }
}

/// A host-supplied way to work the load out instead of typing it — e.g. a
/// resistance-band picker that estimates pounds from band and stretch. Shown
/// as a row under Weight; tapping it presents `picker`, which calls `apply`
/// with the load magnitude in lb and a setup note to save with the set. The
/// sign still comes from the Added/Assist choice, which `picker` is told.
/// `summary` labels the row with the current choice; nil reads "Choose".
/// `icon`, when given, replaces `systemImage` — e.g. colour chips for the
/// bands picked.
public struct WeightSetupLoadSource {
    public var title: String
    public var systemImage: String
    public var icon: AnyView?
    public var summary: String?
    public var picker: (_ assist: Bool, _ apply: @escaping (_ lbs: Double, _ setupNote: String) -> Void) -> AnyView

    public init(title: String, systemImage: String, icon: AnyView? = nil, summary: String? = nil,
                picker: @escaping (_ assist: Bool, _ apply: @escaping (_ lbs: Double, _ setupNote: String) -> Void) -> AnyView) {
        self.title = title
        self.systemImage = systemImage
        self.icon = icon
        self.summary = summary
        self.picker = picker
    }
}

private struct WeightSetupLoadSourceKey: EnvironmentKey {
    static let defaultValue: WeightSetupLoadSource? = nil
}

public extension EnvironmentValues {
    /// Nil (the default) hides the row.
    var weightSetupLoadSource: WeightSetupLoadSource? {
        get { self[WeightSetupLoadSourceKey.self] }
        set { self[WeightSetupLoadSourceKey.self] = newValue }
    }
}

public enum WeightSetupEquipment: EquipmentModel {
    // nonisolated: host app targets typically default to MainActor isolation,
    // which would make the Codable conformance main-actor-isolated and
    // unable to satisfy EquipmentModel.Payload's Sendable requirement.
    public nonisolated struct Payload: Codable, Equatable, Sendable {
        public var weightLbs: Double
        public var setupNotes: String
        public var angleDeg: Double

        public init(weightLbs: Double, setupNotes: String, angleDeg: Double = 0) {
            self.weightLbs = weightLbs
            self.setupNotes = setupNotes
            self.angleDeg = angleDeg
        }
    }

    public static let equipmentID = "weightsetup"
    public static let displayName = "Weight & setup"
    public static let inputTitle = "Weight"

    /// Human label for a signed added load: "assist 30 lb" when negative,
    /// "30 lb" when positive. Empty for zero.
    public static func loadLabel(_ lbs: Double) -> String {
        guard lbs != 0 else { return "" }
        let mag = abs(lbs).formatted(.number.precision(.fractionLength(0...2)))
        return lbs < 0 ? "assist \(mag) lb" : "\(mag) lb"
    }

    /// Human label for a signed equipment angle: "15° decline" when negative,
    /// "30° incline" when positive. Empty for flat (zero).
    public static func angleLabel(_ deg: Double) -> String {
        guard deg != 0 else { return "" }
        let mag = abs(deg).formatted(.number.precision(.fractionLength(0...1)))
        return deg < 0 ? "\(mag)° decline" : "\(mag)° incline"
    }

    /// Load as a percentage of bodyweight. When `countsBodyweight` (a lift
    /// where you hoist yourself) the bodyweight is part of the load: bar at
    /// bodyweight on a squat is 200%, a 30 lb assist at 180 lb bodyweight is
    /// ~83%. Otherwise it's the added load alone: 60 lb at 180 lb is ~33%.
    /// Nil without a bodyweight.
    public static func percentOfBodyweight(addedLbs: Double, bodyweightLbs: Double,
                                           countsBodyweight: Bool = true) -> Double? {
        guard bodyweightLbs > 0 else { return nil }
        let base = countsBodyweight ? bodyweightLbs : 0
        return (base + addedLbs) / bodyweightLbs * 100
    }

    /// The added load after stepping the load by `points` percentage points
    /// of bodyweight. Snaps to the step grid (153.4% +1 → 154%, not 154.4%) so
    /// repeated taps land on round percentages, never below 0% total, and
    /// rounds to 0.1 lb. Unbounded upward: each tap moves one more step. Result is signed: on a bodyweight lift below 100%
    /// it's assistance; otherwise it never goes below 0.
    public static func addedLoad(steppingPercent points: Double, from addedLbs: Double, bodyweightLbs: Double,
                                 countsBodyweight: Bool = true) -> Double {
        guard let pct = percentOfBodyweight(addedLbs: addedLbs, bodyweightLbs: bodyweightLbs,
                                            countsBodyweight: countsBodyweight),
              points != 0 else { return addedLbs }
        let step = abs(points)
        let slot = pct / step
        // The 0.1 lb rounding below can land the load up to 0.05 lb off the
        // grid (41% → 40.98%). Treat that as on-grid, or the next tap would
        // re-target the same percentage and the stepper would stall.
        let eps = 0.05 / bodyweightLbs * 100 + 1e-6
        let target = points > 0 ? ((slot + eps).rounded(.down) + 1) * step
                                : ((slot - eps).rounded(.up) - 1) * step
        let base = countsBodyweight ? bodyweightLbs : 0
        let added = bodyweightLbs * max(target, 0) / 100 - base
        return (added * 10).rounded() / 10
    }

    /// Percent change in load from the last set to this one. Compares the
    /// weight moved, not volume or estimated 1RM: on a bodyweight lift
    /// (`countsBodyweight`) that's bodyweight + added load, otherwise the
    /// added load alone. Nil when the previous load is zero or less (no base
    /// to compare against).
    public static func percentChange(fromLbs previousLbs: Double, toLbs currentLbs: Double,
                                     bodyweightLbs: Double, previousBodyweightLbs: Double = 0,
                                     countsBodyweight: Bool = false) -> Double? {
        let bodyweight = countsBodyweight ? bodyweightLbs : 0
        let previousBodyweight = countsBodyweight
            ? (previousBodyweightLbs > 0 ? previousBodyweightLbs : bodyweightLbs) : 0
        let before = previousBodyweight + previousLbs
        guard before > 0 else { return nil }
        return (bodyweight + currentLbs - before) / before * 100
    }

    /// "+3.2% vs last", "−1.5% vs last", "0% vs last" — one decimal place, so
    /// a change that rounds to zero reads as no change.
    public static func changeLabel(_ percent: Double) -> String {
        let rounded = (percent * 10).rounded() / 10
        let mag = abs(rounded).formatted(.number.precision(.fractionLength(0...1)))
        let sign = rounded > 0 ? "+" : rounded < 0 ? "−" : ""
        return "\(sign)\(mag)% vs last"
    }

    /// How many sets ahead `compoundLabel` projects.
    public static let compoundSteps = [3, 6, 9]

    /// Per-set growth rates (%) the compounding projection offers.
    public static let compoundRates: [Double] = [1, 2, 3]
    public static let defaultCompoundRate: Double = 2
    /// AppStorage key for the chosen rate, shared with host charts; 0 hides
    /// the projection.
    public static let compoundRateKey = "setLogCompoundPercent"

    /// The Weight-field load after repeating a `percent` change `times` times
    /// from `addedLbs`. Compounds the same quantity `percentChange` compares:
    /// bodyweight + added on a bodyweight lift, else the added load alone.
    public static func compounded(addedLbs: Double, percent: Double, times: Int,
                                  bodyweightLbs: Double, countsBodyweight: Bool = false) -> Double {
        let bodyweight = countsBodyweight ? bodyweightLbs : 0
        return (bodyweight + addedLbs) * pow(1 + percent / 100, Double(times)) - bodyweight
    }

    /// "+2%/set → 8.1 · 9 · 10 lb in 3 · 6 · 9 sets" — where adding
    /// `percent` every set from here would land.
    public static func compoundLabel(addedLbs: Double, percent: Double,
                                     bodyweightLbs: Double, countsBodyweight: Bool = false) -> String {
        let loads = compoundSteps.map { n in
            compounded(addedLbs: addedLbs, percent: percent, times: n,
                       bodyweightLbs: bodyweightLbs, countsBodyweight: countsBodyweight)
                .formatted(.number.precision(.fractionLength(0...1)))
        }
        let rate = percent.formatted(.number.precision(.fractionLength(0...1)))
        let steps = compoundSteps.map(String.init).joined(separator: " · ")
        return "+\(rate)%/set → \(loads.joined(separator: " · ")) lb in \(steps) sets"
    }

    public static func summary(_ p: Payload) -> String {
        var parts: [String] = []
        if p.weightLbs != 0 { parts.append(loadLabel(p.weightLbs)) }
        if p.angleDeg != 0 { parts.append(angleLabel(p.angleDeg)) }
        if !p.setupNotes.isEmpty { parts.append(p.setupNotes) }
        return parts.joined(separator: " · ")
    }

    /// Whether the Weight field shows the payload's load as a placeholder: the
    /// host prefilled it and the user hasn't entered a load of their own.
    /// Magnitudes, since Added/Assist only flips the sign.
    public static func isPrefilled(weightLbs: Double, prefilledLbs: Double?, entered: Bool) -> Bool {
        guard !entered, let prefilledLbs else { return false }
        return abs(weightLbs) == abs(prefilledLbs)
    }

    /// The load a cleared Weight field goes back to: the prefill, signed by the
    /// Added/Assist choice, or as it came (nil) where there's no such choice.
    static func restoredPrefill(_ lbs: Double, assist: Bool?) -> Double {
        guard let assist else { return lbs }
        return assist ? -abs(lbs) : abs(lbs)
    }

    @MainActor
    public static func inputView(payload: Binding<Payload?>, suggested: Payload?) -> WeightSetupInput {
        WeightSetupInput(payload: payload, suggested: suggested)
    }
}

public struct WeightSetupInput: View {
    @Binding var payload: WeightSetupEquipment.Payload?
    let suggested: WeightSetupEquipment.Payload?

    @Environment(\.weightSetupContext) private var weightContext
    @Environment(\.ratedSetCurrentReps) private var currentReps
    @Environment(\.weightSetupLoadSource) private var loadSource
    @State private var showLoadSource = false
    @AppStorage(WeightSetupEquipment.compoundRateKey)
    private var compoundRate = WeightSetupEquipment.defaultCompoundRate
    /// No load, added load, or assistance (negative load) — a bodyweight
    /// lift's choice. Held separately from the payload so it survives an
    /// empty field. Nil until picked: `startMode` stands in.
    @State private var pickedMode: LoadMode?
    /// What the set being edited, else the last set, was done with — the
    /// choice the form opens on. Frozen at init so typing a 0 doesn't flip it.
    private let startMode: LoadMode
    /// Whether the entered angle magnitude counts as decline (negative).
    /// Held separately from the payload so the choice survives an empty field.
    @State private var declineMode = false
    @State private var didInit = false
    /// The user set the load here, so a load equal to the host's prefill still
    /// shows as entered text.
    @State private var weightEntered = false

    init(payload: Binding<WeightSetupEquipment.Payload?>, suggested: WeightSetupEquipment.Payload?) {
        self._payload = payload
        self.suggested = suggested
        let lbs = payload.wrappedValue?.weightLbs ?? suggested?.weightLbs ?? 0
        startMode = lbs < 0 ? .assist : lbs > 0 ? .added : .none
    }

    enum LoadMode: Hashable { case none, added, assist }

    /// Only a bodyweight lift has the None/Added/Assist picker. Elsewhere a
    /// negative suggestion (carried over from another exercise) must not
    /// silently turn typed load into assistance, nor hide the Weight row.
    private var loadMode: LoadMode {
        guard weightContext.bodyweightLoaded else { return .added }
        return pickedMode ?? startMode
    }

    /// Re-signs the load for the new choice. None writes an explicit
    /// zero-load payload so the set saves no load rather than falling back to
    /// the last set's; leaving None drops that placeholder payload again.
    private func setLoadMode(_ mode: LoadMode) {
        let old = loadMode
        pickedMode = mode
        switch mode {
        case .none:
            var p = current
            p.weightLbs = 0
            payload = p
        case .added, .assist:
            let mag = abs(current.weightLbs)
            if mag != 0 {
                update { $0.weightLbs = mode == .assist ? -mag : mag }
            } else if old == .none, let prefill = weightContext.prefilledWeightLbs {
                // Back to the placeholder, which has to be what saves.
                weightEntered = false
                update { $0.weightLbs = WeightSetupEquipment.restoredPrefill(prefill, assist: mode == .assist) }
            } else if old == .none, payload == .init(weightLbs: 0, setupNotes: "") {
                payload = nil
            }
        }
    }

    private var current: WeightSetupEquipment.Payload {
        payload ?? .init(weightLbs: 0, setupNotes: "")
    }
    private func update(_ transform: (inout WeightSetupEquipment.Payload) -> Void) {
        var p = current
        transform(&p)
        // In None an all-empty payload still saves, as no load; so does one
        // the host prefilled, rather than falling back to the suggestion.
        let keepsEmpty = loadMode == .none || weightContext.prefilledWeightLbs != nil
        payload = (p.weightLbs != 0 || !p.setupNotes.isEmpty || p.angleDeg != 0 || keepsEmpty) ? p : nil
    }

    /// The magnitude the user types; sign is applied from `loadMode`.
    /// A typed 0 always writes a payload (like `stepPercent`) so it saves 0
    /// instead of falling back to the suggestion; only clearing the field
    /// falls back. A host-prefilled load reads as empty until changed.
    private var magnitude: Binding<Double?> {
        Binding(get: { showsPrefill ? nil : payload.map { abs($0.weightLbs) } },
                set: { newValue in
                    guard let mag = newValue else {
                        weightEntered = false
                        guard let prefill = weightContext.prefilledWeightLbs else {
                            update { $0.weightLbs = 0 }
                            return
                        }
                        // Always a payload, even all zero: the placeholder is
                        // the prefill, so the suggestion mustn't save instead.
                        var p = current
                        p.weightLbs = WeightSetupEquipment.restoredPrefill(
                            prefill, assist: weightContext.bodyweightLoaded ? loadMode == .assist : nil)
                        payload = p
                        return
                    }
                    weightEntered = true
                    var p = current
                    p.weightLbs = loadMode == .assist ? -mag : mag
                    payload = p
                })
    }
    private var showsPrefill: Bool {
        guard let payload else { return false }
        return WeightSetupEquipment.isPrefilled(weightLbs: payload.weightLbs,
                                                prefilledLbs: weightContext.prefilledWeightLbs,
                                                entered: weightEntered)
    }
    /// The angle magnitude the user types; sign is applied from `declineMode`.
    private var angleMagnitude: Binding<Double?> {
        Binding(get: { payload?.angleDeg.magnitudeNonZero },
                set: { newValue in
                    let mag = newValue ?? 0
                    update { $0.angleDeg = declineMode ? -mag : mag }
                })
    }
    private var setup: Binding<String> {
        Binding(get: { payload?.setupNotes ?? "" },
                set: { newValue in update { $0.setupNotes = newValue } })
    }
    private var setupPlaceholder: String {
        let s = suggested?.setupNotes ?? ""
        return s.isEmpty ? "e.g. 12in box" : s
    }
    /// The host's prefilled load, else the last one logged for this skill,
    /// shown as the placeholder. Leaving the field empty saves exactly this
    /// value (RatedSetForm falls back to the suggested payload), so the
    /// placeholder is the real default, not a hint.
    private var weightPlaceholder: String {
        let lbs = weightContext.prefilledWeightLbs ?? suggested?.weightLbs
        guard let last = lbs?.magnitudeNonZero else { return "0" }
        return last.formatted(.number.precision(.fractionLength(0...2)))
    }
    /// The last angle logged for this skill, shown as the placeholder — same
    /// "empty saves the placeholder value" behavior as `weightPlaceholder`.
    private var anglePlaceholder: String {
        guard let last = suggested?.angleDeg.magnitudeNonZero else { return "0" }
        return last.formatted(.number.precision(.fractionLength(0...1)))
    }

    public var body: some View {
        if weightContext.bodyweightLoaded {
            Picker("Load", selection: Binding(get: { loadMode }, set: setLoadMode)) {
                Text("None").tag(LoadMode.none)
                Text("Added").tag(LoadMode.added)
                Text("Assist").tag(LoadMode.assist)
            }
            .pickerStyle(.segmented)
            .tint(.accentColor)
            .accessibilityIdentifier("weightSetup.loadMode")
        }

        if loadMode != .none {
            weightRow

            if let loadSource {
                loadSourceRow(loadSource)
            }

            if weightContext.bodyweightLbs > 0 {
                totalRow
            } else if let hint = weightContext.missingBodyweightHint {
                Label(hint, systemImage: "scalemass")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }

        if weightContext.trackAngle {
            Picker("Angle", selection: $declineMode) {
                Text("Incline").tag(false)
                Text("Decline").tag(true)
            }
            .pickerStyle(.segmented)
            .tint(.accentColor)
            .onChange(of: declineMode) { _, decline in
                let mag = abs(current.angleDeg)
                if mag != 0 { update { $0.angleDeg = decline ? -mag : mag } }
            }

            angleRow
        }

        setupRow
    }

    private var weightRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Weight").font(.callout)
                vsLastLabel
            }
            Spacer()
            TextField("Weight", value: magnitude, format: .number,
                      prompt: Text(weightPlaceholder))
                .labelsHidden()
                .decimalKeyboard()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
            Text("lb").foregroundStyle(.secondary)
            Button(action: { if let s = suggested?.weightLbs.magnitudeNonZero { magnitude.wrappedValue = s } }) {
                Image(systemName: "arrow.uturn.left").imageScale(.medium)
            }
            .buttonStyle(.borderless)
            .disabled(suggested?.weightLbs.magnitudeNonZero == nil)
        }
    }

    /// Opens the host's picker; what it applies replaces the Weight magnitude
    /// (signed by the Added/Assist choice) and the setup note.
    private func loadSourceRow(_ source: WeightSetupLoadSource) -> some View {
        Button { showLoadSource = true } label: {
            HStack {
                Label {
                    Text(source.title)
                } icon: {
                    if let icon = source.icon { icon } else { Image(systemName: source.systemImage) }
                }
                .font(.callout)
                .foregroundStyle(.primary)
                Spacer()
                Text(source.summary ?? "Choose")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weightSetup.loadSource")
        .sheet(isPresented: $showLoadSource) {
            source.picker(loadMode == .assist) { lbs, note in
                var p = current
                p.weightLbs = loadMode == .assist ? -abs(lbs) : abs(lbs)
                p.setupNotes = note
                weightEntered = true
                payload = p
            }
        }
    }

    /// Load change against the host-supplied previous set, colored green up,
    /// red down; a rep change rides along since it reframes the load change.
    /// Below it, where the load lands 3, 6, 9 sets out at the chosen
    /// per-set rate.
    @ViewBuilder
    private var vsLastLabel: some View {
        vsLastChange
        let base = (weightContext.bodyweightLoaded ? weightContext.bodyweightLbs : 0) + effective.weightLbs
        if compoundRate > 0, base > 0 {
            Text(WeightSetupEquipment.compoundLabel(
                addedLbs: effective.weightLbs, percent: compoundRate,
                bodyweightLbs: weightContext.bodyweightLbs,
                countsBodyweight: weightContext.bodyweightLoaded))
                .font(.caption2)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .accessibilityLabel("Projected load at \(compoundRate.formatted())% per set")
                .accessibilityIdentifier("weightSetup.compound")
        }
    }

    @ViewBuilder
    private var vsLastChange: some View {
        if let prev = weightContext.previousSet,
           let pct = WeightSetupEquipment.percentChange(
               fromLbs: prev.weightLbs, toLbs: effective.weightLbs,
               bodyweightLbs: weightContext.bodyweightLbs,
               previousBodyweightLbs: prev.bodyweightLbs,
               countsBodyweight: weightContext.bodyweightLoaded) {
            let rounded = (pct * 10).rounded() / 10
            HStack(spacing: 4) {
                Text(WeightSetupEquipment.changeLabel(pct))
                    .foregroundStyle(rounded > 0 ? Color.green : rounded < 0 ? Color.red : Color.secondary)
                if let reps = currentReps, reps != prev.reps {
                    Text("· \(prev.reps) → \(reps) reps").foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .monospacedDigit()
            .accessibilityIdentifier("weightSetup.vsLast")
        }
    }

    private var angleRow: some View {
        HStack {
            Text("Angle").font(.callout)
            Spacer()
            TextField("Angle", value: angleMagnitude, format: .number,
                      prompt: Text(anglePlaceholder))
                .labelsHidden()
                .decimalKeyboard()
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
            Text("°").foregroundStyle(.secondary)
            Button(action: { if let s = suggested?.angleDeg.magnitudeNonZero { angleMagnitude.wrappedValue = s } }) {
                Image(systemName: "arrow.uturn.left").imageScale(.medium)
            }
            .buttonStyle(.borderless)
            .disabled(suggested?.angleDeg.magnitudeNonZero == nil)
        }
    }

    /// Percentage points of bodyweight per stepper tap on the Total row.
    private static let percentStep: Double = 1

    /// What saves if the user stops here: the entered payload, else the
    /// suggested one RatedSetForm falls back to.
    private var effective: WeightSetupEquipment.Payload {
        payload ?? suggested ?? .init(weightLbs: 0, setupNotes: "")
    }

    /// Steps the total load (bodyweight + added) by percentage points of
    /// bodyweight, starting from what would save now. Always writes a
    /// payload — even an all-zero one — so stepping to exactly bodyweight
    /// saves 0 added load instead of falling back to the suggestion.
    private func stepPercent(_ points: Double) {
        var p = effective
        p.weightLbs = WeightSetupEquipment.addedLoad(steppingPercent: points, from: p.weightLbs,
                                                     bodyweightLbs: weightContext.bodyweightLbs,
                                                     countsBodyweight: weightContext.bodyweightLoaded)
        if weightContext.bodyweightLoaded { pickedMode = p.weightLbs < 0 ? .assist : .added }
        weightEntered = true
        payload = p
    }

    private var totalRow: some View {
        let bodyweightLift = weightContext.bodyweightLoaded
        let added = effective.weightLbs
        let total = weightContext.bodyweightLbs + added
        let pct = WeightSetupEquipment.percentOfBodyweight(addedLbs: added,
                                                           bodyweightLbs: weightContext.bodyweightLbs,
                                                           countsBodyweight: bodyweightLift) ?? 0
        let pctText = pct.formatted(.number.precision(.fractionLength(0...1))) + "%"
        return Stepper {
            HStack {
                // A bodyweight lift shows the total it hoists; otherwise the
                // Weight field already shows the pounds, so only the % is new.
                Text(bodyweightLift ? "Total" : "Bodyweight %").font(.callout)
                Spacer()
                Text(bodyweightLift
                     ? "\(total.formatted(.number.precision(.fractionLength(0...1)))) lb · \(pctText)"
                     : pctText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } onIncrement: {
            stepPercent(Self.percentStep)
        } onDecrement: {
            stepPercent(-Self.percentStep)
        }
        .accessibilityHint("Adjusts load by \(Int(Self.percentStep)) percent of bodyweight")
    }

    /// The Mac's narrow column gives the note the whole row instead.
    #if os(macOS)
    private static let showsSetupLabel = false
    #else
    private static let showsSetupLabel = true
    #endif

    private var setupRow: some View {
        // The house growing editor: long setups wrap so the whole note shows.
        HStack(alignment: .firstTextBaseline) {
            if Self.showsSetupLabel { Text("Setup").font(.callout) }
            GrowingTextEditor(text: setup, prompt: setupPlaceholder)
                .accessibilityLabel("Setup")
            Button(action: { if let s = suggested?.setupNotes, !s.isEmpty { update { $0.setupNotes = s } } }) {
                Image(systemName: "arrow.uturn.left").imageScale(.medium)
            }
            .buttonStyle(.borderless)
            .disabled((suggested?.setupNotes ?? "").isEmpty)
        }
        // Here, not on the Weight row, which None hides.
        .onAppear {
            guard !didInit else { return }
            didInit = true
            declineMode = (payload?.angleDeg ?? suggested?.angleDeg ?? 0) < 0
        }
    }
}

private extension Double {
    /// Absolute value, or nil when zero — for placeholder/reset off the
    /// magnitude while the sign is tracked separately.
    var magnitudeNonZero: Double? { self != 0 ? abs(self) : nil }
}
