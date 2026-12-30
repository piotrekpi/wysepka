import Foundation

@MainActor
final class UnlockObserver {
    var onUnlock: (() -> Void)?
    private var token: NSObjectProtocol?

    func start() {
        guard token == nil else { return }
        token = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.onUnlock?() }
        }
    }
}
