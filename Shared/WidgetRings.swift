import NisabCore
import SwiftUI
import WidgetKit

struct WidgetRing: Equatable {
    let title: String
    let fraction: Double?
    let percent: String
    let countdown: String?

    init(_ provider: WidgetContent.ProviderEntry, at date: Date, locale: Locale) {
        let window = provider.windows.first
        title = provider.title
        fraction = window?.fraction
        percent = window?.widgetPercent(locale: locale) ?? FollowRowModel.unknownPercent
        countdown = window?.resetsAt.flatMap { $0.timeIntervalSince(date) > 60 ? CountdownFormatter.short($0, now: date, locale: locale) : nil }
    }

    static func spoken(
        _ providers: [WidgetContent.ProviderEntry], readingDate: Date?, at date: Date, isHidden: Bool, locale: Locale
    ) -> String {
        let parts = providers.flatMap { provider -> [String] in
            guard !isHidden, let window = provider.windows.first else {
                return [provider.title, provider.spokenUsage(isHidden: isHidden, locale: locale)]
            }
            return [provider.title, window.usageText(locale: locale), window.countdown].compactMap(\.self)
        }
        let reading = DisplayText.joined(parts, .comma, locale: locale)
        guard let readingDate else { return reading }
        let formatted = WidgetReadingDate.formatted(readingDate, relativeTo: date, locale: locale)
        return String(localized: LocalizedStringResource(
            "\(reading), last reading \(formatted)", table: "Shared", locale: locale,
            comment: "Read by VoiceOver: a provider or its usage, then the time of the reading"
        ))
    }
}

struct WidgetRings: View {
    enum Layout { case circle, rectangle }

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    let providers: [WidgetContent.ProviderEntry]
    let readingDate: Date?
    let date: Date
    let layout: Layout

    private var rings: [WidgetRing] { providers.map { WidgetRing($0, at: date, locale: locale) } }

    var body: some View {
        GeometryReader { geometry in
            switch layout {
            case .circle: circle(side: min(geometry.size.width, geometry.size.height))
            case .rectangle: rectangle(geometry.size)
            }
        }
        .fontDesign(nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: WidgetRing.spoken(
            providers, readingDate: readingDate, at: date, isHidden: redactionReasons.contains(.privacy), locale: locale
        )))
    }

    private func circle(side: CGFloat) -> some View {
        ZStack {
            AccessoryWidgetBackground().padding(2)
            WidgetRingDial(rings: rings, isOld: readingDate != nil)
                .frame(width: side * 0.88, height: side * 0.88)
            if readingDate != nil {
                Image(systemName: "clock.fill").font(.system(size: side * 0.17))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func rectangle(_ size: CGSize) -> some View {
        let side = min(size.height * 0.68, size.width * 0.34).rounded()
        return HStack(spacing: 6) {
            WidgetRingDial(rings: rings, isOld: readingDate != nil)
                .frame(width: side, height: side)
            WidgetRingRows(
                rings: rings, readingTime: WidgetCircle.oldReading(readingDate, at: date, isSmall: true, locale: locale)
            )
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WidgetRingDial: View {
    private static let sweep = 0.75

    @Environment(\.redactionReasons) private var redactionReasons
    let rings: [WidgetRing]
    let isOld: Bool

    static func shade(_ index: Int) -> Double { [1, 0.74, 0.5][min(index, 2)] }

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let line = side * (rings.count > 2 ? 0.075 : 0.095)
            let gap = side * (rings.count > 2 ? 0.05 : 0.065)
            ZStack {
                ForEach(Array(rings.enumerated()), id: \.offset) { index, ring in
                    let circle = Circle().inset(by: line / 2 + CGFloat(index) * (line + gap))
                    let end = Self.sweep * (redactionReasons.contains(.privacy) ? 0 : ring.fraction ?? 0)
                    circle.trim(from: end, to: Self.sweep)
                        .stroke(.primary.opacity(0.2), style: StrokeStyle(lineWidth: line * 0.45, dash: ring.fraction == nil ? [line * 0.5, line * 0.6] : []))
                    circle.trim(from: 0, to: end)
                        .stroke(.primary.opacity(Self.shade(index)), lineWidth: line)
                        .widgetAccentable()
                        .privacySensitive()
                }
            }
            .rotationEffect(.degrees(-90))
        }
        .environment(\.layoutDirection, .leftToRight)
        .opacity(isOld ? 0.6 : 1)
    }
}

private struct WidgetRingRows: View {
    private static let smallest: CGFloat = 10
    private static let largest: CGFloat = 18

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .caption) private var preferred: CGFloat = 13
    let rings: [WidgetRing]
    let readingTime: String?

    private var hasCountdowns: Bool { rings.count == 2 && readingTime == nil }

    private var sizes: [CGFloat] {
        Array(stride(from: min(max(preferred, Self.smallest), Self.largest), to: Self.smallest, by: -1)) + [Self.smallest]
    }

    var body: some View {
        ViewThatFits {
            ForEach(sizes, id: \.self) { rows($0, showsCountdowns: hasCountdowns) }
            ViewThatFits(in: .vertical) {
                rows(Self.smallest, showsCountdowns: hasCountdowns)
                rows(Self.smallest, showsCountdowns: false)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func rows(_ size: CGFloat, showsCountdowns: Bool) -> some View {
        VStack(alignment: .leading, spacing: rings.count > 2 && readingTime == nil ? 4 : 2) {
            ForEach(Array(rings.enumerated()), id: \.offset) { index, ring in
                row(ring, index: index, size: size)
                if showsCountdowns, let countdown = ring.countdown {
                    Text(countdown)
                        .font(.system(size: detail(size)))
                        .foregroundStyle(.themeSecondary)
                        .padding(.leading, 6)
                        .padding(.bottom, index == 0 ? 3 : 0)
                }
            }
            if let readingTime {
                HStack(spacing: 3) {
                    Image(systemName: "clock.fill").font(.system(size: detail(size) - 2))
                    Text(readingTime).font(.system(size: detail(size)))
                }
                .foregroundStyle(.themeSecondary)
            }
        }
        .lineLimit(1)
    }

    private func detail(_ size: CGFloat) -> CGFloat { max(Self.smallest, size - 2) }

    private func row(_ ring: WidgetRing, index: Int, size: CGFloat) -> some View {
        HStack(spacing: 0) {
            Capsule().fill(.primary.opacity(WidgetRingDial.shade(index)))
                .frame(width: 3, height: size * 0.85)
                .padding(.trailing, 3)
            Text(DisplayText.isolated(ring.title, locale: locale))
                .font(.system(size: size, weight: .semibold))
            Spacer(minLength: 3)
            Text(ring.percent)
                .font(.system(size: size, weight: .medium).monospacedDigit())
                .fixedSize()
                .privacySensitive()
        }
    }
}
