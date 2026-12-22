import Foundation

/// What macOS currently lets us do: use the microphone, see key presses, and
/// whether another app's Secure Input is hiding them.
@MainActor
final class PermissionsMonitor: ObservableObject {
    @Published private(set) var microphoneGranted = Permissions.microphoneGranted
    @Published private(set) var accessibilityGranted = Permissions.accessibilityGranted
    /// The app whose Secure Input is hiding keypresses from us (e.g. "Google Chrome"), if any.
    @Published private(set) var secureInputApp: String?

    /// Called while Accessibility is on until it returns true: key presses can only be watched
    /// once Accessibility has been granted.
    var startWatchingKeys: (() -> Bool)?

    private var watchingKeys = false
    private var timer: Timer?
    private let secureInput = SecureInputWatcher()

    func start() {
        if Permissions.microphoneUndetermined {
            Task {
                _ = await Permissions.requestMicrophone()
                refresh()
            }
        }
        if !Permissions.accessibilityGranted {
            Permissions.promptAccessibility()
        }
        // Check every second until everything is granted.
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()

        secureInput.onChange = { [weak self] app in self?.secureInputApp = app }
        secureInput.start()
    }

    private func refresh() {
        microphoneGranted = Permissions.microphoneGranted
        accessibilityGranted = Permissions.accessibilityGranted
        if accessibilityGranted && !watchingKeys {
            watchingKeys = startWatchingKeys?() ?? false
        }
        if microphoneGranted && accessibilityGranted && watchingKeys {
            timer?.invalidate()
            timer = nil
        }
    }
}
