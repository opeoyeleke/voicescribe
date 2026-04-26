import AppKit
import Foundation
import SwiftUI

/// Coordinates the full pipeline:
/// record (AVAudioRecorder) → transcribe (Whisper API) → format (GPT-4o mini) → inject
@MainActor
class RecordingCoordinator: ObservableObject {
    private let audioRecorder: AudioRecorderService
    private let textInjectionService: TextInjectionService
    private let appState: AppState

    /// Called when the pipeline finishes successfully and the overlay should hide.
    var onDismissComplete: (() -> Void)?

    /// Called when the pipeline transitions into edit-confirm state. The
    /// overlay window uses this to become key (so the TextField receives
    /// keystrokes) — normally the overlay never steals focus.
    var onEditModeBegin: (() -> Void)?

    /// PID of whichever app was frontmost when the user pressed the hotkey.
    /// Captured at startRecording time so that, when edit-before-inject is on
    /// and the user clicks Inject after our window has stolen focus, we can
    /// re-activate the right target before injection.
    private var previousAppPID: pid_t?

    init(appState: AppState) {
        self.appState = appState
        self.audioRecorder = AudioRecorderService()
        self.textInjectionService = TextInjectionService()

        setupAudioCallbacks()
    }

    // MARK: - Public API

    func startRecording() {
        appState.rawTranscript = ""
        appState.formattedText = ""
        appState.pendingFormattedText = ""

        // Capture which app was focused at hotkey time. We DO NOT use
        // NSWorkspace.frontmostApplication later — by then our overlay may
        // have stolen focus.
        previousAppPID = NSWorkspace.shared.frontmostApplication?.processIdentifier

        guard !appState.openAIAPIKey.isEmpty else {
            appState.recordingState = .missingAPIKey
            return
        }

        appState.recordingState = .recording
        audioRecorder.silenceDuration = appState.silenceAutoStopSeconds

        do {
            try audioRecorder.startRecording()
        } catch {
            appState.recordingState = .error(error.localizedDescription)
        }
    }

    func stopRecording() {
        guard appState.isRecording else { return }
        audioRecorder.stopRecording()
        // Pipeline continues in onFinished callback
    }

    func cancelRecording() {
        audioRecorder.cancelRecording()
        if case .awaitingEditConfirm = appState.recordingState {
            appState.pendingFormattedText = ""
        }
        appState.recordingState = .idle
    }

    /// Called from the overlay's "Inject" button (or Cmd+Return). Re-activates
    /// the previously focused app, briefly waits for it to come forward, then
    /// injects the (possibly edited) text.
    func confirmInject() {
        let text = appState.pendingFormattedText
        guard !text.isEmpty else {
            cancelInject()
            return
        }

        appState.formattedText = text
        appState.addToRecents(text)

        if let pid = previousAppPID,
           let app = NSRunningApplication(processIdentifier: pid) {
            app.activate()
        }

        Task { @MainActor in
            // Brief delay so the target app actually gains focus before we
            // post AX writes / Cmd+V keystrokes at it.
            try? await Task.sleep(for: .milliseconds(150))

            if appState.autoInjectText {
                textInjectionService.inject(text: text)
            } else {
                textInjectionService.copyToClipboard(text: text)
            }

            appState.recordingState = .done
            try? await Task.sleep(for: .milliseconds(400))
            if case .done = appState.recordingState {
                appState.recordingState = .idle
                onDismissComplete?()
            }
        }
    }

    /// Called from the overlay's "Cancel" button (or Esc). Discards the
    /// pending text and dismisses the overlay without injecting.
    func cancelInject() {
        appState.pendingFormattedText = ""
        appState.recordingState = .idle
        onDismissComplete?()
    }

    // MARK: - Audio Callbacks

    private func setupAudioCallbacks() {
        audioRecorder.onAudioLevel = { [weak self] level in
            Task { @MainActor in
                self?.appState.audioLevel = level
            }
        }

        audioRecorder.onFinished = { [weak self] fileURL in
            Task { @MainActor in
                await self?.processAudioFile(fileURL)
            }
        }

        audioRecorder.onError = { [weak self] error in
            Task { @MainActor in
                self?.appState.recordingState = .error(error.localizedDescription)
            }
        }
    }

    // MARK: - Pipeline

    private func processAudioFile(_ fileURL: URL) async {
        // Skip if the recording was effectively silence — Whisper hallucinates
        // common phrases ("Thank you", "You", names) when given silent audio.
        // ~3 voiced samples × 0.1s = 0.3s minimum of real speech.
        guard audioRecorder.voicedSampleCount >= 3 else {
            try? FileManager.default.removeItem(at: fileURL)
            appState.recordingState = .idle
            onDismissComplete?()
            return
        }

        // Step 1: Transcribe with Whisper
        appState.recordingState = .transcribing

        let whisper = WhisperService(apiKey: appState.openAIAPIKey)

        let rawTranscript: String
        do {
            rawTranscript = try await whisper.transcribe(fileURL: fileURL)
        } catch {
            appState.recordingState = .error(error.localizedDescription)
            return
        }

        guard !rawTranscript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            appState.recordingState = .error("Nothing was transcribed. Try speaking louder or closer to the mic.")
            return
        }

        appState.rawTranscript = rawTranscript

        // Step 2: Format with GPT-4o mini
        appState.recordingState = .formatting

        let formatter = GPTFormatterService(
            apiKey: appState.openAIAPIKey,
            model: appState.formatterModel,
            systemPrompt: appState.customSystemPrompt
        )

        do {
            // Stream the formatted text into the overlay so the user sees it
            // appearing token-by-token. Inject the full string in one shot at
            // the end (avoids multiple Cmd+V hits in the clipboard fallback).
            appState.formattedText = ""
            let formatted = try await formatter.formatStreaming(transcript: rawTranscript) { [weak self] chunk in
                self?.appState.formattedText.append(chunk)
            }

            // The streamed text may have leading/trailing whitespace from token
            // boundaries; use the trimmed full string for injection.
            appState.formattedText = formatted

            // Edit-before-inject branch: don't inject, don't auto-dismiss —
            // hand off to the user via the overlay's editable TextField. The
            // confirmInject() / cancelInject() methods drive the rest.
            if appState.editBeforeInject {
                appState.pendingFormattedText = formatted
                appState.recordingState = .awaitingEditConfirm
                onEditModeBegin?()
                return
            }

            appState.recordingState = .done
            appState.addToRecents(formatted)

            // Step 3: Inject or copy
            if appState.autoInjectText {
                textInjectionService.inject(text: formatted)
            } else {
                textInjectionService.copyToClipboard(text: formatted)
            }

        } catch {
            appState.recordingState = .error(error.localizedDescription)
        }

        // Auto-dismiss the overlay 1.5s after Done. Errors stay visible until
        // the user dismisses them.
        try? await Task.sleep(for: .seconds(1.5))
        if case .done = appState.recordingState {
            appState.recordingState = .idle
            onDismissComplete?()
        }
    }
}
