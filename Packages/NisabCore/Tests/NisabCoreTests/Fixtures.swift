import Foundation

enum FixtureError: Error, CustomStringConvertible {
    case missing(String)

    var description: String {
        switch self {
        case .missing(let name):
            return "Fixture '\(name)' is missing from the NisabCoreTests bundle under Fixtures/"
        }
    }
}

enum Fixture {
    static func data(_ name: String) throws -> Data {
        let file = URL(fileURLWithPath: name)
        guard let url = Bundle.module.url(
            forResource: file.deletingPathExtension().lastPathComponent,
            withExtension: file.pathExtension,
            subdirectory: "Fixtures"
        ) else {
            throw FixtureError.missing(name)
        }
        return try Data(contentsOf: url)
    }
}
