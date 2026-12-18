#if os(Linux)
import Foundation
import Glibc

/// Talks to a real HID device through the Linux hidraw driver (/dev/hidrawN).
///
/// hidraw always puts the report ID in the first byte of every buffer. The
/// bootloader declares no report IDs, so that byte is 0 and the kernel strips
/// it before the USB transfer. The bytes on the wire are therefore identical
/// to what IOKitHIDTransport sends with report ID 0.
public final class HIDRawTransport: HIDTransport {
    private static let reportID: UInt8 = 0
    private static let usbBus = 0x0003

    private let descriptor: Int32

    public init(deviceID: USBDeviceID) throws {
        guard let path = Self.devicePath(for: deviceID) else {
            throw TransportError.deviceNotFound(deviceID)
        }
        let opened = Glibc.open(path, O_RDWR)
        guard opened >= 0 else {
            throw TransportError.openFailed(code: errno)
        }
        descriptor = opened
    }

    public static func isPresent(_ deviceID: USBDeviceID) -> Bool {
        devicePath(for: deviceID) != nil
    }

    deinit {
        close(descriptor)
    }

    public func setFeature(_ report: [UInt8]) throws {
        var buffer = [Self.reportID] + report
        let result = ioctl(descriptor, HIDIOCTL.setFeature(length: buffer.count), &buffer)
        guard result >= 0 else {
            throw TransportError.reportFailed(operation: "Set feature report", code: errno)
        }
    }

    public func getFeature(length: Int) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: length + 1)
        buffer[0] = Self.reportID
        let result = ioctl(descriptor, HIDIOCTL.getFeature(length: buffer.count), &buffer)
        guard result >= 0 else {
            throw TransportError.reportFailed(operation: "Get feature report", code: errno)
        }
        // The returned count includes the leading report ID byte.
        return Array(buffer[1..<max(1, Int(result))])
    }

    public func writeOutput(_ report: [UInt8]) throws {
        let buffer = [Self.reportID] + report
        let written = write(descriptor, buffer, buffer.count)
        guard written == buffer.count else {
            throw TransportError.reportFailed(operation: "Write output report", code: written < 0 ? errno : EIO)
        }
    }

    /// Finds the hidraw node whose uevent carries HID_ID=0003:<vendor>:<product>,
    /// the format the kernel prints with "%04X:%08X:%08X".
    private static func devicePath(for deviceID: USBDeviceID) -> String? {
        let classDirectory = "/sys/class/hidraw"
        let expected = String(format: "HID_ID=%04X:%08X:%08X", usbBus, deviceID.vendorID, deviceID.productID)
        let nodes = (try? FileManager.default.contentsOfDirectory(atPath: classDirectory)) ?? []
        return nodes.sorted()
            .first { node in
                let uevent = (try? String(contentsOfFile: "\(classDirectory)/\(node)/device/uevent", encoding: .utf8)) ?? ""
                return uevent.split(separator: "\n").contains { $0 == expected }
            }
            .map { "/dev/\($0)" }
    }
}

/// The hidraw feature report ioctl numbers from <linux/hidraw.h>.
///
/// The kernel macro is _IOC(direction, type, number, size), packed as
/// direction << 30 | size << 16 | type << 8 | number. Both feature ioctls use
/// direction _IOC_WRITE | _IOC_READ (1 | 2 = 3, the same on x86_64 and arm64),
/// type 'H' (0x48) and the buffer length, report ID byte included, as size.
enum HIDIOCTL {
    private static let readWrite: UInt = 3
    private static let type: UInt = 0x48  // 'H'
    private static let setFeatureNumber: UInt = 0x06  // HIDIOCSFEATURE(len)
    private static let getFeatureNumber: UInt = 0x07  // HIDIOCGFEATURE(len)

    static func setFeature(length: Int) -> UInt {
        request(number: setFeatureNumber, size: length)
    }

    static func getFeature(length: Int) -> UInt {
        request(number: getFeatureNumber, size: length)
    }

    private static func request(number: UInt, size: Int) -> UInt {
        readWrite << 30 | UInt(size) << 16 | type << 8 | number
    }
}
#endif
