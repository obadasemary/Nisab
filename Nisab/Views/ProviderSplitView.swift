import SwiftUI

struct ProviderSplitView<List: View, Detail: View>: View {
    private let listWidth: CGFloat
    private let list: List
    private let detail: Detail

    init(listWidth: CGFloat, @ViewBuilder list: () -> List, @ViewBuilder detail: () -> Detail) {
        self.listWidth = listWidth
        self.list = list()
        self.detail = detail()
    }

    var body: some View {
        HStack(spacing: 0) {
            NavigationStack {
                list.navigationBarTitleDisplayMode(.inline)
            }
            .frame(width: listWidth)
            Divider()
                .ignoresSafeArea()
            NavigationStack { detail }
        }
    }
}
