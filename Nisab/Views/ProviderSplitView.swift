import SwiftUI

struct ProviderSplitView<List: View, Detail: View>: View {
    private let title: LocalizedStringKey
    private let listWidth: CGFloat?
    private let path: Binding<[String]>
    private let list: List
    private let detail: Detail

    init(
        title: LocalizedStringKey,
        listWidth: CGFloat?,
        path: Binding<[String]>,
        @ViewBuilder list: () -> List,
        @ViewBuilder detail: () -> Detail
    ) {
        self.title = title
        self.listWidth = listWidth
        self.path = path
        self.list = list()
        self.detail = detail()
    }

    var body: some View {
        HStack(spacing: 0) {
            NavigationStack(path: path) {
                list
                    .navigationTitle(title)
                    .toolbar(isWide ? .hidden : .automatic, for: .navigationBar)
                    .safeAreaBar(edge: .top, spacing: 0) {
                        if isWide { header }
                    }
            }
            .frame(width: listWidth)
            .transaction(value: isWide) { $0.disablesAnimations = true }
            if isWide {
                Divider()
                    .ignoresSafeArea()
                NavigationStack { detail }
            }
        }
        .demoBarAbovePanes(isShown: isWide)
    }

    private var header: some View {
        Text(title)
            .font(.headline)
            .lineLimit(1)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
    }

    private var isWide: Bool { listWidth != nil }
}
