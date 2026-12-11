import Foundation

/// A single owner controls both fans. Keep the recovery marker until the SMC
/// confirms that both modes and the diagnostic override are cleared.
public final class FanSession {
    private let hardware: any FanHardware
    private let marker: URL
    private let now: () -> ContinuousClock.Instant
    private let pause: (TimeInterval) -> Void
    private var owner: UUID?
    private var deadline: ContinuousClock.Instant?
    private var targets: FanPair?
    private var recovering: Bool

    public init(hardware: any FanHardware, marker: URL,
                now: @escaping () -> ContinuousClock.Instant = { .now },
                pause: @escaping (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }) {
        self.hardware = hardware
        self.marker = marker
        self.now = now
        self.pause = pause
        recovering = FileManager.default.fileExists(atPath: marker.path)
    }

    public var needsMonitoring: Bool { owner != nil || recovering }

    public func apply(_ pair: FanPair, from client: UUID) throws {
        guard hardware.supportedForControl else { throw FanError.unsupported }
        guard !recovering else { throw FanError.recovery }
        guard owner == nil || owner == client else { throw FanError.anotherController }

        let fans = try hardware.readings()
        guard fans.count == 2 else { throw FanError.unsupported }
        guard zip(fans, pair.values).allSatisfy({ $0.0.range.contains($0.1) }) else { throw FanError.limits }
        let diagnostic = try hardware.diagnosticMode()
        if owner == nil {
            guard fans.allSatisfy(\.automatic), diagnostic != true else {
                throw FanError.anotherController
            }
            try hardware.checkThermals()
            try Data().write(to: marker, options: [.atomic])
            owner = client
        }

        do {
            try hardware.checkThermals()
            if diagnostic == false, fans.contains(where: \.automatic) {
                try hardware.setDiagnosticMode(true)
            }
            let handoffDeadline = now().advanced(by: .seconds(10))
            for fan in fans where fan.mode != 1 {
                try acquire(fan.id, by: handoffDeadline)
                try hardware.setTarget(pair.values[fan.id], fan: fan.id)
            }
            for fan in fans where fan.mode == 1 {
                try hardware.setTarget(pair.values[fan.id], fan: fan.id)
            }
            try confirmTargets(pair)
            targets = pair
            deadline = now().advanced(by: .seconds(6))
        } catch {
            try release()
            throw error
        }
    }

    public func renew(_ client: UUID) throws -> FanPair? {
        guard owner == client, let deadline else { return nil }
        let instant = now()
        guard instant < deadline else { try release(); return nil }
        self.deadline = instant.advanced(by: .seconds(6))
        return targets
    }

    public func automatic(from client: UUID) throws {
        if owner == client || recovering { try release() }
        else if owner != nil { throw FanError.anotherController }
        else if try !hardware.readings().allSatisfy(\.automatic) || hardware.diagnosticMode() == true {
            throw FanError.anotherController
        }
    }

    public func disconnect(_ client: UUID) throws {
        if owner == client { try release() }
    }

    public func monitor() throws {
        if recovering { try release(); return }
        guard owner != nil else { return }
        guard let deadline, now() < deadline else { try release(); return }
        do {
            try hardware.checkThermals()
            let fans = try hardware.readings()
            guard let targets, matches(fans, targets) else {
                throw FanError.register("F0Tg / F1Tg")
            }
        } catch {
            try release()
            throw error
        }
    }

    public func stop() throws {
        if needsMonitoring { try release() }
    }

    private func acquire(_ fan: Int, by limit: ContinuousClock.Instant) throws {
        while now() < limit {
            try hardware.checkThermals()
            do {
                try hardware.setManual(true, fan: fan)
                return
            } catch {
                pause(0.25)
            }
        }
        throw FanError.register("F\(fan)Md")
    }

    private func confirmTargets(_ pair: FanPair) throws {
        let limit = now().advanced(by: .seconds(2))
        repeat {
            try hardware.checkThermals()
            if try matches(hardware.readings(), pair) { return }
            pause(0.15)
        } while now() < limit
        throw FanError.register("F0Tg / F1Tg")
    }

    private func matches(_ fans: [FanReading], _ pair: FanPair) -> Bool {
        fans.count == 2 && zip(fans, pair.values).allSatisfy { $0.0.mode == 1 && $0.0.targetRPM == $0.1 }
    }

    private func release() throws {
        owner = nil
        targets = nil
        deadline = nil
        recovering = true
        guard hardware.supportedForControl else { throw FanError.unsupported }

        for index in 0...1 { try? hardware.setManual(false, fan: index) }
        if (try? hardware.diagnosticMode()) != nil { try? hardware.setDiagnosticMode(false) }
        do {
            guard try hardware.readings().allSatisfy(\.automatic), try hardware.diagnosticMode() != true else {
                throw FanError.recovery
            }
            try FileManager.default.removeItem(at: marker)
            recovering = false
        } catch {
            throw FanError.recovery
        }
    }
}
