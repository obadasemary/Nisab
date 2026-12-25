import CoreTransferable
import NisabCore
import SwiftUI
import UIKit

enum ShareImageError: Error {
    case renderFailed
}

struct ShareImage: Transferable, Sendable {
    let snapshot: ShareSnapshot
    let colorScheme: ColorScheme
    var isSample = false

    var previewTitle: String {
        isSample ? ShareCardView.sampleMark(locale: DisplayLocale.current) : snapshot.previewTitle
    }

    @MainActor
    static func render(
        _ snapshot: ShareSnapshot, colorScheme: ColorScheme, locale: Locale = DisplayLocale.current, isSample: Bool = false
    ) -> UIImage? {
        let card = ShareCardView(snapshot: snapshot, isSample: isSample)
            .environment(\.colorScheme, colorScheme)
            .displayEnvironment(locale: locale)
        let renderer = ImageRenderer(content: card)
        renderer.proposedSize = ProposedViewSize(ShareCardView.size)
        renderer.scale = 1
        renderer.isOpaque = true
        return renderer.uiImage
    }

    @MainActor
    func pngData() throws -> Data {
        try Self.pngData(from: Self.render(snapshot, colorScheme: colorScheme, isSample: isSample))
    }

    static func pngData(from image: UIImage?) throws -> Data {
        guard let data = image?.pngData() else { throw ShareImageError.renderFailed }
        return data
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.pngData() }
            .suggestedFileName("Nisab usage.png")
    }
}
