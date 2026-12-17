/// A stand in for the bootloader used by dry runs: it logs every report the
/// host would exchange and answers status reads the way ISPDLL expects, so the
/// whole flash sequence can be exercised without touching hardware.
public final class SimulatedBootloader: HIDTransport {
    public typealias Log = (String) -> Void

    /// Status bytes 0 and 1 read from a real M711 bootloader with `m711flash probe`.
    static let observedVersionByte: UInt8 = 0x50
    static let observedFlags: UInt8 = 0x64

    private let log: Log
    private let codeStartWords: UInt16
    private var flags = observedFlags
    private var acknowledgedAddress: UInt16 = 0
    private var pendingTransfer: (wordAddress: UInt16, byteCount: Int, received: Int)?

    public init(codeStartWords: Int, log: @escaping Log) {
        self.codeStartWords = UInt16(codeStartWords)
        self.log = log
    }

    public func setFeature(_ report: [UInt8]) throws {
        log("SET_FEATURE \(Self.hex(report))  \(Self.describe(report))")
        guard let code = ISPCommand.Code(rawValue: report[0]) else { return }
        switch code {
        case .program, .verify:
            let address = UInt16(report[1]) | UInt16(report[2]) << 8
            let count = Int(report[3]) | Int(report[4]) << 8
            pendingTransfer = (address, count, 0)
        case .bootSelection:
            flags = report[1] & ~BootloaderStatus.busyOrMismatchBit
        default:
            break
        }
    }

    public func getFeature(length: Int) throws -> [UInt8] {
        let ack = [UInt8(acknowledgedAddress & 0xFF), UInt8(acknowledgedAddress >> 8)]
        let report = [Self.observedVersionByte, flags] + BootloaderStatus.signature + ack
        log("GET_FEATURE -> \(Self.hex(report))")
        return Array(report.prefix(length))
    }

    public func writeOutput(_ report: [UInt8]) throws {
        log("OUTPUT      \(Self.hex(report))")
        guard var transfer = pendingTransfer else { return }
        transfer.received += report.count
        pendingTransfer = transfer
        if transfer.received >= transfer.byteCount {
            acknowledgedAddress = codeStartWords &+ transfer.wordAddress &+ UInt16(transfer.byteCount / 2)
            transfer.received = 0  // the program command repeats the transfer
            pendingTransfer = transfer
        }
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    private static func describe(_ report: [UInt8]) -> String {
        guard let code = ISPCommand.Code(rawValue: report[0]) else { return "unknown" }
        return String(describing: code)
    }
}
