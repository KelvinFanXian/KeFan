import Foundation
import KeFanCore
import XCTest

final class FanSessionTests: XCTestCase {
    private let first = FanPair(left: 2_200, right: 2_600)
    private let next = FanPair(left: 3_000, right: 3_500)

    func testPairedControlAndDisconnect() throws {
        try withSession { session, hardware, marker, _ in
            let client = UUID()
            XCTAssertFalse(session.needsMonitoring)
            try session.apply(first, from: client)
            XCTAssertEqual(try session.renew(client), first)
            XCTAssertEqual(hardware.targets, [2_200, 2_600])
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
            XCTAssertThrowsError(try session.apply(next, from: UUID()))
            try session.apply(next, from: client)
            XCTAssertEqual(hardware.targets, [3_000, 3_500])
            try session.disconnect(client)
            assertAutomatic(session, hardware, marker)
        }
    }

    func testInvalidTargetsHeatAndForeignControlLeaveHardwareAlone() throws {
        try withSession { session, hardware, marker, _ in
            XCTAssertThrowsError(try session.apply(FanPair(left: 0, right: 2_600), from: UUID()))
            hardware.hot = true
            XCTAssertThrowsError(try session.apply(first, from: UUID()))
            hardware.hot = false
            hardware.modes = [1, 1]
            XCTAssertThrowsError(try session.apply(first, from: UUID()))
            XCTAssertThrowsError(try session.automatic(from: UUID()))
            XCTAssertEqual(hardware.writes, 0)
            XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
        }
    }

    func testSecondFanWriteFailureRestoresBoth() throws {
        try withSession { session, hardware, marker, _ in
            hardware.failedTarget = 1
            XCTAssertThrowsError(try session.apply(first, from: UUID()))
            assertAutomatic(session, hardware, marker)
        }
    }

    func testMonitorRestoresAutomaticOnHeatAndLeaseExpiry() throws {
        try withSession { session, hardware, marker, clock in
            let client = UUID()
            try session.apply(first, from: client)
            hardware.hot = true
            XCTAssertThrowsError(try session.monitor())
            assertAutomatic(session, hardware, marker)
            hardware.hot = false
            try session.apply(first, from: client)
            clock.now = clock.now.advanced(by: .seconds(7))
            XCTAssertNil(try session.renew(client))
            assertAutomatic(session, hardware, marker)
        }
    }

    func testFailedReleaseSurvivesServiceRestart() throws {
        try withSession { session, hardware, marker, _ in
            let client = UUID()
            try session.apply(first, from: client)
            hardware.failedRelease = 0
            XCTAssertThrowsError(try session.automatic(from: client))
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
            XCTAssertTrue(session.needsMonitoring)
            XCTAssertEqual(hardware.modes, [1, 0])
            XCTAssertEqual(hardware.targets[0], first.left)
            XCTAssertThrowsError(try session.apply(next, from: client))

            let recovered = FanSession(hardware: hardware, marker: marker)
            hardware.failedRelease = nil
            try recovered.monitor()
            assertAutomatic(recovered, hardware, marker)
        }
    }

    private func assertAutomatic(_ session: FanSession, _ hardware: FakeFans, _ marker: URL) {
        XCTAssertEqual(hardware.modes, [0, 0])
        XCTAssertFalse(hardware.diagnostic)
        XCTAssertFalse(session.needsMonitoring)
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
    }

    private func withSession(_ test: (FanSession, FakeFans, URL, Clock) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let marker = directory.appendingPathComponent("manual")
        let hardware = FakeFans()
        let clock = Clock()
        let session = FanSession(hardware: hardware, marker: marker, now: { clock.now }, pause: {
            clock.now = clock.now.advanced(by: .seconds($0))
        })
        try test(session, hardware, marker, clock)
    }
}

private final class Clock {
    var now = ContinuousClock.now
}

private final class FakeFans: FanHardware {
    let supportedForControl = true
    var targets = [0, 0]
    var modes: [UInt8] = [0, 0]
    var diagnostic = false
    var hot = false
    var writes = 0
    var failedTarget: Int?
    var failedRelease: Int?

    func readings() throws -> [FanReading] {
        (0...1).map {
            FanReading(id: $0, actualRPM: targets[$0], minimumRPM: 1_200,
                       maximumRPM: $0 == 0 ? 5_779 : 6_241,
                       targetRPM: targets[$0], mode: modes[$0])
        }
    }

    func checkThermals() throws { if hot { throw FanError.thermal } }
    func diagnosticMode() throws -> Bool? { diagnostic }

    func setDiagnosticMode(_ enabled: Bool) throws {
        writes += 1
        diagnostic = enabled
    }

    func setManual(_ enabled: Bool, fan: Int) throws {
        writes += 1
        if !enabled && failedRelease == fan { throw FanError.register("mode") }
        modes[fan] = enabled ? 1 : 0
    }

    func setTarget(_ rpm: Int, fan: Int) throws {
        writes += 1
        if failedTarget == fan { throw FanError.register("target") }
        targets[fan] = rpm
    }
}
