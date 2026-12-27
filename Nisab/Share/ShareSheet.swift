import UIKit

@MainActor
enum ShareSheet {
    static func close() {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .compactMap(\.rootViewController)
            .forEach(close)
    }

    private static func close(over controller: UIViewController) {
        guard let presented = controller.presentedViewController else { return }
        if presented is UIActivityViewController {
            presented.popoverPresentationController?.delegate = nil
            controller.dismiss(animated: false)
        } else {
            close(over: presented)
        }
    }
}
