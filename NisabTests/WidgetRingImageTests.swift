import Foundation
import NisabCore
import SwiftUI
import Testing
import WidgetKit
@testable import Nisab

@Suite @MainActor
struct WidgetRingImageTests {
    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_RING_SAMPLE_DIR"]
    private static let tint = Color(red: 0.84, green: 0.92, blue: 1)
    private static let providers = ["claude", "codex", "cursor"]

    private struct Sample {
        let title: String
        let providers: [String]
        var isOld = false
        var isHidden = false
    }

    private static let samples = [
        Sample(title: "One", providers: ["claude"]), Sample(title: "Two", providers: ["claude", "codex"]), Sample(title: "Three", providers: providers),
        Sample(title: "Long name, used up, zero", providers: ["antigravity", "full", "zero"]),
        Sample(title: "Longest name", providers: ["alibabatokenplan", "elevenlabs", "antigravity"]),
        Sample(title: "Old, two", providers: ["claude", "codex"], isOld: true), Sample(title: "Old, three", providers: providers, isOld: true),
        Sample(title: "Zero and missing", providers: ["zero", "missing", "failed"]), Sample(title: "Hidden", providers: providers, isHidden: true)
    ]

    @Test(.enabled(if: directory != nil), arguments: ["en", "ar"], [1, 2, 3])
    func writesEachCountWhenAsked(_ language: String, _ count: Int) throws {
        for family in [WidgetFamily.accessoryCircular, .accessoryRectangular] {
            let isRound = family == .accessoryCircular
            let size = CGSize(width: isRound ? 76 : 172, height: 76), zoom = isRound ? 1.9 : 2.2
            let sample = Sample(title: "", providers: Array(Self.providers.prefix(count)))
            let view = try widget(sample, family, size, language)
                .scaleEffect(zoom).frame(width: size.width * zoom, height: size.height * zoom)
                .padding(24)
                .background(wallpaper, in: .rect(cornerRadius: 28))
            try save(view, "\(isRound ? "round" : "wide")-\(count)-\(language)", language)
        }
    }

    @Test(.enabled(if: directory != nil), arguments: FollowSamples.languages)
    func writesEveryStateWhenAsked(_ language: String) throws {
        try save(sheet(language) { sample in
            for text in [DynamicTypeSize.large, .accessibility5] {
                try cell(sample, CGSize(width: 76, height: 76), language).dynamicTypeSize(text)
                try cell(sample, CGSize(width: 172, height: 76), language).dynamicTypeSize(text)
            }
            try cell(sample, CGSize(width: 58, height: 58), language)
            try cell(sample, CGSize(width: 153, height: 68), language)
            try cell(sample, CGSize(width: 76, height: 76), language).opacity(0.45)
            try cell(sample, CGSize(width: 172, height: 76), language).opacity(0.45)
        }, "states-\(language)", language)
    }

    private func sheet(_ language: String, @CellBuilder cells: (Sample) throws -> [AnyView]) throws -> some View {
        let rows = try Self.samples.map { ($0.title, try cells($0)) }
        return VStack(alignment: .leading, spacing: 14) {
            ForEach(rows, id: \.0) { title, cells in
                Text(verbatim: title).font(.system(size: 11))
                HStack(spacing: 18) { ForEach(cells.indices, id: \.self) { cells[$0] } }
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(wallpaper)
    }

    private func cell(_ sample: Sample, _ size: CGSize, _ language: String) throws -> some View {
        try widget(sample, size.width == size.height ? .accessoryCircular : .accessoryRectangular, size, language)
    }

    private func widget(_ sample: Sample, _ family: WidgetFamily, _ size: CGSize, _ language: String) throws -> some View {
        let content = try RingSamples.content(sample.providers, isOld: sample.isOld, locale: FollowSamples.locale(language))
        return RingPicture.face(content, family: family, size: size, isHidden: sample.isHidden)
            .background { if family == .accessoryCircular { Circle().fill(.white.opacity(0.13)) } }
            .environment(\.colorScheme, .dark)
            .colorMultiply(Self.tint)
    }

    private var wallpaper: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.12, green: 0.2, blue: 0.36), Color(red: 0.2, green: 0.38, blue: 0.5), Color(red: 0.1, green: 0.13, blue: 0.27)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }

    private func save(_ view: some View, _ name: String, _ language: String) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let renderer = ImageRenderer(content: view.displayEnvironment(locale: FollowSamples.locale(language)))
        renderer.scale = 2
        try #require(renderer.uiImage?.pngData()).write(to: directory.appending(path: "\(name).png"))
    }
}

@resultBuilder
private enum CellBuilder {
    static func buildExpression(_ view: some View) -> [AnyView] { [AnyView(view)] }
    static func buildBlock(_ parts: [AnyView]...) -> [AnyView] { parts.flatMap(\.self) }
    static func buildArray(_ parts: [[AnyView]]) -> [AnyView] { parts.flatMap(\.self) }
}
