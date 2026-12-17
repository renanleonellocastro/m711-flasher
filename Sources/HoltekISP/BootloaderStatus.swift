/// The 8 byte status feature report the bootloader returns on every read.
///
/// Layout: byte 0 unused by the host, byte 1 flags, bytes 2 to 5 the ASCII
/// signature "iap-", bytes 6 and 7 the little endian word address the
/// bootloader acknowledges after a program or verify transfer.
public struct BootloaderStatus: CustomStringConvertible {
    public static let signature: [UInt8] = Array("iap-".utf8)

    /// Set while busy after a boot selection write, and after a verify that found a mismatch.
    static let busyOrMismatchBit: UInt8 = 0x80
    static let bootSelectionMask: UInt8 = 0x0F

    public let raw: [UInt8]

    public init(raw: [UInt8]) throws {
        guard raw.count >= ISPCommand.reportLength else {
            throw ISPError.shortStatus(raw)
        }
        self.raw = raw
    }

    public var flags: UInt8 { raw[1] }
    public var hasSignature: Bool { Array(raw[2..<6]) == Self.signature }
    public var acknowledgedAddress: UInt16 { UInt16(raw[6]) | UInt16(raw[7]) << 8 }
    public var isBusyOrMismatch: Bool { flags & Self.busyOrMismatchBit != 0 }
    public var bootSelection: UInt8 { flags & Self.bootSelectionMask }

    public var description: String {
        let hex = raw.map { String(format: "%02x", $0) }.joined(separator: " ")
        return "[\(hex)] signature=\(hasSignature ? "iap-" : "missing") "
            + String(format: "flags=0x%02x bootSelection=0x%x ack=0x%04x", flags, bootSelection, acknowledgedAddress)
    }
}

public enum ISPError: Error, CustomStringConvertible {
    case shortStatus([UInt8])
    case missingSignature(BootloaderStatus)
    case acknowledgeTimeout(expected: UInt16, last: BootloaderStatus)
    case bootSelectionTimeout
    case verifyMismatch(wordAddress: UInt16)

    public var description: String {
        switch self {
        case .shortStatus(let raw):
            return "Status report too short: \(raw.count) bytes"
        case .missingSignature(let status):
            return "Device is not a Holtek ISP bootloader: \(status)"
        case .acknowledgeTimeout(let expected, let last):
            return String(format: "Bootloader did not acknowledge address 0x%04x; last status ", expected) + last.description
        case .bootSelectionTimeout:
            return "Bootloader did not accept the boot selection change"
        case .verifyMismatch(let address):
            return String(format: "Verify failed at word address 0x%04x", address)
        }
    }
}
