/// Connects to the bootloader, selects the user program as boot target and
/// jumps to it. Program memory is never touched, so only the layout is needed.
public final class ApplicationStarter {
    /// ExecuteProgramFrom(2) selects the user program: nibble 2 when the code
    /// starts at word 0x400, nibble 6 for any other code start (0x1000bf7a).
    static let largeCodeStartWords = 0x400
    static let applicationSelectionForLargeCodeStart: UInt8 = 2
    static let applicationSelection: UInt8 = 6

    public typealias Progress = (String) -> Void

    private let client: ISPClient
    private let layout: FlashLayout
    private let progress: Progress

    public init(client: ISPClient, layout: FlashLayout, progress: @escaping Progress) {
        self.client = client
        self.layout = layout
        self.progress = progress
    }

    /// Selects the user program and jumps to it, without touching program memory.
    public func start() throws {
        try connect(step: "1/2")
        try startApplication(step: "2/2")
    }

    func connect(step: String) throws {
        progress("[\(step)] Connecting to the bootloader")
        let status = try client.connect()
        progress("        Status before update: \(status)")
        try client.setPageSize(words: layout.pageWords)
    }

    func startApplication(step: String) throws {
        progress("[\(step)] Selecting the user program as boot target and starting it")
        try client.setBootSelection(applicationBootSelection)
        progress("        Status after boot selection: \(try client.readStatus())")
        client.runApplication()
        progress("        Mouse program started")
    }

    private var applicationBootSelection: UInt8 {
        layout.codeStartWords == Self.largeCodeStartWords
            ? Self.applicationSelectionForLargeCodeStart
            : Self.applicationSelection
    }
}
