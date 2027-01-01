import NisabCore
import SwiftUI

struct AlertThresholdsSection: View {
    @Environment(AlertsRepository.self) private var alerts

    let providers: [String]

    var body: some View {
        let settings = alerts.settings
        Section {
            StackedControlRow("Pace deficit") { Toggle($0, isOn: binding(\.weeklyDeficitEnabled)).themeToggle() }
            StackedControlRow("\(settings.weeklyDeficitPoints) points ahead of pace") {
                Stepper($0, value: binding(\.weeklyDeficitPoints), in: AlertSettings.deficitRange).themeStepper()
            }
            .disabled(!settings.weeklyDeficitEnabled)
            StackedControlRow("Runs out before reset") { Toggle($0, isOn: binding(\.runsOutEnabled)).themeToggle() }
            StackedControlRow("\(AlertText.leadTime(hours: settings.runsOutLeadHours)) before the reset") {
                Stepper($0, value: binding(\.runsOutLeadHours), in: AlertSettings.runsOutLeadRange, step: AlertSettings.runsOutLeadStep).themeStepper()
            }
            .disabled(!settings.runsOutEnabled)
        } header: {
            Text(String(localized: "alerts.section.weekly", defaultValue: "Weekly", locale: DisplayLocale.current, comment: "Heading above the weekly limit alerts"))
        } footer: {
            if !alerts.canEdit {
                Text("Loading your thresholds from iCloud…").themeNote()
            }
        }
        .disabled(!alerts.canEdit)
        Section(String(localized: "alerts.section.session", defaultValue: "Session", locale: DisplayLocale.current, comment: "Heading above the session limit alerts")) {
            ForEach(AlertSettings.sessionThresholdChoices, id: \.self) { value in
                Toggle("\(DisplayText.percent(String(value))) used", isOn: thresholdBinding(value)).themeToggle()
            }
            Toggle("Session reset notice", isOn: binding(\.sessionResetEnabled)).themeToggle()
        }
        .disabled(!alerts.canEdit)
        quietHoursSection
        Section {
            ForEach(providers, id: \.self) { provider in
                Toggle(ProviderCardModel.title(for: provider), isOn: providerBinding(provider)).themeToggle()
            }
        } header: {
            Text("Providers")
        } footer: {
            Text("Your Mac checks these every 5 minutes and alerts only while it is awake.").themeNote()
        }
        .disabled(!alerts.canEdit)
    }

    private var quietHoursSection: some View {
        let settings = alerts.settings
        let isOff = !settings.quietHoursEnabled || !alerts.canEdit
        return Section {
            Toggle("Quiet hours", isOn: quietEnabledBinding).themeToggle()
            DatePicker(selection: quietTimeBinding(\.quietStartMinute), displayedComponents: .hourAndMinute) {
                Text("From", comment: "The time quiet hours start")
            }
            .disabled(isOff)
            DatePicker(selection: quietTimeBinding(\.quietEndMinute), displayedComponents: .hourAndMinute) {
                Text("Until", comment: "The time quiet hours end")
            }
            .disabled(isOff)
        } header: {
            Text("Quiet hours")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Alerts wait until quiet hours end. A session reset notice that would arrive during quiet hours is not sent.").themeNote()
                if settings.quietHoursEnabled, let note = AlertText.quietZoneNote(storedZone: settings.quietTimeZone, current: .current) {
                    Text(note).themeNote()
                }
            }
        }
        .disabled(!alerts.canEdit)
    }

    private var quietEnabledBinding: Binding<Bool> {
        Binding(
            get: { alerts.settings.quietHoursEnabled },
            set: { isOn in
                alerts.update {
                    $0.quietHoursEnabled = isOn
                    $0.quietTimeZone = TimeZone.current.identifier
                }
            }
        )
    }

    private func quietTimeBinding(_ keyPath: WritableKeyPath<AlertSettings, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minute = alerts.settings[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                alerts.update {
                    $0[keyPath: keyPath] = minute
                    $0.quietTimeZone = TimeZone.current.identifier
                }
            }
        )
    }

    private func binding<Value: Sendable>(_ keyPath: WritableKeyPath<AlertSettings, Value>) -> Binding<Value> {
        Binding(
            get: { alerts.settings[keyPath: keyPath] },
            set: { newValue in alerts.update { $0[keyPath: keyPath] = newValue } }
        )
    }

    private func thresholdBinding(_ value: Int) -> Binding<Bool> {
        Binding(
            get: { alerts.settings.sessionThresholds.contains(value) },
            set: { isOn in
                alerts.update { settings in
                    settings.sessionThresholds.removeAll { $0 == value }
                    if isOn { settings.sessionThresholds.append(value) }
                }
            }
        )
    }

    private func providerBinding(_ provider: String) -> Binding<Bool> {
        Binding(
            get: { alerts.settings.isEnabled(provider: provider) },
            set: { isOn in
                alerts.update { settings in
                    settings.disabledProviders.removeAll { $0 == provider }
                    if !isOn { settings.disabledProviders.append(provider) }
                }
            }
        )
    }
}

struct StackedControlRow<Control: View>: View {
    let title: LocalizedStringKey
    let control: Control
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: LocalizedStringKey, @ViewBuilder control: (LocalizedStringKey) -> Control) {
        self.title = title
        self.control = control(title)
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).accessibilityHidden(true)
                control.labelsHidden()
            }
        } else {
            control
        }
    }
}
