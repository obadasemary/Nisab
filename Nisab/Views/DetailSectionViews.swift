import NisabCore
import SwiftUI

extension View {
    func detailCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct DetailHeaderSection: View {
    let header: ProviderDetailModel.Header

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(header.title).font(.title2.weight(.semibold))
                Spacer()
                if let plan = header.plan {
                    Text(plan)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if let email = header.accountEmail {
                Text(email)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if let updated = header.updated {
                Text(updated)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DetailWindowsSection: View {
    let windows: [ProviderDetailModel.WindowDetail]
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                VStack(alignment: .leading, spacing: 8) {
                    WindowBarView(row: window.row, accent: accent)
                    if let pace = window.pace {
                        PaceLabel(pace: pace)
                    }
                }
            }
        }
        .detailCard()
    }
}

struct DetailRenewalSection: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "calendar")
            .font(.subheadline)
            .detailCard()
    }
}

struct DetailCreditsSection: View {
    let credits: [CreditsCardLine]
    let providerName: String
    let now: Date
    @State private var draft: Draft?

    private struct Draft: Identifiable {
        let id = UUID()
        let event: ResetCreditCalendarEvent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Credits")
                .font(.subheadline.weight(.medium))
            ForEach(Array(credits.enumerated()), id: \.offset) { _, credit in
                VStack(alignment: .leading, spacing: 2) {
                    Text(credit.label)
                        .font(.subheadline.weight(.medium))
                    Text(credit.value)
                        .font(.subheadline)
                    if let secondary = credit.secondary {
                        Text(secondary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if ResetCreditCalendarEvent(line: credit, providerName: providerName, now: now) != nil {
                        Button {
                            if let event = ResetCreditCalendarEvent(line: credit, providerName: providerName, now: Date()) {
                                draft = Draft(event: event)
                            }
                        } label: {
                            Label("Add to Calendar", systemImage: "calendar.badge.plus")
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.tint)
                        .accessibilityHint("Create a reminder before this reset credit expires")
                    }
                }
            }
        }
        .detailCard()
        .sheet(item: $draft) { draft in
            ResetCreditEventEditor(event: draft.event)
                .ignoresSafeArea()
        }
    }
}
