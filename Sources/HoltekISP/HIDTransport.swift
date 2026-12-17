#if os(Linux)
import Glibc
#else
import Foundation
#endif

/// The three HID operations the Holtek ISP bootloader uses.
///
/// Commands and status travel as 8 byte feature reports, firmware data as
/// 64 byte output reports. The bootloader declares no report IDs, so every
/// report uses ID 0.
public protocol HIDTransport: AnyObject {
    func setFeature(_ report: [UInt8]) throws
    func getFeature(length: Int) throws -> [UInt8]
    func writeOutput(_ report: [UInt8]) throws
}

public struct USBDeviceID: CustomStringConvertible, Sendable {
    public let vendorID: Int
    public let productID: Int

    public init(vendorID: Int, productID: Int) {
        self.vendorID = vendorID
        self.productID = productID
    }

    /// Holtek ISP bootloader (ISPDLL.dll default at 0x1016c9d8 / 0x1016c9dc).
    public static let holtekBootloader = USBDeviceID(vendorID: 0x04D9, productID: 0x8022)

    public var description: String {
        String(format: "%04x:%04x", vendorID, productID)
    }
}

public enum TransportError: Error, CustomStringConvertible {
    case deviceNotFound(USBDeviceID)
    /// `code` is an IOReturn on macOS and an errno value on Linux.
    case openFailed(code: Int32)
    case reportFailed(operation: String, code: Int32)

    public var description: String {
        switch self {
        case .deviceNotFound(let id):
            return "No HID device \(id) found. Is the mouse plugged in and in bootloader mode?"
        case .openFailed(let code):
            return "Could not open the HID device (\(Self.describe(code)))"
        case .reportFailed(let operation, let code):
            return "\(operation) failed (\(Self.describe(code)))"
        }
    }

    private static func describe(_ code: Int32) -> String {
        #if os(macOS)
        return String(format: "IOReturn 0x%08x", code)
        #else
        return "errno \(code): " + String(cString: strerror(code))
        #endif
    }
}
