import Foundation
import KeFanCore

private struct Status: Encodable {
    let model: String
    let fans: [FanReading]
    let temperatures: [String: Double]
}

if CommandLine.arguments.dropFirst() == ["--status"] {
    do {
        let smc = try AppleSMC()
        let status = Status(model: AppleSMC.model, fans: try smc.readings(), temperatures: smc.temperatures())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(status), as: UTF8.self))
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
        exit(1)
    }
} else if CommandLine.arguments.dropFirst() == ["--check-automatic"] {
    do {
        let smc = try AppleSMC()
        guard try smc.readings().allSatisfy(\.automatic), try smc.diagnosticMode() != true else {
            throw FanError.anotherController
        }
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
        exit(1)
    }
} else if CommandLine.arguments.count == 1 {
    KeFanApp.main()
} else {
    FileHandle.standardError.write(Data("用法：KeFan [--status]\n".utf8))
    exit(64)
}
