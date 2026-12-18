/// Where the user program lives in program memory. The start sequence needs
/// only these two facts, so it can run without a firmware file.
public struct FlashLayout: Equatable, Sendable {
    public let pageWords: Int
    public let codeStartWords: Int

    public init(pageWords: Int, codeStartWords: Int) {
        self.pageWords = pageWords
        self.codeStartWords = codeStartWords
    }

    /// The M711 layout, as `m711flash info FlashCode.bin` reports it for the
    /// vendor firmware v1.12: 64 word pages, application from word 0x200.
    public static let m711 = FlashLayout(pageWords: 64, codeStartWords: 0x200)
}
