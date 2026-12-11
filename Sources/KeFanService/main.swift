import Darwin
import Foundation
import KeFanCore

private final class Service: NSObject, NSXPCListenerDelegate {
    let queue = DispatchQueue(label: KeFanService.name)
    let session: FanSession
    private let user: uid_t
    private var monitor: DispatchSourceTimer?

    init(user: uid_t, hardware: AppleSMC) {
        self.user = user
        session = FanSession(hardware: hardware, marker: URL(fileURLWithPath: KeFanService.markerPath))
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        guard connection.effectiveUserIdentifier == user else { return false }
        let client = Client(service: self)
        connection.exportedInterface = NSXPCInterface(with: FanServiceProtocol.self)
        connection.exportedObject = client
        connection.invalidationHandler = { [weak self, id = client.id] in
            self?.perform { try $0.disconnect(id) }
        }
        connection.resume()
        return true
    }

    func perform(_ action: @escaping (FanSession) throws -> Void) {
        queue.async {
            do { try action(self.session) }
            catch { NSLog("%@", error.localizedDescription) }
            self.updateMonitor()
        }
    }

    private func updateMonitor() {
        guard session.needsMonitoring else {
            monitor?.cancel()
            monitor = nil
            return
        }
        guard monitor == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .seconds(1), leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            do { try self.session.monitor() }
            catch { NSLog("%@", error.localizedDescription) }
            self.updateMonitor()
        }
        monitor = timer
        timer.resume()
    }
}

private final class Client: NSObject, FanServiceProtocol {
    let id = UUID()
    private let service: Service

    init(service: Service) { self.service = service }

    func version(_ reply: @escaping (Int) -> Void) {
        reply(KeFanService.version)
    }

    func apply(left: Int, right: Int, reply: @escaping (String?) -> Void) {
        service.perform { session in
            do {
                try session.apply(FanPair(left: left, right: right), from: self.id)
                reply(nil)
            } catch { reply(error.localizedDescription) }
        }
    }

    func automatic(_ reply: @escaping (String?) -> Void) {
        service.perform { session in
            do {
                try session.automatic(from: self.id)
                reply(nil)
            } catch { reply(error.localizedDescription) }
        }
    }

    func heartbeat(_ reply: @escaping (Bool) -> Void) {
        service.perform { session in
            do { reply(try session.renew(self.id) != nil) }
            catch { reply(false); throw error }
        }
    }
}

private func run() throws -> Never {
    let args = CommandLine.arguments
    guard geteuid() == 0, args.count == 2, let uid = uid_t(args[1]), uid >= 501 else {
        throw FanError.unsupported
    }
    let hardware = try AppleSMC()
    guard hardware.supportedForControl else { throw FanError.unsupported }
    let service = Service(user: uid, hardware: hardware)
    service.perform { try $0.monitor() }

    signal(SIGTERM, SIG_IGN)
    let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: service.queue)
    termination.setEventHandler {
        // Leaving the recovery marker guarantees recovery on the next launch.
        do { try service.session.stop() }
        catch { NSLog("%@", error.localizedDescription) }
        exit(0)
    }
    termination.resume()

    let listener = NSXPCListener(machServiceName: KeFanService.name)
    listener.delegate = service
    listener.resume()
    withExtendedLifetime((service, listener, termination)) { dispatchMain() }
}

do { try run() }
catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    exit(1)
}
