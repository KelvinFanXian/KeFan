import Foundation
import KeFanCore
import SwiftUI

struct KeFanPreset: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var leftRPM: Int
    var rightRPM: Int
}

enum KeFanActiveMode: Equatable {
    case defaultMode, preset(UUID), full
}

private actor FanReader {
    private var smc: AppleSMC?

    func readings() throws -> [FanReading] {
        do {
            if smc == nil { smc = try AppleSMC() }
            return try smc?.readings() ?? []
        } catch {
            smc = nil
            throw error
        }
    }
}

@MainActor
final class KeFanState: ObservableObject {
    @Published private(set) var presets: [KeFanPreset]
    @Published private(set) var fans: [FanReading] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var readError = false
    @Published private(set) var busy = false
    @Published private(set) var serviceReady = false
    @Published private var selection: KeFanActiveMode?

    private let defaults: UserDefaults
    private let reader = FanReader()
    private let client = FanServiceClient()
    private var heartbeat: Task<Void, Never>?
    private static let storageKey = "kefan.presets.v1"
    let canControl = AppleSMC.model == "MacBookPro18,3"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        presets = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([KeFanPreset].self, from: $0) } ?? []
    }

    var activeMode: KeFanActiveMode? {
        if !fans.isEmpty && fans.allSatisfy(\.automatic) { return .defaultMode }
        return selection
    }

    func save(_ preset: KeFanPreset) {
        if let index = presets.firstIndex(where: { $0.id == preset.id }) { presets[index] = preset }
        else { presets.append(preset) }
        persist()
    }

    func delete(_ preset: KeFanPreset) {
        presets.removeAll { $0.id == preset.id }
        persist()
    }

    func movePreset(_ id: UUID, to target: UUID, placeAfter: Bool) -> Bool {
        guard id != target, let source = presets.firstIndex(where: { $0.id == id }),
              let destination = presets.firstIndex(where: { $0.id == target }) else { return false }
        let insertion = destination + (placeAfter ? 1 : 0) - (source < destination ? 1 : 0)
        guard insertion != source else { return false }
        var updated = presets
        let moved = updated.remove(at: source)
        updated.insert(moved, at: insertion)
        presets = updated
        persist()
        return true
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(presets) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    func checkService() async {
        guard canControl else { return }
        serviceReady = (try? await client.version()) == KeFanService.version
    }

    func watchReadings() async {
        while !Task.isCancelled {
            await readFans()
            try? await Task.sleep(for: .seconds(2))
        }
    }

    private func readFans() async {
        do {
            fans = try await reader.readings()
            readError = false
        } catch {
            fans = []
            readError = true
        }
    }

    func apply(_ preset: KeFanPreset) {
        select(.preset(preset.id), pair: FanPair(left: preset.leftRPM, right: preset.rightRPM))
    }

    func applyFull() {
        guard fans.count == 2 else { return }
        select(.full, pair: FanPair(left: fans[0].maximumRPM, right: fans[1].maximumRPM))
    }

    func restoreAuto() { select(.defaultMode, pair: nil) }

    private func select(_ mode: KeFanActiveMode, pair: FanPair?) {
        guard !busy, serviceReady else { return }
        busy = true
        errorMessage = nil
        Task {
            defer { busy = false }
            do {
                if let pair {
                    try await client.apply(pair)
                    selection = mode
                    startHeartbeat()
                } else {
                    try await client.automatic()
                    endHeartbeat()
                }
            } catch {
                errorMessage = error.localizedDescription
                if (try? await client.heartbeat()) != true { endHeartbeat() }
                await checkService()
            }
            await readFans()
        }
    }

    private func startHeartbeat() {
        guard heartbeat == nil else { return }
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                if busy { continue }
                if (try? await client.heartbeat()) != true, !busy, !Task.isCancelled {
                    endHeartbeat()
                    await readFans()
                    return
                }
            }
        }
    }

    private func endHeartbeat() {
        selection = nil
        heartbeat?.cancel()
        heartbeat = nil
    }

    func clearError() { errorMessage = nil }

    static func inRange(_ rpm: Int, _ fan: FanReading) -> Bool { fan.range.contains(rpm) }

    static func suggestedRPM(_ fan: FanReading) -> Int {
        if fan.range.contains(fan.targetRPM) { return fan.targetRPM }
        if fan.range.contains(fan.actualRPM) { return fan.actualRPM }
        return fan.minimumRPM
    }
}
