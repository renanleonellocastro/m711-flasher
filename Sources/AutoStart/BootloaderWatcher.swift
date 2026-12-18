import Foundation

/// Polls for the bootloader and starts the mouse program whenever it shows up.
///
/// Each check only enumerates USB devices. A start is attempted only when the
/// bootloader is present, and a cooldown follows every attempt, so a device
/// that keeps failing never causes a tight loop.
public final class BootloaderWatcher {
    public typealias Log = (String) -> Void

    static let pollInterval: TimeInterval = 2
    static let cooldown: TimeInterval = 10

    private let isPresent: () -> Bool
    private let startMouse: () throws -> Void
    private let log: Log

    public init(isPresent: @escaping () -> Bool, startMouse: @escaping () throws -> Void, log: @escaping Log) {
        self.isPresent = isPresent
        self.startMouse = startMouse
        self.log = log
    }

    /// Checks forever. Errors are logged and never end the loop.
    public func run() -> Never {
        log("Checking every \(Int(Self.pollInterval)) s, pausing \(Int(Self.cooldown)) s after each start attempt")
        while true {
            Thread.sleep(forTimeInterval: checkOnce())
        }
    }

    /// One check. Returns how long to wait before the next one.
    func checkOnce() -> TimeInterval {
        guard isPresent() else { return Self.pollInterval }
        log("Bootloader detected, starting the mouse program")
        do {
            try startMouse()
            log("Start sequence sent")
        } catch {
            log("Start failed: \(error)")
        }
        return Self.cooldown
    }
}
