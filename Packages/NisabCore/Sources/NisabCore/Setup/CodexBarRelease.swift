#if os(macOS)
import Foundation
import Synchronization

public struct CodexBarRelease: Equatable, Sendable {
    public let version: String
    public let downloadURL: URL
    public let sha256: String

    public init(version: String, downloadURL: URL, sha256: String) {
        self.version = version
        self.downloadURL = downloadURL
        self.sha256 = sha256
    }

    public static func decode(_ data: Data) throws -> CodexBarRelease {
        guard let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
            throw InstallError.releaseUnreadable
        }
        let version = release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName
        let assetNames = ["CodexBar-macos-universal-\(version).zip", "CodexBar-macos-universal-\(release.tagName).zip"]
        guard !version.isEmpty,
              let asset = release.assets.first(where: { assetNames.contains($0.name) }),
              let url = URL(string: asset.downloadURL),
              isOfficialDownload(url),
              let digest = asset.digest, digest.hasPrefix("sha256:") else {
            throw InstallError.releaseUnreadable
        }
        let hex = digest.dropFirst("sha256:".count)
        guard hex.utf8.count == 64, hex.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }) else {
            throw InstallError.releaseUnreadable
        }
        return CodexBarRelease(version: version, downloadURL: url, sha256: hex.lowercased())
    }

    fileprivate static func isOfficialDownload(_ url: URL) -> Bool {
        let path = url.path(percentEncoded: false)
        return url.scheme?.lowercased() == "https"
            && url.host()?.lowercased() == "github.com"
            && (url.port == nil || url.port == 443)
            && url.user() == nil && url.password() == nil
            && path.hasPrefix("/steipete/CodexBar/")
            && !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
    }
}

private struct GitHubRelease: Decodable {
    let tagName: String
    let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case assets
    }
}

private struct GitHubReleaseAsset: Decodable {
    let name: String
    let downloadURL: String
    let digest: String?

    enum CodingKeys: String, CodingKey {
        case name
        case downloadURL = "browser_download_url"
        case digest
    }
}

public protocol ReleaseSource: Sendable {
    func latest() async throws -> CodexBarRelease
    func download(_ release: CodexBarRelease, progress: @escaping @Sendable (Double) -> Void) async throws -> URL
}

enum ReleaseDownloadRules {
    static let releaseLimit: Int64 = 2_000_000
    static let archiveLimit: Int64 = 400_000_000

    static func allowsRedirect(_ url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https",
              url.port == nil || url.port == 443, url.user() == nil, url.password() == nil,
              let host = url.host()?.lowercased(),
              host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty })
        else { return false }
        return host == "github.com" || host == "api.github.com"
            || host == "githubusercontent.com" || host.hasSuffix(".githubusercontent.com")
    }

    static func acceptsLength(_ length: Int64, limit: Int64) -> Bool {
        length <= limit
    }

    static func acceptsChunk(_ size: Int64, received: Int64, limit: Int64) -> Bool {
        received <= limit && size <= limit - received
    }
}

public struct GitHubReleaseSource: ReleaseSource {
    public init() {}

    public func latest() async throws -> CodexBarRelease {
        let url = URL(string: "https://api.github.com/repos/steipete/CodexBar/releases/latest")!
        let data = try await transfer(url, limit: ReleaseDownloadRules.releaseLimit)
        return try CodexBarRelease.decode(data)
    }

    public func download(_ release: CodexBarRelease, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        guard CodexBarRelease.isOfficialDownload(release.downloadURL) else { throw InstallError.releaseUnreadable }

        let files = FileManager.default
        let file = files.temporaryDirectory.appending(path: "NisabCodexBar-\(UUID().uuidString).zip")
        progress(0)
        guard files.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw InstallError.couldNotCopy
        }
        do {
            guard let handle = try? FileHandle(forWritingTo: file) else { throw InstallError.couldNotCopy }
            defer { try? handle.close() }
            _ = try await transfer(release.downloadURL, limit: ReleaseDownloadRules.archiveLimit, file: handle, progress: progress)
            progress(1)
            return file
        } catch {
            try? files.removeItem(at: file)
            throw error
        }
    }

    private func transfer(
        _ url: URL, limit: Int64, file: FileHandle? = nil, progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> Data {
        let runningTask = Mutex<URLSessionDataTask?>(nil)
        do {
            let data: Data = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let delegate = ReleaseTransfer(limit: limit, file: file, progress: progress, continuation: continuation)
                    let configuration = URLSessionConfiguration.ephemeral
                    configuration.urlCache = nil
                    let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
                    let task = session.dataTask(with: url)
                    runningTask.withLock { $0 = task }
                    if Task.isCancelled { task.cancel() }
                    task.resume()
                }
            } onCancel: {
                runningTask.withLock { $0 }?.cancel()
            }
            try Task.checkCancellation()
            return data
        } catch {
            try Task.checkCancellation()
            if let error = error as? URLError { throw Self.installError(for: error) }
            throw error
        }
    }

    private static func installError(for error: URLError) -> any Error {
        switch error.code {
        case .cancelled:
            return CancellationError()
        case .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost,
             .networkConnectionLost, .timedOut, .internationalRoamingOff, .callIsActive, .dataNotAllowed:
            return InstallError.offline
        default:
            return InstallError.releaseUnreadable
        }
    }
}

private final class ReleaseTransfer: NSObject, URLSessionDataDelegate {
    private struct TransferState {
        var buffer = Data()
        var received: Int64 = 0
        var length: Int64?
        var failure: InstallError?
    }

    private let state = Mutex(TransferState())
    private let limit: Int64
    private let file: FileHandle?
    private let progress: @Sendable (Double) -> Void
    private let continuation: CheckedContinuation<Data, any Error>

    init(limit: Int64, file: FileHandle?, progress: @escaping @Sendable (Double) -> Void, continuation: CheckedContinuation<Data, any Error>) {
        self.limit = limit
        self.file = file
        self.progress = progress
        self.continuation = continuation
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        guard ReleaseDownloadRules.allowsRedirect(request.url) else {
            state.withLock { $0.failure = .releaseUnreadable }
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
              ReleaseDownloadRules.allowsRedirect(response.url),
              ReleaseDownloadRules.acceptsLength(response.expectedContentLength, limit: limit)
        else {
            state.withLock { $0.failure = .releaseUnreadable }
            completionHandler(.cancel)
            return
        }
        state.withLock { $0.length = response.expectedContentLength }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let outcome: Result<Double?, InstallError> = state.withLock { state in
            guard state.failure == nil,
                  ReleaseDownloadRules.acceptsChunk(Int64(data.count), received: state.received, limit: limit)
            else {
                let error = state.failure ?? .releaseUnreadable
                state.failure = error
                return .failure(error)
            }
            do {
                if let file {
                    try file.write(contentsOf: data)
                } else {
                    state.buffer.append(data)
                }
            } catch {
                state.failure = .couldNotCopy
                return .failure(.couldNotCopy)
            }
            state.received += Int64(data.count)
            guard let length = state.length, length > state.received else { return .success(nil) }
            return .success(Double(state.received) / Double(length))
        }
        switch outcome {
        case .failure: dataTask.cancel()
        case .success(let fraction): if let fraction { progress(fraction) }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        session.finishTasksAndInvalidate()
        let result: Result<Data, any Error> = state.withLock { state in
            if let failure = state.failure { return .failure(failure) }
            if let error { return .failure(error) }
            guard state.length != nil else { return .failure(InstallError.releaseUnreadable) }
            return .success(state.buffer)
        }
        continuation.resume(with: result)
    }
}
#endif
