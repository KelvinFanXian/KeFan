import Foundation
import KeFanCore

@MainActor
final class FanServiceClient {
    private var connection: NSXPCConnection?

    func version() async throws -> Int { try await request { $0.version($1) } }
    func heartbeat() async throws -> Bool { try await request { $0.heartbeat($1) } }

    func apply(_ pair: FanPair) async throws {
        let message: String? = try await request { $0.apply(left: pair.left, right: pair.right, reply: $1) }
        if let message { throw ServiceError(message: message) }
    }

    func automatic() async throws {
        let message: String? = try await request { $0.automatic($1) }
        if let message { throw ServiceError(message: message) }
    }

    private func request<Value>(_ send: (FanServiceProtocol, @escaping (Value) -> Void) -> Void) async throws -> Value {
        let channel = connect()
        do {
            return try await withCheckedThrowingContinuation { continuation in
                let remote = channel.remoteObjectProxyWithErrorHandler { error in
                    continuation.resume(throwing: error)
                }
                guard let service = remote as? FanServiceProtocol else {
                    continuation.resume(throwing: ServiceError(message: "无法连接 KeFan 控制服务。"))
                    return
                }
                send(service) { continuation.resume(returning: $0) }
            }
        } catch {
            if connection === channel {
                channel.invalidate()
                connection = nil
            }
            throw ServiceError(message: "KeFan 控制服务不可用，请检查安装。")
        }
    }

    private func connect() -> NSXPCConnection {
        if let connection { return connection }
        let channel = NSXPCConnection(machServiceName: KeFanService.name, options: .privileged)
        channel.remoteObjectInterface = NSXPCInterface(with: FanServiceProtocol.self)
        channel.resume()
        connection = channel
        return channel
    }

    private struct ServiceError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
