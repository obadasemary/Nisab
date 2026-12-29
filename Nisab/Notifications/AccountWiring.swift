import CloudKit

@MainActor
struct AccountWiring {
    let live: AppSession

    @discardableResult
    func connect(to center: NotificationCenter = .default) -> any NSObjectProtocol {
        center.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [live] _ in
            Task { @MainActor in await live.accountChanged() }
        }
    }
}
