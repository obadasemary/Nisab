import Darwin
import XCTest

@MainActor
struct LaunchedArguments {
    let received: [String]

    init?(of app: XCUIApplication) {
        guard let match = app.debugDescription.firstMatch(of: /pid: (\d+)/), let pid = Int32(match.1) else { return nil }
        var name = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &bytes, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return nil }
        let count = Int(bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) })
        let path = bytes[..<size].dropFirst(MemoryLayout<Int32>.size)
        let arguments = path.drop { $0 != 0 }.drop { $0 == 0 }
        received = arguments.split(separator: 0, maxSplits: count, omittingEmptySubsequences: false)
            .prefix(count).compactMap { String(bytes: $0, encoding: .utf8) }
        guard received.count == count, count > 0 else { return nil }
    }

    func missing(from expected: [String]) -> [String] {
        expected.filter { !received.contains($0) }
    }
}
