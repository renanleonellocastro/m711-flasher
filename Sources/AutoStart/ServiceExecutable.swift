import Foundation

/// The m711flash binary a service will run. The service stores its absolute
/// path, so the binary must stay where it is.
public struct ServiceExecutable {
    /// Folders that are cleaned up or rebuilt, so a service pointing there breaks.
    static let temporaryFolderMarkers = ["/.build/", "/tmp/", "/private/var/folders/", "/Downloads/"]

    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    /// The running binary, with symbolic links resolved.
    public static func current() -> ServiceExecutable {
        let running = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
        return ServiceExecutable(url: running.resolvingSymlinksInPath())
    }

    public var isInTemporaryFolder: Bool {
        Self.temporaryFolderMarkers.contains { url.path.contains($0) }
    }
}
