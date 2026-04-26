import AppKit
import AVFoundation
import SwiftUI
import KeyboardShortcuts

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var overlayWindow: OverlayWindow?
    var appState = AppState()
    private var settingsWindow: NSWindow?
    private var recentSubmenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Hide from Dock — we're a menu bar app
        NSApp.setActivationPolicy(.accessory)

        setupMenuBar()
        setupOverlayWindow()
        setupHotkey()
        requestPermissions()
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "VoiceScribe")
            button.image?.isTemplate = true
        }

        let menu = NSMenu()

        let recordItem = NSMenuItem(title: "Record  (⌥Space)", action: #selector(toggleRecording), keyEquivalent: "")
        recordItem.target = self
        menu.addItem(recordItem)

        menu.addItem(NSMenuItem.separator())

        // Recent transcripts — submenu rebuilt on open via NSMenuDelegate
        let recentItem = NSMenuItem(title: "Recent", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "Recent")
        submenu.delegate = self
        recentSubmenu = submenu
        recentItem.submenu = submenu
        menu.addItem(recentItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit VoiceScribe", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem?.menu = menu
    }

    // MARK: - Recent Transcripts Menu

    @objc private func copyRecentTranscript(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func clearRecentTranscripts() {
        appState.clearRecents()
    }

    // MARK: - Overlay Window

    private func setupOverlayWindow() {
        overlayWindow = OverlayWindow(appState: appState)
    }

    // MARK: - Global Hotkey

    private func setupHotkey() {
        KeyboardShortcuts.onKeyDown(for: .toggleRecording) { [weak self] in
            self?.toggleRecording()
        }
    }

    @objc func toggleRecording() {
        if appState.isRecording {
            overlayWindow?.stopRecording()
        } else {
            overlayWindow?.showAndStartRecording()
        }
    }

    // MARK: - Settings

    @objc func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView().environmentObject(appState)
            let hosting = NSHostingController(rootView: view)
            let window = NSWindow(contentViewController: hosting)
            window.title = "VoiceScribe Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.setContentSize(NSSize(width: 540, height: 440))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
        settingsWindow?.orderFrontRegardless()
    }

    // MARK: - Permissions

    private func requestPermissions() {
        // Microphone — Whisper handles transcription, so no Speech Recognition needed
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted {
                print("Microphone access denied")
            }
        }

        // Accessibility (for text injection)
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true]
        AXIsProcessTrustedWithOptions(options as CFDictionary)
    }
}

// MARK: - NSMenuDelegate (Recent submenu)

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === recentSubmenu else { return }
        menu.removeAllItems()

        let recents = appState.recentTranscripts
        if recents.isEmpty {
            let empty = NSMenuItem(title: "No recent transcripts", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
            return
        }

        for transcript in recents {
            // Truncate so menu items stay readable.
            let preview = transcript.count > 60
                ? String(transcript.prefix(60)) + "…"
                : transcript
            let item = NSMenuItem(title: preview, action: #selector(copyRecentTranscript(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = transcript
            item.toolTip = transcript
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())
        let clearItem = NSMenuItem(title: "Clear Recent", action: #selector(clearRecentTranscripts), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)
    }
}

// MARK: - Keyboard Shortcut Name

extension KeyboardShortcuts.Name {
    static let toggleRecording = Self("toggleRecording", default: .init(.space, modifiers: [.option]))
}
