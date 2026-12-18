#if os(macOS)
import Foundation
import IOKit.hid

/// Talks to a real HID device through IOHIDDevice. No kernel driver is needed:
/// the bootloader uses a vendor usage page, which macOS leaves unclaimed.
public final class IOKitHIDTransport: HIDTransport {
    private static let reportID: CFIndex = 0

    private let manager: IOHIDManager
    private let device: IOHIDDevice

    public init(deviceID: USBDeviceID) throws {
        manager = Self.makeManager(matching: deviceID)
        guard let found = Self.firstDevice(of: manager) else {
            throw TransportError.deviceNotFound(deviceID)
        }
        let result = IOHIDDeviceOpen(found, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            throw TransportError.openFailed(code: result)
        }
        device = found
    }

    public static func isPresent(_ deviceID: USBDeviceID) -> Bool {
        firstDevice(of: makeManager(matching: deviceID)) != nil
    }

    deinit {
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    public func setFeature(_ report: [UInt8]) throws {
        try send(report, type: kIOHIDReportTypeFeature, operation: "Set feature report")
    }

    public func getFeature(length: Int) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: length)
        var size = CFIndex(length)
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, Self.reportID, &buffer, &size)
        guard result == kIOReturnSuccess else {
            throw TransportError.reportFailed(operation: "Get feature report", code: result)
        }
        return Array(buffer.prefix(size))
    }

    public func writeOutput(_ report: [UInt8]) throws {
        try send(report, type: kIOHIDReportTypeOutput, operation: "Write output report")
    }

    private func send(_ report: [UInt8], type: IOHIDReportType, operation: String) throws {
        let result = IOHIDDeviceSetReport(device, type, Self.reportID, report, report.count)
        guard result == kIOReturnSuccess else {
            throw TransportError.reportFailed(operation: operation, code: result)
        }
    }

    private static func makeManager(matching deviceID: USBDeviceID) -> IOHIDManager {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Int] = [
            kIOHIDVendorIDKey: deviceID.vendorID,
            kIOHIDProductIDKey: deviceID.productID,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        return manager
    }

    private static func firstDevice(of manager: IOHIDManager) -> IOHIDDevice? {
        guard let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else {
            return nil
        }
        return devices.first
    }
}
#endif
