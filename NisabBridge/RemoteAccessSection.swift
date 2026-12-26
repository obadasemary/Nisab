import NisabCore
import SwiftUI

struct RemoteAccessSection: View {
    let model: RemoteAccessModel
    let isRestarting: Bool
    @State private var isAdding = false

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.isAllowed }, set: { model.setAllowed($0) })) {
                Text("Allow remote access from your iPhone or iPad")
                Text("They can ask this Mac to sync, and nothing else.")
            }
            .toggleStyle(.switch)
            devices
            if model.removalFailed {
                Text("Couldn’t remove the device").foregroundStyle(.red)
            }
            Button("Add an iPhone or iPad…") { isAdding = true }
                .disabled(isRestarting)
                .sheet(isPresented: $isAdding) { AddDeviceSheet() }
                .onChange(of: model.removalFailed) { _, failed in
                    guard failed else { return }
                    AccessibilityNotification.Announcement(
                        String(localized: "Couldn’t remove the device", locale: DisplayLocale.current)
                    ).post()
                }
        } header: {
            Text("iPhone and iPad")
        } footer: {
            if case .loaded(let devices) = model.devices, !devices.isEmpty {
                Text(
                    """
                    These devices opened Nisab with your iCloud account. Removing one only clears it from this list. \
                    It can still read your data, and it comes back when Nisab is opened there. \
                    To stop it, sign out of iCloud or delete Nisab on that device.
                    """
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder private var devices: some View {
        switch model.devices {
        case .loading:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
        case .failed:
            LabeledContent("Couldn’t load the devices") {
                Button("Try Again") { Task { await model.loadDevices() } }
            }
        case .loaded(let devices) where devices.isEmpty:
            VStack(alignment: .leading, spacing: 2) {
                Text("No paired devices")
                Text("A device shows up after Nisab is opened on it. Older versions of Nisab have to be updated first.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .loaded(let devices):
            ForEach(devices) { device in
                RemoteDeviceRow(device: device, isRemoving: model.removingIDs.contains(device.id)) {
                    Task { await model.remove(device) }
                }
            }
        }
    }
}

private struct RemoteDeviceRow: View {
    let device: RemoteDevice
    let isRemoving: Bool
    let remove: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: DisplayText.isolated(device.name))
                Text(verbatim: DisplayText.joined(["Nisab \(device.appVersion)", device.system], .dot))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("Last opened \(lastOpened)", comment: "Mac settings: when Nisab was last opened on a device, such as 5 minutes ago or yesterday")
                    .foregroundStyle(.secondary)
                Button("Remove from List", action: remove)
                    .disabled(isRemoving)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: device.name))
    }

    private var lastOpened: String {
        let locale = DisplayLocale.current
        let style = Date.RelativeFormatStyle(presentation: .named, unitsStyle: .wide, locale: locale, calendar: locale.displayCalendar())
        return min(device.updatedAt, .now).formatted(style)
    }
}

private struct AddDeviceSheet: View {
    @Environment(\.dismiss) private var dismiss
    private static let installPage = URL(string: "https://github.com/obadasemary/Nisab#install")!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("iPhone and iPad")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 12) {
                step(1) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Install Nisab on it.")
                        Link("How to get Nisab", destination: Self.installPage)
                    }
                }
                step(2) { Text("Sign in to the same iCloud account as this Mac.") }
                step(3) { Text("Open Nisab. It finds this Mac by itself.") }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("OK") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 360)
    }

    private func step(_ number: Int, @ViewBuilder content: () -> some View) -> some View {
        GridRow {
            Text(verbatim: "\(number).").monospacedDigit().foregroundStyle(.secondary)
            content()
        }
    }
}
