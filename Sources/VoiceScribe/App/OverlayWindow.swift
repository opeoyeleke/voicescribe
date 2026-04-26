import AppKit
import SwiftUI

/// A borderless, always-on-top floating window that appears over any app.
class OverlayWindow: NSWindow {
    private let appState: AppState
    private var coordinator: RecordingCoordinator!

    init(appState: AppState) {
        self.appState = appState

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 120),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        self.coordinator = RecordingCoordinator(appState: appState)

        setupWindow()
        setupContent()

        coordinator.onDismissComplete = { [weak self] in
            self?.orderOut(nil)
        }

        coordinator.onEditModeBegin = { [weak self] in
            // In edit-before-inject mode the overlay needs to receive
            // keyboard input, so allow it to become key.
            NSApp.activate(ignoringOtherApps: true)
            self?.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: - Window Setup

    private func setupWindow() {
        // Always on top, even over fullscreen apps
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        // Transparent background — SwiftUI provides its own .shadow()
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false

        // Doesn't steal focus from other apps
        isMovableByWindowBackground = true

        // Center at bottom of screen
        positionAtBottom()
    }

    private func setupContent() {
        let overlayView = OverlayView(
            appState: appState,
            coordinator: coordinator,
            onDismiss: { [weak self] in self?.hideOverlay() },
            onOpenSettings: { [weak self] in
                self?.hideOverlay()
                (NSApp.delegate as? AppDelegate)?.openSettings()
            }
        )

        let hosting = NSHostingView(rootView: overlayView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        hosting.layer?.isOpaque = false
        contentView = hosting
    }

    private func positionAtBottom() {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let windowWidth: CGFloat = 380
        let windowHeight: CGFloat = 120
        let x = screenFrame.midX - windowWidth / 2
        let y = screenFrame.minY + 80

        setFrameOrigin(NSPoint(x: x, y: y))
        setContentSize(NSSize(width: windowWidth, height: windowHeight))
    }

    // MARK: - Show / Hide

    func showAndStartRecording() {
        positionAtBottom()
        makeKeyAndOrderFront(nil)
        coordinator.startRecording()
    }

    func stopRecording() {
        coordinator.stopRecording()
    }

    func hideOverlay() {
        coordinator.cancelRecording()
        orderOut(nil)
    }

    // Normally the overlay never steals focus. Only in edit-before-inject mode
    // do we allow it to become key, so its TextField can receive keystrokes.
    override var canBecomeKey: Bool {
        if case .awaitingEditConfirm = appState.recordingState { return true }
        return false
    }
    override var canBecomeMain: Bool { false }
}
