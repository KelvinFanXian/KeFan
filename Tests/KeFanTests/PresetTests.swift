import Foundation
import KeFanCore
import XCTest
@testable import KeFan

final class PresetTests: XCTestCase {
    @MainActor
    func testExistingPresetsLoadAndSaveInDraggedOrder() async throws {
        let suite = "KeFanTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = """
        [
          {"id":"00000000-0000-0000-0000-000000000001","name":"安静","leftRPM":1200,"rightRPM":1300},
          {"id":"00000000-0000-0000-0000-000000000002","name":"工作","leftRPM":2300,"rightRPM":2500},
          {"id":"00000000-0000-0000-0000-000000000003","name":"散热","leftRPM":3300,"rightRPM":3500}
        ]
        """
        defaults.set(Data(legacy.utf8), forKey: "kefan.presets.v1")
        let state = KeFanState(defaults: defaults)
        let presets = state.presets
        XCTAssertEqual(presets.map(\.name), ["安静", "工作", "散热"])
        XCTAssertTrue(state.movePreset(presets[2].id, to: presets[0].id, placeAfter: false))
        XCTAssertEqual(KeFanState(defaults: defaults).presets, [presets[2], presets[0], presets[1]])
        XCTAssertTrue(state.movePreset(presets[2].id, to: presets[1].id, placeAfter: true))
        XCTAssertEqual(KeFanState(defaults: defaults).presets, presets)
    }

    @MainActor
    func testStoppedFansSeedAValidPreset() async {
        let fan = FanReading(id: 0, actualRPM: 0, minimumRPM: 1_200, maximumRPM: 5_779, targetRPM: 0, mode: 0)
        XCTAssertEqual(KeFanState.suggestedRPM(fan), 1_200)
    }
}
