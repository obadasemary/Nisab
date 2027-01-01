import SwiftUI
import WidgetKit

struct ThemeBar: View {
    enum Fill: Equatable {
        case provider(String)
        case old
        case state(Color)
    }

    private static let ticks = [0.2, 0.4, 0.6, 0.8]
    private static let smallestCell: CGFloat = 2

    @Environment(\.themeStyle) private var style
    @Environment(\.layoutDirection) private var layoutDirection
    let fraction: Double
    let fill: Fill
    let place: ThemeBarStyle.Place
    var isHidden = false

    private var bar: ThemeBarStyle { style.theme.bar }
    private var part: Double { min(max(fraction, 0), 1) }
    private var isSmall: Bool { place != .limit && place != .share }

    var body: some View {
        GeometryReader { geometry in
            switch bar.shape {
            case .capsule: filled(Capsule(), width: geometry.size.width)
            case let .rounded(radius): filled(RoundedRectangle(cornerRadius: radius, style: .continuous), width: geometry.size.width)
            case let .endDot(line): endDot(line: line, size: geometry.size)
            case let .outline(inset): outline(inset: isSmall ? min(inset, 1.5) : inset, size: geometry.size)
            case let .ruled(endLine): ruled(endLine: endLine, width: geometry.size.width)
            case let .cells(count, gap): cells(count: isSmall ? count / 2 : count, gap: isSmall ? gap * 0.75 : gap, width: geometry.size.width)
            }
        }
        .frame(height: bar.height(place))
    }

    @ViewBuilder
    private func filled(_ shape: some Shape, width: CGFloat) -> some View {
        let fill = shape.fill(color).frame(width: width * part).modifier(FilledPart(isHidden: isHidden))
        if isSmall {
            shape.fill(track).overlay(alignment: .leading) { fill }
        } else if hasTicks {
            ZStack(alignment: .leading) {
                shape.fill(track)
                fill
                ForEach(Self.ticks, id: \.self) { fraction in
                    Rectangle()
                        .fill(.background.opacity(0.7))
                        .frame(width: 1)
                        .offset(x: width * fraction)
                }
            }
            .clipShape(shape)
        } else {
            ZStack(alignment: .leading) {
                shape.fill(track)
                fill
            }
        }
    }

    private func endDot(line: CGFloat, size: CGSize) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(track).frame(height: line)
            Group {
                Capsule().fill(style.primary).frame(width: size.width * part, height: line)
                Circle().fill(color).frame(width: size.height, height: size.height).padding(.leading, max(size.width - size.height, 0) * part)
            }
            .modifier(FilledPart(isHidden: isHidden))
        }
        .frame(maxHeight: .infinity)
    }

    private func outline(inset: CGFloat, size: CGSize) -> some View {
        ZStack(alignment: .leading) {
            Capsule().fill(track)
            Capsule().strokeBorder(trackBorder, lineWidth: 1)
            Capsule()
                .fill(color)
                .frame(width: max(size.width - 2 * inset, 0) * part, height: max(size.height - 2 * inset, 0))
                .padding(.horizontal, inset)
                .modifier(FilledPart(isHidden: isHidden))
        }
    }

    private func ruled(endLine: CGFloat, width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(track)
            Rectangle().strokeBorder(trackBorder, lineWidth: 1)
            Rectangle()
                .fill(color)
                .overlay(alignment: .trailing) { Rectangle().fill(style.primary).frame(width: min(endLine, width * part)) }
                .frame(width: width * part)
                .modifier(FilledPart(isHidden: isHidden))
        }
    }

    private func cells(count: Int, gap: CGFloat, width: CGFloat) -> some View {
        let shown = max(min(count, Int((width + gap) / (Self.smallestCell + gap))), 1)
        let full = part == 0 ? 0 : max(Int((Double(shown) * part).rounded()), 1)
        return HStack(spacing: gap) {
            ForEach(0..<shown, id: \.self) { index in
                Rectangle()
                    .fill(track)
                    .overlay {
                        if index < full { Rectangle().fill(color).modifier(FilledPart(isHidden: isHidden)) }
                    }
            }
        }
    }

    private var hasTicks: Bool { bar.hasTicks && place == .limit }

    private var color: AnyShapeStyle {
        switch fill {
        case .old: AnyShapeStyle(style.secondaryColor)
        case let .state(color): AnyShapeStyle(color)
        case let .provider(name):
            if let end = style.providerEnd(name) {
                AnyShapeStyle(LinearGradient(
                    colors: [style.provider(name), end], startPoint: layoutDirection == .leftToRight ? .leading : .trailing,
                    endPoint: layoutDirection == .leftToRight ? .trailing : .leading
                ))
            } else {
                AnyShapeStyle(style.provider(name))
            }
        }
    }

    private var track: AnyShapeStyle {
        if case let .provider(opacity, onIsland) = bar.track, style.surface != .singleColor, case let .provider(name) = fill {
            return AnyShapeStyle(style.provider(name).opacity(style.surface == .island ? onIsland : opacity))
        }
        guard style.hasSystemMarks else { return AnyShapeStyle(style.palette.track.color) }
        if case .outline = bar.shape, style.surface == .island { return AnyShapeStyle(.clear) }
        return switch place {
        case .limit, .share: AnyShapeStyle(.quaternary)
        case .widget, .widgetRectangle: AnyShapeStyle(.primary.opacity(0.13))
        case .activity, .activityWeek: AnyShapeStyle(.primary.opacity(0.15))
        }
    }

    private var trackBorder: AnyShapeStyle {
        guard !style.hasSystemMarks, let border = style.palette.trackBorder else { return AnyShapeStyle(.primary.opacity(0.36)) }
        return AnyShapeStyle(border.color)
    }
}

private struct FilledPart: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        content.opacity(isHidden ? 0 : 1).widgetAccentable()
    }
}
