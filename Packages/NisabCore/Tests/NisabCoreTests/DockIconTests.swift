#if os(macOS)
import NisabCore
import Testing

@Suite struct DockIconTests {
    @Test func showsWhileAnyWindowIsOpen() {
        var icon = DockIcon(isHidden: false)
        #expect(!icon.isVisible)
        icon.openWindows = ["status", "update"]
        #expect(icon.isVisible)
        icon.openWindows = ["status"]
        #expect(icon.isVisible)
        icon.openWindows = []
        #expect(!icon.isVisible)
    }

    @Test func staysHiddenWhenAskedAndComesBackAtOnce() {
        var icon = DockIcon(isHidden: true)
        icon.openWindows = ["status"]
        #expect(!icon.isVisible)
        icon.isHidden = false
        #expect(icon.isVisible)
    }
}
#endif
