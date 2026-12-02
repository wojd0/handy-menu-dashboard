import Foundation
import Testing
@testable import handy_menu_dashboard

@Suite("Drag session item provider")
struct DragSessionItemProviderTests {
    @Test func carriesTheDraggedText() {
        let provider = DragSessionItemProvider(text: "claude") {}

        #expect(provider.canLoadObject(ofClass: NSString.self))
    }

    @Test func callsOnEndWhenReleased() {
        let ended = Counter()
        var provider: DragSessionItemProvider? = DragSessionItemProvider(text: "claude") { ended.increment() }
        #expect(provider != nil)

        provider = nil

        #expect(ended.value == 1)
    }
}

private final class Counter: @unchecked Sendable {
    private(set) var value = 0

    func increment() {
        value += 1
    }
}
