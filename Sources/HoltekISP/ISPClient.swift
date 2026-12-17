/// Bootloader operations, one method per ISPDLL.dll routine they mirror.
public final class ISPClient {
    /// HT_WriteUSB splits data into OutputReportByteLength minus the report ID byte.
    static let outputReportLength = 64
    static let acknowledgeReads = 5
    static let transferAttempts = 3
    static let bootSelectionAttempts = 100
    static let busyPolls = 99
    /// Boot selection bits cleared before programming (0x1000cec0 masks with 0xFC).
    static let applicationBootBits: UInt8 = 0x03

    private let transport: HIDTransport
    /// The bootloader reports acknowledged addresses as absolute flash addresses,
    /// so every expected value includes the code start (0x1000c4f0, 0x1000c871).
    private let codeStartWords: UInt16

    public init(transport: HIDTransport, codeStartWords: Int = 0) {
        self.transport = transport
        self.codeStartWords = UInt16(codeStartWords)
    }

    public func readStatus() throws -> BootloaderStatus {
        try BootloaderStatus(raw: transport.getFeature(length: ISPCommand.reportLength))
    }

    /// ConnectToBootloader (0x1000bdf0) then 0x1000c8e0: check the signature, send the handshake.
    @discardableResult
    public func connect() throws -> BootloaderStatus {
        let status = try readStatus()
        guard status.hasSignature else { throw ISPError.missingSignature(status) }
        try send(.handshake)
        return status
    }

    /// 0x1000c9a0, sent by LoadProgdataEx once the image is loaded (0x1000a372).
    public func setPageSize(words: Int) throws {
        try send(.pageSize(isSixtyFourWords: words == 64))
    }

    /// 0x1000c710: page erase wrapped in a write session.
    public func erasePage(wordAddress: UInt16) throws {
        try send(.writeSession(open: true))
        try send(.erasePage(wordAddress: wordAddress))
        try send(.writeSession(open: false))
    }

    /// 0x1000c1f0: invalidate the boot selection, stream the image twice, wait for the
    /// acknowledge, close the session, then run the post program check (0x1000c560).
    public func program(_ data: [UInt8], wordAddress: UInt16, pageWords: Int) throws {
        try clearApplicationBootBits()
        try send(.writeSession(open: true))
        let command = ISPCommand.program(wordAddress: wordAddress, byteCount: UInt16(data.count))
        for _ in 0..<2 {  // ISPDLL sends the whole transfer twice (loop counter at 0x1000c4c6).
            try send(command)
            try writeData(data, chunkSize: pageWords * 2)
        }
        try waitForAcknowledge(acknowledgeAddress(after: wordAddress, byteCount: data.count))
        try send(.writeSession(open: false))
        try postProgramCheck(data, wordAddress: wordAddress, pageWords: pageWords)
    }

    /// 0x1000c7e0: send a block for comparison; the bootloader flags a mismatch in bit 7.
    public func verify(_ block: [UInt8], wordAddress: UInt16) throws {
        let command = ISPCommand.verify(wordAddress: wordAddress, byteCount: UInt16(block.count))
        let expected = acknowledgeAddress(after: wordAddress, byteCount: block.count)
        var status: BootloaderStatus?
        for _ in 0..<Self.transferAttempts where status?.acknowledgedAddress != expected {
            try send(command)
            try writeData(block, chunkSize: block.count)
            status = try readAcknowledge(expected)
        }
        guard let status, !status.isBusyOrMismatch else {
            throw ISPError.verifyMismatch(wordAddress: wordAddress)
        }
    }

    /// 0x1000cf60, reached through ExecuteProgramFrom: replace the low nibble of the flags.
    public func setBootSelection(_ selection: UInt8) throws {
        let status = try readStatus()
        let flags = (status.flags & ~BootloaderStatus.bootSelectionMask) | (selection & BootloaderStatus.bootSelectionMask)
        try send(.bootSelection(flags: flags))
    }

    /// SwitchToUserProgram (0x1000bee0).
    /// The chip jumps to the mouse program as soon as it receives this command,
    /// so USB drops before the report is acknowledged. A send error here is expected.
    public func runApplication() {
        try? send(.runApplication)
    }

    // MARK: Private helpers

    private func acknowledgeAddress(after wordAddress: UInt16, byteCount: Int) -> UInt16 {
        codeStartWords &+ wordAddress &+ UInt16(byteCount / 2)
    }

    private func send(_ command: ISPCommand) throws {
        try transport.setFeature(command.bytes)
    }

    /// HT_WriteUSB: each chunk is zero padded to whole 64 byte output reports.
    private func writeData(_ data: [UInt8], chunkSize: Int) throws {
        for chunkStart in stride(from: 0, to: data.count, by: chunkSize) {
            let chunk = data[chunkStart..<min(chunkStart + chunkSize, data.count)]
            for reportStart in stride(from: chunk.startIndex, to: chunk.endIndex, by: Self.outputReportLength) {
                var report = Array(chunk[reportStart..<min(reportStart + Self.outputReportLength, chunk.endIndex)])
                report += [UInt8](repeating: 0, count: Self.outputReportLength - report.count)
                try transport.writeOutput(report)
            }
        }
    }

    /// 0x1000ce10: up to five status reads looking for the expected word address.
    private func readAcknowledge(_ expected: UInt16) throws -> BootloaderStatus {
        var status = try readStatus()
        for _ in 1..<Self.acknowledgeReads where status.acknowledgedAddress != expected {
            status = try readStatus()
        }
        return status
    }

    private func waitForAcknowledge(_ expected: UInt16) throws {
        let status = try readAcknowledge(expected)
        guard status.acknowledgedAddress == expected else {
            throw ISPError.acknowledgeTimeout(expected: expected, last: status)
        }
    }

    /// 0x1000c254 to 0x1000c2ea: retry until the bootloader reports the two low
    /// boot bits cleared and every other flag bit (except bit 7) unchanged.
    private func clearApplicationBootBits() throws {
        let original = try readStatus().flags & ~Self.applicationBootBits
        for _ in 0..<Self.bootSelectionAttempts {
            let current = try readStatus().flags  // 0x1000cec0
            try send(.bootSelection(flags: current & ~Self.applicationBootBits))
            let settled = try pollWhileBusy()
            let unchanged = (settled.flags ^ original) & ~BootloaderStatus.busyOrMismatchBit == 0
            if settled.flags & Self.applicationBootBits == 0 && unchanged { return }
        }
        throw ISPError.bootSelectionTimeout
    }

    private func pollWhileBusy() throws -> BootloaderStatus {
        for _ in 0..<Self.busyPolls {
            let status = try readStatus()
            if !status.isBusyOrMismatch { return status }
        }
        throw ISPError.bootSelectionTimeout
    }

    /// 0x1000c560 runs one compare per page, but its address and data pointer never
    /// advance (0x1000c6bd reloads the same values), so every compare sends the same
    /// first `pageWords` bytes. Kept as is to match the Windows tool.
    private func postProgramCheck(_ data: [UInt8], wordAddress: UInt16, pageWords: Int) throws {
        let pageCount = data.count / 2 / pageWords
        let firstBlock = Array(data.prefix(pageWords))
        for _ in 0..<pageCount {
            try verify(firstBlock, wordAddress: wordAddress / 2)
        }
    }
}
