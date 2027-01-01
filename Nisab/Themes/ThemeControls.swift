import SwiftUI
import UIKit

extension View {
    func themeSegments() -> some View { background { SegmentColors().accessibilityHidden(true) } }
}

private struct SegmentColors: UIViewRepresentable {
    func makeUIView(context: Context) -> SegmentColorsView { SegmentColorsView() }

    func updateUIView(_ view: SegmentColorsView, context: Context) {
        let style = context.environment.themeStyle
        view.show(style.segment.map { .init(selected: UIColor($0.color), text: UIColor(style.palette.text.color)) })
    }
}

private final class SegmentColorsView: UIView {
    struct Colors: Equatable {
        let selected: UIColor
        let text: UIColor
    }

    private struct Original {
        weak var control: UISegmentedControl?
        let selected: UIColor?
        let text: [NSAttributedString.Key: Any]?
    }

    private var colors: Colors?
    private var original: Original?

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ colors: Colors?) {
        self.colors = colors
        apply()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        apply()
    }

    private func apply() {
        guard window != nil, colors != nil || original != nil, let control = coveredControl else { return }
        if original?.control !== control {
            original = Original(control: control, selected: control.selectedSegmentTintColor, text: control.titleTextAttributes(for: .normal))
        }
        guard let original else { return }
        guard let colors else {
            control.selectedSegmentTintColor = original.selected
            control.setTitleTextAttributes(original.text, for: .normal)
            self.original = nil
            return
        }
        control.selectedSegmentTintColor = colors.selected
        control.setTitleTextAttributes((original.text ?? [:]).merging([.foregroundColor: colors.text]) { $1 }, for: .normal)
    }

    private var coveredControl: UISegmentedControl? {
        if let control = original?.control, control.window === window { return control }
        let center = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil)
        var ancestor = superview
        while let current = ancestor {
            if let control = current.segmentedControl(at: center) { return control }
            ancestor = current.superview
        }
        return nil
    }
}

private extension UIView {
    func segmentedControl(at point: CGPoint) -> UISegmentedControl? {
        if let control = self as? UISegmentedControl { return control.convert(control.bounds, to: nil).contains(point) ? control : nil }
        return subviews.lazy.compactMap { $0.segmentedControl(at: point) }.first
    }
}

struct ThemeTimePicker: View {
    @Environment(\.themeStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.locale) private var locale
    let title: Text
    @Binding var time: Date

    var body: some View {
        if style.hasSystemSurfaces {
            picker
        } else {
            LabeledContent {
                picker.labelsHidden().opacity(0.02).overlay { shownTime }
            } label: {
                title.accessibilityHidden(true)
            }
        }
    }

    private var picker: some View {
        DatePicker(selection: $time, displayedComponents: .hourAndMinute) { title }
    }

    private var shownTime: some View {
        Text(time.formatted(.display(locale: locale).hour().minute()))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(style.primaryColor)
            .background(style.primaryColor.opacity(isEnabled ? 0.09 : 0), in: .capsule)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
