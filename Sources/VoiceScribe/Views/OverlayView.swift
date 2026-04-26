import SwiftUI

struct OverlayView: View {
    @ObservedObject var appState: AppState
    let coordinator: RecordingCoordinator
    let onDismiss: () -> Void
    let onOpenSettings: () -> Void

    @State private var wavePhase: CGFloat = 0
    @State private var appear = false
    @FocusState private var editFieldFocused: Bool

    private var isEditingPending: Bool {
        if case .awaitingEditConfirm = appState.recordingState { return true }
        return false
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Background pill
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(borderColor, lineWidth: 1)
                )

            // Dismiss button
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 16))
            }
            .buttonStyle(.plain)
            .padding(12)

            // Main content
            VStack(spacing: 10) {
                // Status row
                HStack(spacing: 10) {
                    // Mic indicator
                    ZStack {
                        Circle()
                            .fill(indicatorColor.opacity(0.2))
                            .frame(width: 32, height: 32)
                            .scaleEffect(appState.isRecording ? 1 + CGFloat(appState.audioLevel) * 0.4 : 1)
                            .animation(.easeInOut(duration: 0.1), value: appState.audioLevel)

                        Image(systemName: statusIcon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(indicatorColor)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.statusLabel)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)

                        if !appState.rawTranscript.isEmpty {
                            Text(appState.rawTranscript)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }

                    Spacer()

                    // Stop button (only while recording)
                    if appState.isRecording {
                        Button(action: { coordinator.stopRecording() }) {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(.red.opacity(0.15))
                                .frame(width: 32, height: 32)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(.red)
                                        .frame(width: 10, height: 10)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    // Open Settings button (when key is missing)
                    if case .missingAPIKey = appState.recordingState {
                        Button("Open Settings", action: onOpenSettings)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    }
                }

                // Waveform visualizer (only while recording)
                if appState.isRecording {
                    WaveformView(audioLevel: appState.audioLevel)
                        .frame(height: 28)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }

                // Formatted text preview (when done, non-edit mode)
                if !isEditingPending && !appState.formattedText.isEmpty {
                    Text(appState.formattedText)
                        .font(.system(size: 12))
                        .foregroundStyle(.primary.opacity(0.85))
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                // Edit-before-inject UI: editable TextField + Cancel/Inject.
                if isEditingPending {
                    TextField(
                        "",
                        text: $appState.pendingFormattedText,
                        axis: .vertical
                    )
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .lineLimit(2...8)
                    .padding(8)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                    .focused($editFieldFocused)

                    HStack(spacing: 8) {
                        Spacer()
                        Button("Cancel") { coordinator.cancelInject() }
                            .keyboardShortcut(.cancelAction)
                        Button("Inject") { coordinator.confirmInject() }
                            .keyboardShortcut(.return, modifiers: .command)
                            .buttonStyle(.borderedProminent)
                    }
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .frame(width: isEditingPending ? 460 : 360)
        .fixedSize(horizontal: false, vertical: true)
        .scaleEffect(appear ? 1 : 0.92)
        .opacity(appear ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                appear = true
            }
        }
        .onChange(of: isEditingPending) { newValue in
            // Auto-focus the TextField the moment we enter edit mode.
            if newValue { editFieldFocused = true }
        }
    }

    // MARK: - Computed

    var indicatorColor: Color {
        switch appState.recordingState {
        case .idle: return .secondary
        case .recording: return .red
        case .transcribing, .formatting: return .orange
        case .done: return .green
        case .error: return .red
        case .missingAPIKey: return .orange
        case .awaitingEditConfirm: return .blue
        }
    }

    var borderColor: Color {
        switch appState.recordingState {
        case .recording: return .red.opacity(0.4)
        case .formatting: return .orange.opacity(0.3)
        case .done: return .green.opacity(0.3)
        case .missingAPIKey: return .orange.opacity(0.4)
        case .awaitingEditConfirm: return .blue.opacity(0.3)
        default: return .white.opacity(0.15)
        }
    }

    var statusIcon: String {
        switch appState.recordingState {
        case .idle: return "mic"
        case .recording: return "mic.fill"
        case .transcribing: return "text.bubble"
        case .formatting: return "sparkles"
        case .done: return "checkmark"
        case .error: return "exclamationmark.triangle"
        case .missingAPIKey: return "key"
        case .awaitingEditConfirm: return "pencil"
        }
    }
}

// MARK: - Waveform

struct WaveformView: View {
    let audioLevel: Float
    private let barCount = 24

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { i in
                WaveBar(index: i, audioLevel: audioLevel, total: barCount)
            }
        }
    }
}

struct WaveBar: View {
    let index: Int
    let audioLevel: Float
    let total: Int

    @State private var height: CGFloat = 4

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Color.red.opacity(0.7))
            .frame(width: 3, height: height)
            .onAppear { animate() }
            .onChange(of: audioLevel) { _ in animate() }
    }

    private func animate() {
        let center = Double(total) / 2
        let distance = abs(Double(index) - center) / center
        let base: CGFloat = 4
        let peak = CGFloat(audioLevel) * 22 * (1 - distance * 0.5)
        let jitter = CGFloat.random(in: -2...2)

        withAnimation(.easeInOut(duration: 0.1)) {
            height = max(base, peak + jitter)
        }
    }
}
