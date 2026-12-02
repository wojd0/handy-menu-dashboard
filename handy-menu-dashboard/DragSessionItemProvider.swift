import Foundation

struct DraggedAccount: Equatable {
    let id: AccountID
    let session = UUID()
}

nonisolated final class DragSessionItemProvider: NSItemProvider {
    private let onEnd: @Sendable () -> Void

    init(text: String, onEnd: @escaping @Sendable () -> Void) {
        self.onEnd = onEnd
        super.init()
        registerObject(text as NSString, visibility: .all)
    }

    deinit {
        onEnd()
    }
}
