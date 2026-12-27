import XCTest

@MainActor
final class PictureTests: XCTestCase {
    private static var retriesLeft = 40

    func testEnglish() throws {
        try takePictures(SampleApp(), name: "en")
    }

    func testEnglishLargestText() throws {
        try takePictures(SampleApp(largestText: true), name: "en-large")
    }

    func testArabic() throws {
        try takePictures(SampleApp(language: "ar", region: "EG"), name: "ar")
    }

    func testArabicLargestText() throws {
        try takePictures(SampleApp(language: "ar", region: "EG", largestText: true), name: "ar-large")
    }

    private func takePictures(_ sample: SampleApp, name: String) throws {
        for pose in Pose.all {
            sample.set(pose)
            for tab in SampleTab.allCases {
                sample.show(tab)
                takePicture(of: sample.app, name: "\(name)-\(pose.rawValue)-\(tab)")
            }
        }
    }

    private func takePicture(of app: XCUIApplication, name: String) {
        var shot = app.screenshot()
        while Self.retriesLeft > 0, !hasContent(shot.image) {
            Self.retriesLeft -= 1
            sleep(15)
            shot = app.screenshot()
        }
        XCTAssertTrue(hasContent(shot.image), "\(name) is black")
        keep(XCTAttachment(screenshot: shot, quality: .original), name: name)
        keep(XCTAttachment(string: app.debugDescription), name: "\(name)-elements")
    }

    private func hasContent(_ image: UIImage) -> Bool {
        guard let source = image.cgImage else { return false }
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn && pixels.enumerated().contains { $0.offset % 4 != 3 && $0.element > 60 }
    }
}
