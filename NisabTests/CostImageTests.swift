import Foundation
import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite @MainActor struct CostImageTests {
    @Test func rendersDemoContent() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "NisabCostSamples", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try render(colorScheme: .light, size: .large, name: "light", directory: directory)
        try render(colorScheme: .dark, size: .large, name: "dark", directory: directory)
        try render(colorScheme: .light, size: .accessibility3, name: "accessibility3", directory: directory)
        print("Cost samples: \(directory.path)")
    }

    private func render(colorScheme: ColorScheme, size: DynamicTypeSize, name: String, directory: URL) throws {
        let now = Date(timeIntervalSince1970: 1_798_747_200)
        let data = DemoData(now: now)
        let model = CostTabModel(overview: CostOverview(histories: data.costs, now: now), staleMessage: nil, errorMessage: nil)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let canvas = VStack(alignment: .leading, spacing: 16) {
            Text("Cost").font(.largeTitle.bold())
            CostPickers(preferences: CostPreferences(defaults: defaults), histories: data.costs)
            CostContent(model: model, measure: .cost)
        }
        .padding(16)
        .frame(width: 375)
        .background(Color(uiColor: .systemBackground))
        .environment(\.colorScheme, colorScheme)
        .environment(\.dynamicTypeSize, size)
        let host = UIHostingController(rootView: canvas)
        let size = host.sizeThatFits(in: CGSize(width: 375, height: CGFloat.greatestFiniteMagnitude))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = host
        window.overrideUserInterfaceStyle = colorScheme == .dark ? UIUserInterfaceStyle.dark : UIUserInterfaceStyle.light
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds, format: format)
        let rendered = renderer.image { context in
            if size.height > 2_000 {
                host.view.layer.render(in: context.cgContext)
            } else {
                #expect(host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true))
            }
        }
        window.isHidden = true
        let image = try #require(rendered.pngData())
        try image.write(to: directory.appending(path: "cost-\(name).png"))
    }
}
