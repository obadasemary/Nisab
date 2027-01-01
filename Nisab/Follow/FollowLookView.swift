import NisabCore
import SwiftUI

struct FollowLookView: View {
    @Environment(\.scenePhase) private var scenePhase
    let follow: FollowController
    private let hasIsland: Bool
    @State private var sample: FollowLookSample
    @State private var now = Date.now

    init(follow: FollowController, hasIsland: Bool = DeviceIsland.isPresent) {
        self.follow = follow
        self.hasIsland = hasIsland
        _sample = State(initialValue: FollowLookSample(following: follow.choice))
    }

    static func title(hasIsland: Bool) -> Text {
        hasIsland
            ? Text("Dynamic Island", comment: "Title of the page where the Live Activity is customised, and the row that opens it. The name of the iPhone feature")
            : Text("Lock Screen", comment: "The Lock Screen of the iPhone or iPad. Also the title of the page where the Live Activity is customised")
    }

    var body: some View {
        Form {
            preview
            Group {
                general
                if hasIsland { oneProvider }
                Section {
                    Button {
                        sample.show(.everything)
                        follow.change(follow.settings.withDefaultLook)
                    } label: {
                        Text("Reset to defaults", comment: "Button: undoes every choice on the page where the Live Activity is customised")
                    }
                    .themeLink()
                    .disabled(follow.settings.hasDefaultLook)
                    .accessibilityIdentifier("resetLook")
                }
            }
            .themeRows()
        }
        .themeScreen()
        .navigationTitle(Self.title(hasIsland: hasIsland))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: scenePhase) {
            if scenePhase == .active { now = .now }
        }
    }

    @ViewBuilder
    private var preview: some View {
        Section {
            FollowLookPreview(
                preview: FollowPreview(state: FollowPreview.state(follow.choice, count: sample.count, isOld: sample.isOld, settings: follow.settings, now: now)),
                hasIsland: hasIsland
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(.compact)
        Section {
            Picker(selection: Binding { sample.count } set: { sample.choose($0) }) {
                ForEach(1...FollowChoice.maximum, id: \.self) { Text($0, format: .number) }
            } label: {
                Text("Providers in the preview", comment: "Setting: how many providers the preview of the Live Activity shows. Followed by a number from 1 to 5")
            }
            .accessibilityIdentifier("previewCount")
            .themeRows()
        } footer: {
            Text(
                "Sample numbers. The first provider you follow gets the main place.",
                comment: "Under the preview of the Live Activity. Its numbers are made up"
            ).themeNote()
        }
    }

    private var general: some View {
        Section {
            Picker(selection: binding(\.look.shows, .everything)) {
                Text("5-hour and weekly", comment: "Choice for the limits the Live Activity shows").tag(FollowLook.Shows.both)
                Text("5-hour only", comment: "Choice for the limits the Live Activity shows").tag(FollowLook.Shows.session)
                Text("Weekly only", comment: "Choice for the limits the Live Activity shows").tag(FollowLook.Shows.week)
            } label: {
                Text("Limits")
            }
            .modifier(WholeChoices())
            .accessibilityIdentifier("lookShows")
            if hasIsland {
                Picker(selection: binding(\.look.compact, .everything)) {
                    Text("Numbers", comment: "Choice for the small view of the Dynamic Island").tag(FollowLook.Compact.numbers)
                    Text("Rings", comment: "Choice for the small view of the Dynamic Island: circles that fill up").tag(FollowLook.Compact.rings)
                } label: {
                    Text("Small view", comment: "Setting: how the small view of the Dynamic Island shows the usage. Followed by Numbers or Rings")
                }
                .modifier(WholeChoices())
                .accessibilityIdentifier("lookCompact")
            }
            Picker(selection: binding(\.look.layout, .rows)) {
                Text("Automatic", comment: "Choice for the layout of the Live Activity").tag(FollowLook.Layout.automatic)
                Text("Columns", comment: "Choice for the layout of the Live Activity: numbers below each other, without bars").tag(FollowLook.Layout.columns)
            } label: {
                Text("Layout", comment: "Setting: how the large view of the Live Activity is arranged. Followed by Automatic or Columns")
            }
            .modifier(WholeChoices())
            .accessibilityIdentifier("lookLayout")
        } footer: {
            Text(
                "A used-up limit is always shown, and a provider with one limit shows that one. Automatic uses bars for up to 3 providers and columns for more.",
                comment: "Under the settings Limits and Layout of the Live Activity"
            ).themeNote()
        }
    }

    private var oneProvider: some View {
        Section {
            Picker(selection: binding(\.look.besideOne, .oneProvider)) {
                Text("Reset timer", comment: "Choice for the small view of the Live Activity: the time left until the reset").tag(FollowLook.BesideOne.resetTimer)
                nothing.tag(FollowLook.BesideOne.nothing)
            } label: {
                Text("Beside the usage", comment: "Setting: what the small view shows on its other side. Followed by Reset timer or Nothing")
            }
            .modifier(WholeChoices())
            .accessibilityIdentifier("lookBesideOne")
            Picker(selection: binding(\.oldReadingShows, .oldReading)) {
                Group {
                    if follow.settings.look.besideOne == .nothing {
                        nothing
                    } else {
                        Text("Reset timer", comment: "Choice for the small view of the Live Activity: the time left until the reset")
                    }
                }
                .tag(OldReadingShows.resetTimer)
                Text("Time of the reading", comment: "Choice for the small view of the Live Activity").tag(OldReadingShows.readingTime)
            } label: {
                Text(
                    "When the reading is old, the small view shows",
                    comment: "Setting: what the Dynamic Island shows. Followed by Reset timer or Time of the reading"
                )
            }
            .modifier(WholeChoices())
            .accessibilityIdentifier("followOldReading")
        } header: {
            Text("With one provider", comment: "Heading above settings that only matter while a single provider is followed")
                .textCase(nil)
        }
    }

    private var nothing: Text {
        Text("Nothing", comment: "Choice for the small view of the Live Activity: that side stays empty")
    }

    private func binding<Value>(_ value: WritableKeyPath<FollowSettings, Value>, _ subject: FollowLookSample.Subject) -> Binding<Value> {
        Binding {
            follow.settings[keyPath: value]
        } set: {
            var changed = follow.settings
            changed[keyPath: value] = $0
            sample.show(subject)
            follow.change(changed)
        }
    }
}

private struct WholeChoices: ViewModifier {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            content.pickerStyle(.inline)
        } else {
            content
        }
    }
}

struct FollowLookSample: Equatable {
    enum Subject { case everything, rows, oneProvider, oldReading }

    private static let mostBars = 3

    private(set) var count: Int
    private(set) var isOld = false

    init(following choice: FollowChoice) {
        count = max(choice.providers.count, 1)
    }

    mutating func choose(_ count: Int) {
        self.count = count
        isOld = false
    }

    mutating func show(_ subject: Subject) {
        isOld = subject == .oldReading
        switch subject {
        case .everything: break
        case .rows: count = min(count, Self.mostBars)
        case .oneProvider, .oldReading: count = 1
        }
    }
}

private struct FollowLookPreview: View {
    private enum Large { case expanded, lockScreen }

    @Environment(\.locale) private var locale
    let preview: FollowPreview
    let hasIsland: Bool
    @State private var large = Large.expanded

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 12) {
                if hasIsland {
                    preview.island()
                        .overlay { Capsule().strokeBorder(.gray.opacity(0.35)) }
                }
                if hasIsland, large == .expanded {
                    preview.expanded
                        .overlay { RoundedRectangle(cornerRadius: FollowPreview.corner).strokeBorder(.gray.opacity(0.35)) }
                } else {
                    preview.lockScreen
                        .lockScreenCard()
                }
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Preview", comment: "Read by VoiceOver: the sample of the Live Activity"))
            .accessibilityValue(FollowModel(preview.state, isStale: false, locale: locale).spoken)
            .accessibilityIdentifier("lookPreview")
            if hasIsland {
                Picker(selection: $large) {
                    Text("Expanded", comment: "Choice for the preview: the large view of the Dynamic Island").tag(Large.expanded)
                    Text("Lock Screen", comment: "The Lock Screen of the iPhone or iPad. Also the title of the page where the Live Activity is customised")
                        .tag(Large.lockScreen)
                } label: {
                    Text("Preview", comment: "Read by VoiceOver: the sample of the Live Activity")
                }
                .pickerStyle(.segmented)
                .themeSegments()
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .accessibilityIdentifier("previewPlace")
            }
        }
        .frame(maxWidth: .infinity)
    }
}
