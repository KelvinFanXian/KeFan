import Foundation

public enum KeFanService {
    public static let name = "com.xianfan.kefan.control"
    public static let markerPath = "/private/var/db/com.xianfan.kefan.control/manual"
    public static let version = 1
}

@objc public protocol FanServiceProtocol {
    func version(_ reply: @escaping (Int) -> Void)
    func apply(left: Int, right: Int, reply: @escaping (String?) -> Void)
    func automatic(_ reply: @escaping (String?) -> Void)
    func heartbeat(_ reply: @escaping (Bool) -> Void)
}
