import SwiftUI
import Combine

enum RecordingState {
    case idle
    case recording
    case transcribing
    case formatting
    case done
    case error(String)
    case missingAPIKey
    case awaitingEditConfirm
}

class AppState: ObservableObject {
    @Published var recordingState: RecordingState = .idle
    @Published var rawTranscript: String = ""
    @Published var formattedText: String = ""
    @Published var audioLevel: Float = 0.0
    /// Editable buffer used by the edit-before-inject flow. Bound to a
    /// TextField in the overlay when state is .awaitingEditConfirm.
    @Published var pendingFormattedText: String = ""

    // Settings — single OpenAI key covers both Whisper and GPT
    @AppStorage("openAIAPIKey") var openAIAPIKey: String = ""
    @AppStorage("customSystemPrompt") var customSystemPrompt: String = GPTFormatterService.defaultSystemPrompt
    @AppStorage("autoInjectText") var autoInjectText: Bool = true
    @AppStorage("formatterModel") var formatterModel: String = "gpt-4o-mini"
    @AppStorage("silenceAutoStopSeconds") var silenceAutoStopSeconds: Double = 3.0
    @AppStorage("editBeforeInject") var editBeforeInject: Bool = false

    // MARK: - Recent transcripts (persisted via UserDefaults directly — not
    // @AppStorage because it's an array)

    private static let recentsKey = "recentTranscripts"
    private static let maxRecents = 10

    var recentTranscripts: [String] {
        get { UserDefaults.standard.stringArray(forKey: Self.recentsKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: Self.recentsKey) }
    }

    func addToRecents(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var items = recentTranscripts
        // Remove any existing duplicate so the new entry moves to the top.
        items.removeAll { $0 == trimmed }
        items.insert(trimmed, at: 0)
        if items.count > Self.maxRecents { items = Array(items.prefix(Self.maxRecents)) }
        recentTranscripts = items
    }

    func clearRecents() {
        recentTranscripts = []
    }

    var isRecording: Bool {
        if case .recording = recordingState { return true }
        return false
    }

    var isProcessing: Bool {
        switch recordingState {
        case .transcribing, .formatting: return true
        default: return false
        }
    }

    var statusLabel: String {
        switch recordingState {
        case .idle:                 return "Ready"
        case .recording:            return "Listening..."
        case .transcribing:         return "Transcribing..."
        case .formatting:           return "Cleaning up..."
        case .done:                 return "Done ✓"
        case .error(let msg):       return "Error: \(msg)"
        case .missingAPIKey:        return "Add your OpenAI API key in Settings"
        case .awaitingEditConfirm:  return "Review & inject"
        }
    }
}
