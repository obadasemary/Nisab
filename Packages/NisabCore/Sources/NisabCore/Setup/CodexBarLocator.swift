#if os(macOS)
import Foundation

public struct CodexBarLocator: Sendable {
    public static let defaultCandidates: [URL] = {
        let bundledTool = "CodexBar.app/Contents/Helpers/CodexBarCLI"
        return [
            URL(filePath: "/Applications").appending(path: bundledTool),
            FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications").appending(path: bundledTool),
            URL(filePath: "/opt/homebrew/bin/codexbar"),
            URL(filePath: "/usr/local/bin/codexbar"),
        ]
    }()

    private let candidates: [URL]

    public init(candidates: [URL] = CodexBarLocator.defaultCandidates) {
        self.candidates = candidates
    }

    public func locate() -> URL? {
        candidates.first { url in
            let path = url.path(percentEncoded: false)
            var isDirectory: ObjCBool = false
            return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
                && !isDirectory.boolValue
                && FileManager.default.isExecutableFile(atPath: path)
        }
    }
}
#endif
