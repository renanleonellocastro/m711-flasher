/// Runs the same steps, in the same order, as the update thread of
/// ZXW_FW_Update_Tool.exe (0x401c30), after its connect timer (0x403190).
/// See PROTOCOL.md, section "Update sequence".
public final class Flasher {
    public typealias Progress = (String) -> Void

    private let client: ISPClient
    private let image: FirmwareImage
    private let progress: Progress
    private let starter: ApplicationStarter

    public init(client: ISPClient, image: FirmwareImage, progress: @escaping Progress) {
        self.client = client
        self.image = image
        self.progress = progress
        starter = ApplicationStarter(client: client, layout: image.layout, progress: progress)
    }

    /// The full update, exactly like the Windows tool.
    public func flash() throws {
        try starter.connect(step: "1/5")
        try erase(step: "2/5")
        try program(step: "3/5")
        try verify(step: "4/5")
        try starter.startApplication(step: "5/5")
    }

    /// Compares flash with the image without erasing or programming anything.
    public func verifyOnly() throws {
        try starter.connect(step: "1/2")
        try verify(step: "2/2")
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

    private func wordAddress(ofPage page: Int) -> UInt16 {
        UInt16(page * image.pageWords)
    }
}
