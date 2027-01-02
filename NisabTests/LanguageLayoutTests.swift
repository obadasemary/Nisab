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

    @Test func aSessionAcrossMidnightShowsOnlyHours() {
        let evening = start.addingTimeInterval(-3 * 3_600)
        #expect(QuotaPaceSection.showsOnlyHours(from: evening, to: evening.addingTimeInterval(5 * 3_600)))
        #expect(!QuotaPaceSection.showsOnlyHours(from: evening, to: evening.addingTimeInterval(3_600)))
        #expect(!QuotaPaceSection.showsOnlyHours(from: evening, to: evening.addingTimeInterval(2 * 86_400)))
        let labels = (0...4).map { hour in
            QuotaPaceSection.hourLabel(evening.addingTimeInterval(Double(hour) * 3_600), locale: Locale(identifier: "en_US"), timeZone: .gmt)
                .replacing("\u{202F}", with: " ")
        }
        #expect(labels == ["9 PM", "10 PM", "11 PM", "12 AM", "1 AM"])
    }

    @Test func heatmapCaptionKeepsTheCountWithItsDays() {
        let heatmap = TokenHeatmap(histories: DemoData(now: start).costs, now: start)
        #expect(TokenHeatmapSection.caption(for: heatmap).withoutIsolates.contains(" · \(heatmap.activeDays)\u{A0}"))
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

    @Test func paceDatesDoNotTouchWhenTheMarksStartInsideTheChart() {
        let label = "31 dic"
        let traits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let font = UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: traits)
        let width = label.size(withAttributes: [.font: font]).width + 4
        #expect(QuotaPaceSection.labelStep(for: [label], count: 3, plotWidth: width * 3.2, typeSize: .accessibility5) == 2)
        #expect(QuotaPaceSection.labelStep(for: [label], count: 3, plotWidth: width * 4.1, typeSize: .accessibility5) == 1)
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

    @Test(arguments: ["Session", "Semaine", "Woche"])
    func percentageGoesUnderALimitNameThatWouldBreak(_ label: String) {
        let row = WindowBarView(row: WindowRow(label: label, usedPercent: 42, countdown: nil), fill: .state(.blue))
        let stacked = VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: label).font(.subheadline.weight(.medium))
                Text(verbatim: "42%").font(.subheadline.monospacedDigit())
            }
            Color.clear.frame(height: 8)
        }
        let oneLine = height(row, width: 600)
        #expect(height(row, width: 220) == height(stacked, width: 220))
        #expect(oneLine < height(stacked, width: 600))
        #expect(height(row, width: 220, size: .large) == height(row, width: 600, size: .large))
    }

    @Test func recentWindowCostGoesUnderItsDatesInLargeText() {
        let window = ProviderCostDetailModel.WindowLine(label: "Précédente", range: "20 déc. – 27 déc.", value: "$6.36")
        let stacked = VStack(alignment: .leading, spacing: 12) {
            Text("Recent windows (est.)").font(.subheadline.weight(.medium))
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(window.label).font(.subheadline)
                    Text(window.range).font(.caption)
                }
                Text(window.value).font(.subheadline)
            }
        }
        .detailCard()
        #expect(height(CostWindowsSection(windows: [window]), width: 302) == height(stacked, width: 302))
        #expect(height(CostWindowsSection(windows: [window]), width: 302, size: .large) < height(stacked, width: 302, size: .large))
    }

    @Test func heatmapScaleGoesUnderItsCaptionInLargeText() {
        let heatmap = TokenHeatmap(histories: DemoData(now: start).costs, now: start)
        let narrow = height(TokenHeatmapSection(heatmap: heatmap), width: 350)
        let line = height(Text(verbatim: "1").font(.caption), width: 350)
        let title = height(Text("Daily tokens").font(.subheadline.weight(.medium)), width: 318)
        #expect(narrow <= 32 + title + 12 + 89 + 12 + 3 * line + 8 + line + 1)
        #expect(narrow > height(TokenHeatmapSection(heatmap: heatmap), width: 1_200))
    }

    @Test func paceTextIsNotCutWhenHeightIsShort() {
        let pace = PaceText(headline: "18% en dessous du rythme", detail: "tient jusqu’à la réinitialisation", tone: .reserve)
        let host = UIHostingController(rootView: PaceLabel(pace: pace).dynamicTypeSize(.accessibility5))
        let full = host.sizeThatFits(in: CGSize(width: 270, height: CGFloat.infinity)).height
        #expect(host.sizeThatFits(in: CGSize(width: 270, height: 1)).height == full)
    }

    @Test func heatmapCaptionIsNotCutWhenHeightIsShort() {
        let heatmap = TokenHeatmap(histories: DemoData(now: start).costs, now: start)
        let host = UIHostingController(rootView: TokenHeatmapSection(heatmap: heatmap).dynamicTypeSize(.accessibility5))
        let full = host.sizeThatFits(in: CGSize(width: 350, height: CGFloat.infinity)).height
        #expect(host.sizeThatFits(in: CGSize(width: 350, height: 1)).height == full)
    }

    @Test(arguments: [
        ("$127.20，预算$150.00", "$127.20，预算\n$150.00"),
        ("$150.00のうち$127.20", "$150.00のうち\n$127.20"),
        ("$127.20 von $150.00", "$127.20 von $150.00")
    ])
    func amountsBreakBeforeTheDollarSign(_ text: String, _ expected: String) {
        #expect(AmountText.breakingBeforeAmounts(text) == expected)
    }

    @Test(arguments: [("en_DE", 0.0, 0, "0"), ("en_DE", 0.5, 1, "0.5"), ("en_US", 1_500, 1, "1,500"), ("de_DE", 1.5, 3, "1,5"), ("de_DE", 1_500, 1, "1.500")])
    func costAxisUsesTheFormatOfTheAmounts(_ identifier: String, _ value: Double, _ index: Int, _ text: String) {
        #expect(CostDailyChartSection.axisLabel(value, index: index, locale: Locale(identifier: identifier)) == text)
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
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 375, height: 100)
        window.addSubview(picker)
        window.isHidden = false
        defer { window.isHidden = true }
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
