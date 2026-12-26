import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@MainActor
struct LanguageLayoutTests {
    private let start = Date(timeIntervalSince1970: 1_798_243_200)

    private func height(_ view: some View, width: CGFloat, size: DynamicTypeSize = .accessibility5) -> CGFloat {
        UIHostingController(rootView: view.dynamicTypeSize(size)).sizeThatFits(in: CGSize(width: width, height: .infinity)).height
    }

    @Test(arguments: [("en_US", "Dec 26"), ("fr_FR", "26 déc."), ("pt_BR", "26 de dez."), ("ja_JP", "12月26日"), ("zh_Hans_CN", "12月26日")])
    func weeklyPaceDates(_ identifier: String, _ label: String) {
        #expect(QuotaPaceSection.dateLabel(start, locale: Locale(identifier: identifier), timeZone: .gmt) == label)
    }

    @Test func paceChartShowsDatesOnlyForLongWindows() {
        #expect(QuotaPaceSection.showsDates(from: start, to: start.addingTimeInterval(7 * 86_400)))
        #expect(!QuotaPaceSection.showsDates(from: start, to: start.addingTimeInterval(5 * 3_600)))
    }

    @Test func paceChartDropsALabelWithNoRoomLeft() {
        let end = start.addingTimeInterval(5 * 3_600)
        func hasRoom(minutesLeft: Double, plotWidth: CGFloat) -> Bool {
            QuotaPaceSection.hasRoom(for: "2 PM", at: end.addingTimeInterval(-60 * minutesLeft), from: start, to: end, plotWidth: plotWidth, typeSize: .large)
        }
        #expect(hasRoom(minutesLeft: 60, plotWidth: 306))
        #expect(!hasRoom(minutesLeft: 10, plotWidth: 306))
        #expect(hasRoom(minutesLeft: 25, plotWidth: 700))
        #expect(!hasRoom(minutesLeft: 25, plotWidth: 200))
        #expect(QuotaPaceSection.labelStep(for: ["2 PM"], count: 5, plotWidth: 306, typeSize: .large) == 1)
        #expect(QuotaPaceSection.labelStep(for: ["2 PM"], count: 5, plotWidth: 306, typeSize: .accessibility5) > 1)
        let widest = QuotaPaceSection.labelStep(for: ["10 AM"], count: 6, plotWidth: 255, typeSize: .accessibility4)
        #expect(QuotaPaceSection.labelStep(for: ["9 AM", "10 AM", "1 PM"], count: 6, plotWidth: 255, typeSize: .accessibility4) == widest)
    }

    @Test func planGoesUnderTheProviderNameInLargeText() {
        let row = ProviderTitleRow(title: "Claude", plan: "Abonnement fictif", titleFont: .headline, planFont: .caption)
        let stacked = VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: "Claude").font(.headline)
            Text(verbatim: "Abonnement fictif").font(.caption)
        }
        #expect(height(row, width: 330) == height(stacked, width: 330))
        #expect(height(row, width: 330, size: .large) < height(stacked, width: 330, size: .large))
    }

    @Test func alertTimeGoesUnderTheTextInLargeText() {
        let event = AlertEvent(
            key: "claude", firedAt: start, provider: "claude", kind: .sessionThreshold, threshold: 80,
            title: "Claude : limite de session", body: "80% utilisé. Réinitialisation dans 1 h 59 min", windowResetsAt: nil
        )
        let model = AlertRowModel(event, providers: [], timeZone: .gmt)
        let stacked = VStack(alignment: .leading, spacing: 2) {
            Text(model.title).font(.headline)
            Text(model.body).font(.subheadline)
            Text(model.time).font(.caption)
        }
        #expect(height(AlertHistoryRow(model: model), width: 322) == height(stacked, width: 300))
        let row = UIHostingController(rootView: AlertHistoryRow(model: model).dynamicTypeSize(.accessibility5))
        #expect(row.sizeThatFits(in: CGSize(width: 900, height: 1_000)).width == 900)
    }

    @Test func costTotalsUseOneColumnInLargeText() {
        let stat = ProviderCostDetailModel.Stat(label: "30 jours", value: "$26.64", detail: nil)
        let one = CostStatsSection(stats: [stat], notes: [])
        let two = CostStatsSection(stats: [stat, stat], notes: [])
        #expect(height(two, width: 343) > height(one, width: 343))
        #expect(height(two, width: 343, size: .large) == height(one, width: 343, size: .large))
    }

    @Test func controlGoesUnderItsLabelInLargeText() {
        let title: LocalizedStringKey = "Sıfırlamadan 1 g önce"
        let row = StackedControlRow(title) { Stepper($0, value: .constant(1), in: 1...5) }
        #expect(height(row, width: 330) == height(Text(title), width: 330) + 8 + height(Stepper(title, value: .constant(1), in: 1...5).labelsHidden(), width: 330))
        #expect(height(row, width: 330, size: .large) == height(Stepper(title, value: .constant(1), in: 1...5), width: 330, size: .large))
    }

    @Test func bannerTextUsesTheFullWidthInLargeText() {
        let message = "Mac’inizle eşzamanlamak için Ayarlar’da iCloud’a giriş yapın"
        let text = height(Text(message).font(.subheadline), width: 346)
        let icon = height(Image(systemName: "exclamationmark.triangle.fill").font(.subheadline), width: 346)
        #expect(abs(height(StaleBanner(message: message), width: 370) - (text + icon + 8 + 24)) < 1)
    }

    @Test(arguments: ["en", "fr", "es", "tr", "de", "pt-BR", "ja", "zh-Hans", "ar"])
    func costRangesFitTheirSegments(_ language: String) throws {
        let locale = Locale(identifier: language)
        let picker = UISegmentedControl(items: CostRange.allCases.map { $0.label(locale: locale) })
        picker.frame = CGRect(x: 0, y: 0, width: 343, height: 32)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 100))
        window.addSubview(picker)
        window.isHidden = false
        window.layoutIfNeeded()

        let labels = labels(in: picker)
        #expect(!labels.isEmpty)
        for label in labels {
            #expect(label.bounds.width + 0.5 >= label.intrinsicContentSize.width, "\(label.text ?? "")")
        }
    }

    @Test(arguments: ["en", "fr", "es", "tr", "de", "pt-BR", "ja", "zh-Hans", "ar"], ["Session", "Weekly", "Total"])
    func limitNamesFitAWidgetColumn(_ language: String, _ name: String) {
        let column = 103.0
        let percent = width(Text(verbatim: "100%").monospacedDigit())
        #expect(width(Text(WindowLabel.text(name, locale: Locale(identifier: language)))) + percent + 4 <= column)
    }

    private func width(_ view: some View) -> CGFloat {
        UIHostingController(rootView: view.font(.caption).dynamicTypeSize(.large)).sizeThatFits(in: CGSize(width: 1_000, height: 100)).width
    }

    private func labels(in view: UIView) -> [UILabel] {
        view.subviews.flatMap { labels(in: $0) + [$0 as? UILabel].compactMap(\.self) }
    }
}
