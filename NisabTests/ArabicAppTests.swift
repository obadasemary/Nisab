import Foundation
import NisabCore
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Nisab

extension String {
    var withoutIsolates: String {
        String(unicodeScalars.filter { !["\u{200F}", "\u{2068}", "\u{2069}"].contains($0) }.map(Character.init))
    }
}

@MainActor
@Suite(.enabled(if: Bundle.main.preferredLocalizations.first == "ar"))
struct ArabicAppTests {
    private let now = Date(timeIntervalSince1970: 1_794_859_200)

    private func subtitle(days: Int) -> String {
        let calendar = CostCalendar(timeZone: .gmt)
        let rows = calendar.dayKeys(endingAt: "2026-11-16", count: 120).map { CostDay(date: $0, totalTokens: 10, totalCost: 1) }
        let history = CostHistory(cost: ProviderCost(provider: "claude", daily: rows), capturedAt: now, timeZone: .gmt)
        let overview = CostOverview(histories: [history], now: now, days: days, timeZone: .gmt)
        return CostTabModel(overview: overview, staleMessage: nil, errorMessage: nil).subtitle.withoutIsolates
    }

    @Test(arguments: [(1, "اليوم"), (2, "يومان"), (3, "3 أيام"), (11, "11 يومًا"), (100, "100 يوم")])
    func costSubtitle(_ days: Int, _ period: String) {
        #expect(subtitle(days: days) == "تقدير حسب أسعار API · \(period)")
    }

    @Test func budgetSentence() {
        let spend = MonthlySpend(
            monthKey: "2026-11", spent: 1_234.5, dataThroughDay: "2026-11-20", dayOfMonth: 20, daysInMonth: 30, projected: 1_851.75, isEmpty: false
        )
        let model = BudgetSectionModel(spend: spend, budget: 2_000)
        #expect(model.headline.withoutIsolates == "$1,234.50 من $2,000.00")
        #expect(model.detail.withoutIsolates == "استُخدم 62% · المتوقع بنهاية الشهر $1,851.75 · البيانات حتى 20 نوفمبر")
        #expect(model.accessibilityLabel.withoutIsolates.hasPrefix("الميزانية الشهرية، $1,234.50"))
    }

    @Test func staleBanner() throws {
        let container = try ModelContainer(
            for: CachedSnapshot.self, CachedHeartbeat.self, CachedProviderReading.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let snapshot = try UsageSnapshot(generatedAt: now, cliVersion: "0.14.0", macName: "Studio", usageJSON: Data("[]".utf8))
        container.mainContext.insert(CachedSnapshot(snapshot))
        try container.mainContext.save()
        let repository = SnapshotRepository(store: FakeCloudStore(), context: container.mainContext) { now.addingTimeInterval(3 * 86_400) }

        let message = try #require(repository.staleMessage).withoutIsolates

        #expect(message.hasPrefix("آخر بيانات من جهاز Mac في "))
        #expect(message.contains("نوفمبر الساعة "))
    }

    @Test func deletionTexts() {
        #expect(CloudDeletionSection.message(for: .idle) == nil)
        #expect(CloudDeletionSection.message(for: .deleted) == "حُذفت بيانات Nisab من iCloud، ومُسحت النسخة الموجودة على هذا الجهاز.")
        #expect(CloudDeletionSection.message(for: .failed(.notStarted))?.hasPrefix("لم يُحذف أي شيء.") == true)
        #expect(CloudDeletionSection.message(for: .failed(.unfinished))?.hasPrefix("لم يكتمل الحذف.") == true)
        #expect(CloudDeletionSection.message(for: .failed(.recordsLeft))?.hasPrefix("ما زالت بعض البيانات في iCloud.") == true)
    }

    @Test func syncNowTexts() throws {
        func message(_ status: RemoteRepository.Status) throws -> String {
            try #require(SyncNowModel(availability: .on, status: status, isSample: false).message)
        }
        let syncing = try message(.syncing(macName: "Studio (2)"))
        #expect(syncing.contains("\u{2068}Studio (2)\u{2069}"))
        #expect(syncing.withoutIsolates == "جارٍ المزامنة على Studio (2)…")
        #expect(try message(.asking) == "جارٍ طلب المزامنة من جهاز Mac…")
        #expect(try message(.noAnswer) == "لم يستجب جهاز Mac. قد يكون في وضع السكون أو غير متصل بالإنترنت. سيزامن من جديد عند عودته.")
        #expect(try message(.slow) == "ما زال جهاز Mac يعمل على المزامنة. ستظهر الأرقام الجديدة هنا.")
        #expect(SyncNowModel.settingsValue(.on, isSample: false) == "مفعّلة")
        #expect(SyncNowModel.settingsValue(.off, isSample: false) == "متوقفة على جهاز Mac")
        #expect(SyncNowModel.settingsValue(.needsUpdate, isSample: false) == "حدّث Nisab Bridge")
    }

    @Test func alertHistoryRow() {
        let event = AlertEvent(
            key: "claude.session", firedAt: now, provider: "claude", kind: .sessionThreshold, threshold: 80,
            title: "Claude session", body: "80% used — resets in 1h 20m", windowResetsAt: nil
        )
        let row = AlertRowModel(event, providers: [], timeZone: .gmt)
        #expect(row.title.withoutIsolates == "حد جلسة Claude")
        #expect(row.body.withoutIsolates == "استُخدم 80%، ويتجدد الحد بعد ساعة و20 دقيقة")
    }

    @Test(arguments: [(1, "خلال آخر يوم"), (2, "خلال آخر يومين"), (30, "خلال آخر 30 يومًا")])
    func dailySpendKeepsTheAmount(_ days: Int, _ period: String) {
        let amount = "$5.00"
        let text = String(localized: "Daily spend over the last \(days) days, \(amount) in total", locale: DisplayLocale.current)
        #expect(text.withoutIsolates == "التكلفة اليومية \(period)، والإجمالي $5.00")
    }

    @Test func widgetReadingLabelStartsWithTheProvider() {
        let formatted = WidgetReadingDate.formatted(now, relativeTo: now)
        let label = String(localized: LocalizedStringResource("\("Claude"), last reading \(formatted)", table: "Shared", locale: DisplayLocale.current))
        #expect(label.withoutIsolates == "Claude، آخر قراءة \(formatted)")
    }

    @Test func unknownAlertKeepsItsTextTogether() {
        let event = AlertEvent(
            key: "claude.session", firedAt: now, provider: "claude", kind: .sessionThreshold, threshold: 80,
            title: "Claude (beta)", body: "New alert (v2)", windowResetsAt: nil
        )
        let row = AlertRowModel(event, providers: [], timeZone: .gmt)
        #expect(row.title == "\u{2068}Claude (beta)\u{2069}")
        #expect(row.body == "\u{2068}New alert (v2)\u{2069}")
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func shareImageIsRightToLeft(colorScheme: ColorScheme) throws {
        let image = try #require(ShareImage.render(try ShareImageFixture.stressSnapshot(), colorScheme: colorScheme)?.cgImage)
        #expect(image.width == 1200)
        #expect(image.height == 630)
        #expect(try ShareImageFixture.brandMarkPixelCount(image, in: ShareImageFixture.headerRight) > 200)
        #expect(try ShareImageFixture.brandMarkPixelCount(image, in: ShareImageFixture.headerLeft) == 0)
    }

    @Test func shareImageMarksSampleData() throws {
        let image = try #require(ShareImage.render(try ShareImageFixture.stressSnapshot(), colorScheme: .light, isSample: true)?.cgImage)
        #expect(try ShareImageFixture.sampleMarkPixelCount(image, in: ShareImageFixture.headerLeft) > 3_000)
        #expect(ShareCardView.sampleMark(locale: DisplayLocale.current) == "بيانات تجريبية")
    }

    @Test func aboutTexts() {
        #expect(String(localized: "Privacy Policy", locale: DisplayLocale.current) == "سياسة الخصوصية")
        #expect(String(localized: "Support", locale: DisplayLocale.current) == "الدعم")
        let notice = String(localized: "Nisab is not affiliated with OpenAI, Anthropic or Cursor.", locale: DisplayLocale.current)
        #expect(notice == "تطبيق Nisab مستقل، ولا يتبع OpenAI أو Anthropic أو Cursor.")
    }

    @Test func stressShareImageKeepsFourRowsMoreLineAndFooter() throws {
        let image = try #require(ShareImage.render(try ShareImageFixture.stressSnapshot(), colorScheme: .light)?.cgImage)
        let fourthRow = CGRect(x: 628, y: 482, width: 520, height: 24)
        let moreLine = CGRect(x: 998, y: 518, width: 150, height: 22)
        let besideMoreLine = CGRect(x: 628, y: 512, width: 391, height: 34)
        let belowMoreLine = CGRect(x: 628, y: 546, width: 520, height: 24)
        let footerRight = CGRect(x: 808, y: 576, width: 340, height: 24)
        let footerLeft = CGRect(x: 50, y: 576, width: 230, height: 24)
        #expect(try ShareImageFixture.markedPixelCount(image, in: fourthRow) > 200)
        #expect(try ShareImageFixture.markedPixelCount(image, in: moreLine) > 40)
        #expect(try ShareImageFixture.markedPixelCount(image, in: besideMoreLine) == 0)
        #expect(try ShareImageFixture.markedPixelCount(image, in: belowMoreLine) == 0)
        #expect(try ShareImageFixture.markedPixelCount(image, in: footerRight) > 100)
        #expect(try ShareImageFixture.markedPixelCount(image, in: footerLeft) > 100)
    }

    @Test func shareImageKeepsTheLogoBarsInOrder() throws {
        let image = try #require(ShareImage.render(try ShareImageFixture.stressSnapshot(), colorScheme: .light)?.cgImage)
        let bars = [1119, 1130, 1141].map { CGRect(x: $0, y: 30, width: 7, height: 40) }
        let heights = try bars.map { try ShareImageFixture.brandMarkPixelCount(image, in: $0) }
        #expect(heights[0] > 0)
        #expect(heights == heights.sorted())
        #expect(Set(heights).count == 3)
    }

    @Test func weeklyPaceDatesAreShort() {
        let locale = DisplayLocale.current
        let start = Date(timeIntervalSince1970: 1_798_243_200)
        #expect(QuotaPaceSection.shortDate(start, timeZone: .gmt) == "26/12")
        #expect(QuotaPaceSection.usesShortDates(from: start, to: start.addingTimeInterval(7 * 86_400), locale: locale))
        #expect(!QuotaPaceSection.usesShortDates(from: start, to: start.addingTimeInterval(5 * 3_600), locale: locale))
    }

    @Test(arguments: [(0.0, 0, "0"), (0.05, 1, "0.05"), (0.1, 2, "0.10"), (0.15000000000000002, 3, "0.15"), (1, 2, "1.0"), (2, 2, "2"), (3_000_000, 3, "3,000,000")])
    func costAxisLabels(_ value: Double, _ index: Int, _ text: String) {
        #expect(CostDailyChartSection.axisLabel(value, index: index, locale: DisplayLocale.current) == text)
    }
}
