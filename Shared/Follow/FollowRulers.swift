import SwiftUI
import UIKit

struct FollowRuler {
    struct Mark: Identifiable {
        let id: String
        let row: FollowRowModel
        let width: CGFloat
        let hasSymbol: Bool
    }

    private static let nearlyWidest = 0.95

    private let all: [Mark]
    let widest: [Mark]

    init(_ rows: [FollowRowModel], font: UIFont, hasSymbol: (FollowRowModel) -> Bool = { _ in false }, text: (FollowRowModel) -> String?) {
        var known: [String: CGFloat] = [:]
        all = rows.compactMap { row in
            text(row).map { text in
                let width = known[text] ?? NSAttributedString(string: text, attributes: [.font: font]).size().width
                known[text] = width
                return Mark(id: row.id, row: row, width: width, hasSymbol: hasSymbol(row))
            }
        }
        let marked = Self.widest(all.filter(\.hasSymbol)), plain = Self.widest(all.filter { !$0.hasSymbol })
        let limit = marked.map(\.width).max() ?? 0
        widest = marked + plain.filter { $0.width > limit }
    }

    var isEmpty: Bool { all.isEmpty }

    func others(than row: FollowRowModel?) -> [Mark] {
        guard let own = all.first(where: { $0.id == row?.id }) else { return widest }
        return widest.filter { $0.width != own.width || $0.hasSymbol != own.hasSymbol }
    }

    private static func widest(_ marks: [Mark]) -> [Mark] {
        let limit = (marks.map(\.width).max() ?? 0) * nearlyWidest
        var widths: Set<CGFloat> = []
        return marks.filter { $0.width >= limit && widths.insert($0.width).inserted }
    }
}

struct FollowRulers {
    private static let title = UIFont.systemFont(ofSize: 13, weight: .semibold)
    private static let digits = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)

    let titles: FollowRuler
    let labels: [String]
    let percents: FollowRuler
    let times: FollowRuler
    let weekTimes: FollowRuler

    init(_ rows: [FollowRowModel], locale: Locale) {
        titles = FollowRuler(rows, font: Self.title, text: \.title)
        labels = Set(rows.flatMap { [$0.label, $0.week == nil ? nil : .week] }.compactMap { $0?.text(locale) }).sorted()
        percents = Self.percents(rows)
        times = Self.times(rows, isWeek: false, locale: locale)
        weekTimes = Self.times(rows, isWeek: true, locale: locale)
    }

    static func percents(_ rows: [FollowRowModel]) -> FollowRuler {
        FollowRuler(rows, font: digits, hasSymbol: { $0.mark == .old }, text: { $0.percent ?? "" })
    }

    static func weekPercents(_ rows: [FollowRowModel]) -> FollowRuler {
        FollowRuler(rows, font: digits, text: { $0.week?.percent })
    }

    static func times(_ rows: [FollowRowModel], isWeek: Bool, locale: Locale) -> FollowRuler {
        FollowRuler(rows, font: digits, hasSymbol: { FollowLimitTime.isWaiting($0, isWeek: isWeek) }, text: { row in
            row.time(isWeek: isWeek).map { FollowRowView.widestText($0, locale: locale) }
        })
    }
}
