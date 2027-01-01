import SwiftUI

struct FollowSettingMenu<Value: Hashable>: View {
    struct Option {
        let value: Value
        let text: Text
    }

    let title: Text
    let options: [Option]
    @Binding var selection: Value
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            Menu {
                picker
                    .pickerStyle(.inline)
                    .labelsHidden()
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    title
                    HStack(spacing: 8) {
                        selectedText
                        Image(systemName: "chevron.up.chevron.down")
                            .imageScale(.small)
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(.themeSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(selectedText)
        } else {
            picker
        }
    }

    private var picker: some View {
        Picker(selection: $selection) {
            ForEach(options, id: \.value) { $0.text.tag($0.value) }
        } label: {
            title
        }
    }

    private var selectedText: Text {
        options.first { $0.value == selection }?.text ?? Text(verbatim: "")
    }
}
