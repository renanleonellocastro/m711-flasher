/// Runs the same steps, in the same order, as the update thread of
/// ZXW_FW_Update_Tool.exe (0x401c30), after its connect timer (0x403190).
/// See PROTOCOL.md, section "Update sequence".
public final class Flasher {
    /// ExecuteProgramFrom(2) selects the user program: nibble 2 when the code
    /// starts at word 0x400, nibble 6 for any other code start (0x1000bf7a).
    static let largeCodeStartWords = 0x400
    static let applicationSelectionForLargeCodeStart: UInt8 = 2
    static let applicationSelection: UInt8 = 6

    public typealias Progress = (String) -> Void

    private let client: ISPClient
    private let image: FirmwareImage
    private let progress: Progress

    public init(client: ISPClient, image: FirmwareImage, progress: @escaping Progress) {
        self.client = client
        self.image = image
        self.progress = progress
    }

    /// The full update, exactly like the Windows tool.
    public func flash() throws {
        try identifyBootloader(step: "1/5")
        try erase(step: "2/5")
        try program(step: "3/5")
        try verify(step: "4/5")
        try startApplication(step: "5/5")
    }

    /// Compares flash with the image without erasing or programming anything.
    public func verifyOnly() throws {
        try identifyBootloader(step: "1/2")
        try verify(step: "2/2")
    }

    /// Selects the user program and jumps to it, without touching program memory.
    public func startOnly() throws {
        try identifyBootloader(step: "1/2")
        try startApplication(step: "2/2")
    }

    private func identifyBootloader(step: String) throws {
        progress("[\(step)] Connecting to the bootloader")
        let status = try client.connect()
        progress("        Status before update: \(status)")
        try client.setPageSize(words: image.pageWords)
    }

    private func erase(step: String) throws {
        progress("[\(step)] Erasing \(image.pageCount) pages of \(image.pageWords) words")
        for page in 0..<image.pageCount {
            try client.erasePage(wordAddress: wordAddress(ofPage: page))
        }
    }

    private func program(step: String) throws {
        progress("[\(step)] Programming \(image.applicationArea.count) bytes")
        try client.program(image.applicationArea, wordAddress: 0, pageWords: image.pageWords)
    }

    private func verify(step: String) throws {
        progress("[\(step)] Verifying \(image.pageCount) pages")
        let pageBytes = image.pageWords * 2
        for page in 0..<image.pageCount {
            let block = Array(image.applicationArea[(page * pageBytes)..<((page + 1) * pageBytes)])
            try client.verify(block, wordAddress: wordAddress(ofPage: page))
        }
    }

    private func startApplication(step: String) throws {
        progress("[\(step)] Selecting the user program as boot target and starting it")
        try client.setBootSelection(applicationBootSelection)
        progress("        Status after boot selection: \(try client.readStatus())")
        client.runApplication()
        progress("        Mouse program started")
    }

    private var applicationBootSelection: UInt8 {
        image.codeStartWords == Self.largeCodeStartWords
            ? Self.applicationSelectionForLargeCodeStart
            : Self.applicationSelection
    }

    private func wordAddress(ofPage page: Int) -> UInt16 {
        UInt16(page * image.pageWords)
    }
}
