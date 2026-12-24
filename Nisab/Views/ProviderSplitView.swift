import SwiftUI

struct ProviderSplitView<List: View, Detail: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let list: List
    private let detail: Detail

    init(@ViewBuilder list: () -> List, @ViewBuilder detail: () -> Detail) {
        self.list = list()
        self.detail = detail()
    }

    var body: some View {
        HStack(spacing: 0) {
            NavigationStack {
                list.navigationBarTitleDisplayMode(.inline)
            }
            .frame(width: dynamicTypeSize.isAccessibilitySize ? 380 : 340)
            Divider()
                .ignoresSafeArea()
            NavigationStack { detail }
        }
    }
}
