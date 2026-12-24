import Foundation

extension ShareSnapshot {
    public static func make(
        snapshot: UsageSnapshot?, histories: [CostHistory], now: Date, range: CostRange, locale: Locale = DisplayLocale.current
    ) -> ShareSnapshot? {
        let days = range.effective(histories: histories).days
        let overview = CostOverview(histories: histories, now: now, days: days)
        let period = range == .today ? .today : ShareRange(overview: overview, days: days)
        return make(snapshot: snapshot, histories: histories, now: now, overview: overview, range: period, locale: locale)
    }
}
