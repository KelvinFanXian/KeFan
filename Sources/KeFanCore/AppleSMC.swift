import Foundation
import IOKit

public enum FanError: LocalizedError {
    case unsupported
    case connection
    case register(String)
    case limits
    case anotherController
    case thermal
    case recovery

    public var errorDescription: String? {
        switch self {
        case .unsupported: return "此 Mac 暂不支持 KeFan 手动控制。"
        case .connection: return "无法连接 AppleSMC。"
        case .register(let key): return "无法读取或设置风扇寄存器 \(key)。"
        case .limits: return "目标转速超出风扇允许范围。"
        case .anotherController: return "请先在当前风扇工具中恢复自动控制。"
        case .thermal: return "温度过高或无法确认温度，暂时无法手动控速。"
        case .recovery: return "尚未确认恢复自动控制，后台会继续重试。"
        }
    }
}

public struct FanReading: Codable, Identifiable {
    public let id: Int
    public let actualRPM: Int
    public let minimumRPM: Int
    public let maximumRPM: Int
    public let targetRPM: Int
    public let mode: UInt8

    public init(id: Int, actualRPM: Int, minimumRPM: Int, maximumRPM: Int, targetRPM: Int, mode: UInt8) {
        self.id = id
        self.actualRPM = actualRPM
        self.minimumRPM = minimumRPM
        self.maximumRPM = maximumRPM
        self.targetRPM = targetRPM
        self.mode = mode
    }

    public var automatic: Bool { mode == 0 || mode == 3 }
    public var range: ClosedRange<Int> { minimumRPM...maximumRPM }
}

public struct FanPair: Codable, Equatable {
    public let left: Int
    public let right: Int

    public init(left: Int, right: Int) {
        self.left = left
        self.right = right
    }

    var values: [Int] { [left, right] }
}

public protocol FanHardware {
    var supportedForControl: Bool { get }
    func readings() throws -> [FanReading]
    func checkThermals() throws
    func diagnosticMode() throws -> Bool?
    func setDiagnosticMode(_ enabled: Bool) throws
    func setManual(_ enabled: Bool, fan: Int) throws
    func setTarget(_ rpm: Int, fan: Int) throws
}

/// Uses the SMC user client ABI (80 bytes). The offsets describe the wire
/// layout, so the packet does not depend on Swift's struct layout or padding.
public final class AppleSMC: FanHardware {
    private let connection: io_connect_t
    private var keyInfo = [String: (size: UInt32, type: UInt32)]()
    private var modeKeys = [Int: String]()

    private enum Packet {
        static let size = 80
        static let key = 0
        static let keySize = 28
        static let keyType = 32
        static let result = 40
        static let command = 42
        static let payload = 48
    }

    private enum Request: UInt8 {
        case read = 5, write = 6, info = 9
    }

    public init() throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != IO_OBJECT_NULL else { throw FanError.connection }
        defer { IOObjectRelease(service) }
        var handle: io_connect_t = IO_OBJECT_NULL
        guard IOServiceOpen(service, mach_task_self_, 0, &handle) == KERN_SUCCESS else {
            throw FanError.connection
        }
        connection = handle
    }

    deinit { IOServiceClose(connection) }

    public static let model: String = {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &value, &size, nil, 0) == 0 else { return "" }
        return String(cString: value)
    }()

    public var supportedForControl: Bool { Self.model == "MacBookPro18,3" }

    public func readings() throws -> [FanReading] {
        guard try readByte("FNum") == 2 else { throw FanError.unsupported }
        return try (0...1).map { index in
            let prefix = "F\(index)"
            let lower = try rpm(prefix + "Mn", rounding: .up)
            let upper = try rpm(prefix + "Mx", rounding: .down)
            guard lower > 0, upper >= lower else { throw FanError.register(prefix) }
            return FanReading(id: index, actualRPM: try rpm(prefix + "Ac"),
                              minimumRPM: lower, maximumRPM: upper,
                              targetRPM: try rpm(prefix + "Tg"),
                              mode: try readByte(modeKey(index)))
        }
    }

    // Die temperatures from CPU and GPU on MacBookPro18,3. Keep this list
    // explicit: SMC keys and their meanings vary by model.
    private static let temperatureKeys = [
        "TCDX", "TCHP", "TCMb", "Tp01", "Tp02", "Tp04", "Tp05", "Tp06", "Tp08",
        "Tp09", "Tp0A", "Tp0C", "Tp0D", "Tp0G", "Tp0H", "Tp0L", "Tp0P", "Tp0S",
        "Tp0T", "Tp0W", "Tp0X", "Tp0Y", "Tp0b", "Tg05", "Tg0D",
    ]

    public func temperatures() -> [String: Double] {
        var result: [String: Double] = [:]
        for key in Self.temperatureKeys {
            if let sample = try? readFloat(key), (0...130).contains(sample) {
                result[key] = Double(sample)
            }
        }
        return result
    }

    public func checkThermals() throws {
        let thermalState = ProcessInfo.processInfo.thermalState
        let samples = temperatures()
        guard thermalState == .nominal || thermalState == .fair,
              samples.keys.contains(where: { $0.hasPrefix("Tp") }),
              samples.keys.contains(where: { $0.hasPrefix("Tg") }),
              samples.values.allSatisfy({ $0 < 85 }) else { throw FanError.thermal }
    }

    public func diagnosticMode() throws -> Bool? {
        guard try describe("Ftst") != nil else { return nil }
        return try readByte("Ftst") != 0
    }

    public func setDiagnosticMode(_ enabled: Bool) throws {
        try write("Ftst", bytes: [enabled ? 1 : 0])
    }

    public func setManual(_ enabled: Bool, fan: Int) throws {
        try write(modeKey(fan), bytes: [enabled ? 1 : 0])
    }

    public func setTarget(_ rpm: Int, fan: Int) throws {
        let key = "F\(fan)Tg"
        guard try describe(key)?.type == Self.fourCC("flt ") else { throw FanError.register(key) }
        var value = Float(rpm).bitPattern.littleEndian
        try write(key, bytes: withUnsafeBytes(of: &value) { Array($0) })
    }

    private func modeKey(_ index: Int) throws -> String {
        if let key = modeKeys[index] { return key }
        for suffix in ["Md", "md"] {
            let key = "F\(index)\(suffix)"
            if try describe(key)?.size == 1 {
                modeKeys[index] = key
                return key
            }
        }
        throw FanError.register("F\(index)Md")
    }

    private func rpm(_ key: String, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) throws -> Int {
        let value = try readFloat(key)
        guard (0...20_000).contains(value) else { throw FanError.register(key) }
        return Int(value.rounded(rounding))
    }

    private func readByte(_ key: String) throws -> UInt8 {
        let bytes = try read(key)
        guard bytes.count == 1 else { throw FanError.register(key) }
        return bytes[0]
    }

    private func readFloat(_ key: String) throws -> Float {
        guard try describe(key)?.type == Self.fourCC("flt ") else { throw FanError.register(key) }
        let bytes = try read(key)
        guard bytes.count == 4 else { throw FanError.register(key) }
        return bytes.withUnsafeBytes { Float(bitPattern: UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
    }

    private func describe(_ key: String) throws -> (size: UInt32, type: UInt32)? {
        if let info = keyInfo[key] { return info }
        let response = try send(.info, key: key)
        if response[Packet.result] == 0x84 { return nil }
        let size = Self.word(from: response, at: Packet.keySize)
        guard response[Packet.result] == 0, (1...32).contains(size) else { throw FanError.register(key) }
        let info = (size, Self.word(from: response, at: Packet.keyType))
        keyInfo[key] = info
        return info
    }

    private func read(_ key: String) throws -> [UInt8] {
        guard let info = try describe(key) else { throw FanError.register(key) }
        let response = try send(.read, key: key, size: info.size)
        guard response[Packet.result] == 0 else { throw FanError.register(key) }
        return Array(response[Packet.payload..<Packet.payload + Int(info.size)])
    }

    private func write(_ key: String, bytes: [UInt8]) throws {
        guard geteuid() == 0, supportedForControl,
              try describe(key)?.size == UInt32(bytes.count) else { throw FanError.register(key) }
        let response = try send(.write, key: key, size: UInt32(bytes.count), payload: bytes)
        guard response[Packet.result] == 0 else { throw FanError.register(key) }
    }

    private func send(_ request: Request, key: String, size: UInt32 = 0, payload: [UInt8] = []) throws -> [UInt8] {
        var input = [UInt8](repeating: 0, count: Packet.size)
        var output = input
        input[Packet.command] = request.rawValue
        Self.put(Self.fourCC(key), into: &input, at: Packet.key)
        Self.put(size, into: &input, at: Packet.keySize)
        input.replaceSubrange(Packet.payload..<Packet.payload + payload.count, with: payload)
        var returned = Packet.size
        let result = input.withUnsafeBytes { src in
            output.withUnsafeMutableBytes { dst in
                IOConnectCallStructMethod(connection, 2, src.baseAddress, src.count, dst.baseAddress, &returned)
            }
        }
        guard result == KERN_SUCCESS, returned == Packet.size else { throw FanError.register(key) }
        return output
    }

    private static func fourCC(_ value: String) -> UInt32 {
        value.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private static func word(from bytes: [UInt8], at offset: Int) -> UInt32 {
        bytes.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self)) }
    }

    private static func put(_ word: UInt32, into bytes: inout [UInt8], at offset: Int) {
        var encoded = word.littleEndian
        withUnsafeBytes(of: &encoded) { bytes.replaceSubrange(offset..<offset + 4, with: $0) }
    }
}
