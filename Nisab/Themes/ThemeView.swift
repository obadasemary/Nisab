import NisabCore
import SwiftUI

struct ThemeView: View {
    static let title = Text("Theme", comment: "Title of the page where people choose how Nisab looks, and the row that opens it")

    @Environment(ThemeStore.self) private var themes
    let follow: FollowController
    var hasIsland = DeviceIsland.isPresent
    @State private var now = Date.now

    var body: some View {
        Form {
            Section {
                ThemePreview(follow: follow, hasIsland: hasIsland, now: now)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(PreviewPage())
            } footer: {
                themes.theme.id.summary.themeNote()
                    .accessibilityIdentifier("themeSummary")
            }
            Section {
                ThemeGrid()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } footer: {
                Text(note: whereItIsUsed).themeNote()
                    .accessibilityIdentifier("themeUse")
            }
            Section {
                NavigationLink {
                    FollowLookView(follow: follow, hasIsland: hasIsland).demoBar()
                } label: {
                    if hasIsland {
                        Text("What the island shows", comment: "Row on the page Theme that opens the page Dynamic Island")
                    } else {
                        Text("What the Lock Screen shows", comment: "Row on the page Theme that opens the page Lock Screen, on devices without a Dynamic Island")
                    }
                }
                .accessibilityIdentifier("themeIsland")
            }
            .themeRows()
        }
        .themeScreen()
        .navigationTitle(Self.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var whereItIsUsed: String {
        switch (hasIsland, themes.theme.isDarkOnly) {
        case (true, false):
            String(
                localized: "Used in the app, the widgets, the Lock Screen and the Dynamic Island. Light or Dark follows your iPhone.",
                locale: DisplayLocale.current,
                comment: "Under the themes to choose from"
            )
        case (true, true):
            String(
                localized: "Used in the app, the widgets, the Lock Screen and the Dynamic Island. Dark only.",
                locale: DisplayLocale.current,
                comment: "Under the themes to choose from, while the chosen theme has no light colors"
            )
        case (false, false):
            String(
                localized: "Used in the app, the widgets and the Lock Screen. Light or Dark follows your device.",
                locale: DisplayLocale.current,
                comment: "Under the themes to choose from, on devices without a Dynamic Island"
            )
        case (false, true):
            String(
                localized: "Used in the app, the widgets and the Lock Screen. Dark only.",
                locale: DisplayLocale.current,
                comment: "Under the themes to choose from, on devices without a Dynamic Island, while the chosen theme has no light colors"
            )
        }
    }
}

private struct ThemePreview: View {
    private static let provider = "claude"

    @Environment(\.locale) private var locale
    let follow: FollowController
    let hasIsland: Bool
    let now: Date

    var body: some View {
        VStack(spacing: 12) {
            ProviderCardSummary(model: .sample(now: now), provider: Self.provider)
                .themeCard(isPadded: false)
            if hasIsland {
                activity.island()
                    .overlay { Capsule().strokeBorder(.gray.opacity(0.35)) }
            } else {
                activity.lockScreen.lockScreenCard()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Preview of the theme", comment: "Read by VoiceOver: the sample that shows how the chosen theme looks"))
        .accessibilityIdentifier("themePreview")
    }

    private var activity: FollowPreview {
        FollowPreview(state: FollowPreview.state(FollowChoice([Self.provider]), count: 1, settings: follow.settings, now: now))
    }
}

private extension ProviderCardModel {
    static func sample(now: Date) -> ProviderCardModel {
        ProviderCardModel(
            title: title(for: "claude"),
            plan: String(localized: "Sample plan", locale: DisplayLocale.current, comment: "The name of the subscription in the sample data"),
            rows: [("Session", 62.0, 7_080.0), ("Weekly", 41.0, 255_600.0)].map { label, used, seconds in
                WindowRow(
                    label: WindowLabel.text(label), usedPercent: used, countdown: CountdownFormatter.resets(now.addingTimeInterval(seconds), now: now)
                )
            }
        )
    }
}

private struct PreviewPage: View {
    @Environment(\.themeStyle) private var style

    var body: some View {
        if style.hasSystemSurfaces { Color(uiColor: .systemBackground) } else { ThemePage() }
    }
}

private struct ThemeGrid: View {
    @Environment(ThemeStore.self) private var themes
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 240 : 130, maximum: 320), spacing: 14, alignment: .top)], spacing: 16) {
            ForEach(themes.themes) { theme in
                ThemeChoice(theme: theme, tallest: tallest ?? theme, isSelected: theme.id == themes.theme.id) { themes.apply(theme) }
            }
        }
        .padding(2)
    }

    private var tallest: Theme? { themes.themes.max { $0.bar.height(.share) < $1.bar.height(.share) } }
}

private struct ThemeChoice: View {
    private static let corner: CGFloat = 20

    @Environment(\.themeStyle) private var style
    @Environment(\.colorScheme) private var colorScheme
    let theme: Theme
    let tallest: Theme
    let isSelected: Bool
    let apply: () -> Void

    var body: some View {
        Button(action: apply) {
            VStack(spacing: 8) {
                ThemeTile()
                    .environment(\.theme, tallest)
                    .hidden()
                    .overlay {
                        ThemeTile()
                            .environment(\.theme, theme)
                            .environment(\.colorScheme, theme.scheme(for: colorScheme))
                    }
                    .clipShape(.rect(cornerRadius: Self.corner))
                    .overlay {
                        RoundedRectangle(cornerRadius: Self.corner, style: .continuous)
                            .strokeBorder(isSelected ? style.tintColor : .gray.opacity(0.35), lineWidth: isSelected ? 3 : 1)
                    }
                    .accessibilityHidden(true)
                HStack(spacing: 6) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(style.tintColor).accessibilityHidden(true)
                    }
                    theme.id.name.foregroundStyle(style.primary)
                }
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(theme.id.summary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("theme-\(theme.id.rawValue)")
    }
}

private struct ThemeTile: View {
    private static let bars = [("codex", 0.42), ("claude", 0.72), ("cursor", 0.58)]

    @Environment(\.themeStyle) private var style

    var body: some View {
        if style.hasSystemMarks {
            drawing.foregroundStyle(Color.primary).fontDesign(nil)
        } else {
            drawing.themeText()
        }
    }

    private var drawing: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Limits").font(.headline).foregroundStyle(.primary)
            VStack(spacing: 9) {
                ForEach(Self.bars, id: \.0) { provider, fraction in
                    ThemeBar(fraction: fraction, fill: .provider(provider), place: .share)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .themeCard(isPadded: false)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 130, maxHeight: .infinity, alignment: .topLeading)
        .background { PreviewPage() }
        .dynamicTypeSize(.large)
    }
}
