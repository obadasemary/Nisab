import SwiftUI

struct ProviderSplitView<List: View, Detail: View>: View {
    private let listWidth: CGFloat?
    private let path: Binding<[String]>
    private let list: List
    private let detail: Detail

    init(listWidth: CGFloat?, path: Binding<[String]>, @ViewBuilder list: () -> List, @ViewBuilder detail: () -> Detail) {
        self.listWidth = listWidth
        self.path = path
        self.list = list()
        self.detail = detail()
    }

    var body: some View {
        HStack(spacing: 0) {
            NavigationStack(path: path) {
                list.navigationBarTitleDisplayMode(isWide ? .inline : .automatic)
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

    private var isWide: Bool { listWidth != nil }
}
