import NisabCore
import SwiftUI

struct AppearanceSection: View {
    @Environment(ThemeStore.self) private var themes
    let follow: FollowController
    var hasIsland = DeviceIsland.isPresent

    var body: some View {
        Section {
            NavigationLink {
                ThemeView(follow: follow).demoBar()
            } label: {
                LabeledContent {
                    themes.theme.id.name
                } label: {
                    Label {
                        ThemeView.title
                    } icon: {
                        AppearanceIcon(symbol: "paintpalette.fill", light: 0x7A5AF0, dark: 0x7A5AF0)
                    }
                }
            }
            .accessibilityIdentifier("theme")
            NavigationLink {
                FollowLookView(follow: follow).demoBar()
            } label: {
                Label {
                    FollowLookView.title(hasIsland: hasIsland)
                } icon: {
                    AppearanceIcon(symbol: hasIsland ? "app.fill" : "lock.fill", light: 0x1C1C1E, dark: 0x77777C)
                }
            }
            .accessibilityIdentifier("followLook")
        } header: {
            Text("Appearance", comment: "Heading in Settings above Theme and Dynamic Island")
        } footer: {
            Text(note: note).themeNote()
        }
    }

    private var note: String {
        if hasIsland {
            String(
                localized: "Theme sets colors, letters and bars everywhere. Dynamic Island sets what it shows.", locale: DisplayLocale.current,
                comment: "Under the rows Theme and Dynamic Island in Settings"
            )
        } else {
            String(
                localized: "Theme sets colors, letters and bars everywhere. Lock Screen sets what it shows.", locale: DisplayLocale.current,
                comment: "Under the rows Theme and Lock Screen in Settings, on devices without a Dynamic Island"
            )
        }
    }
}

private struct AppearanceIcon: View {
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 29
    let symbol: String
    let light: ThemeColor
    let dark: ThemeColor

    var body: some View {
        Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .padding(size * 0.2)
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background((colorScheme == .dark ? dark : light).color, in: .rect(cornerRadius: size * 0.24))
            .accessibilityHidden(true)
    }
}
