import XCTest
@testable import SetLogKit

/// When the Weight field shows the host's prefilled load as a placeholder.
final class WeightPrefillTests: XCTestCase {

    private func isPrefilled(_ lbs: Double, _ prefill: Double?, entered: Bool = false) -> Bool {
        WeightSetupEquipment.isPrefilled(weightLbs: lbs, prefilledLbs: prefill, entered: entered)
    }

    func testUntouchedPrefillIsAPlaceholder() {
        XCTAssertTrue(isPrefilled(90, 90))
        XCTAssertTrue(isPrefilled(0, 0))
    }

    func testEnteredLoadIsNotEvenWhenEqual() {
        XCTAssertFalse(isPrefilled(90, 90, entered: true))
    }

    func testLoadChangedElsewhereIsNot() {
        XCTAssertFalse(isPrefilled(95, 90))
    }

    func testNoPrefillShowsThePayload() {
        XCTAssertFalse(isPrefilled(90, nil))
    }

    func testSwitchingToAssistKeepsThePlaceholder() {
        XCTAssertTrue(isPrefilled(-25, 25))
    }

    func testClearingRestoresThePrefillWithTheChosenSign() {
        XCTAssertEqual(WeightSetupEquipment.restoredPrefill(25, assist: true), -25)
        XCTAssertEqual(WeightSetupEquipment.restoredPrefill(-25, assist: false), 25)
        XCTAssertEqual(WeightSetupEquipment.restoredPrefill(-25, assist: nil), -25)
    }
}
