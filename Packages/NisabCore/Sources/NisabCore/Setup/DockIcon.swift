#if os(macOS)
public struct DockIcon: Equatable, Sendable {
    public var openWindows: Set<String> = []
    public var isHidden: Bool

    public init(isHidden: Bool) {
        self.isHidden = isHidden
    }

    public var isVisible: Bool { !isHidden && !openWindows.isEmpty }
}
#endif
