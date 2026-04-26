import SwiftUI
import ServiceManagement
import KeyboardShortcuts

struct SettingsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        TabView {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gear") }

            APISettingsTab()
                .tabItem { Label("API", systemImage: "key") }

            PromptSettingsTab()
                .tabItem { Label("Prompt", systemImage: "text.quote") }
        }
        .environmentObject(appState)
        .padding()
    }
}

// MARK: - General Tab

struct GeneralSettingsTab: View {
    @EnvironmentObject var appState: AppState
    @State private var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    @State private var launchAtLoginError: String?

    var body: some View {
        Form {
            Section("Hotkey") {
                KeyboardShortcuts.Recorder("Toggle Recording", name: .toggleRecording)
            }

            Section("Behaviour") {
                Toggle("Auto-inject text into focused app", isOn: $appState.autoInjectText)
                Text(appState.autoInjectText
                     ? "Text will be typed at your cursor position via Accessibility APIs, with clipboard paste as fallback."
                     : "Formatted text will be copied to your clipboard only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Preview before injecting", isOn: $appState.editBeforeInject)
                Text("After formatting, the overlay shows an editable text field. Cmd+Return injects, Esc cancels.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Stepper(
                    "Auto-stop after silence: \(String(format: "%.1f", appState.silenceAutoStopSeconds))s",
                    value: $appState.silenceAutoStopSeconds,
                    in: 1.0...6.0,
                    step: 0.5
                )
                Text("How long to wait after you stop speaking before recording auto-stops. Lower values feel snappier; higher values give you room to pause and think.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Launch VoiceScribe at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        toggleLaunchAtLogin(enabled: newValue)
                    }
                if let err = launchAtLoginError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Permissions") {
                HStack {
                    Text("Accessibility Access")
                    Spacer()
                    AccessibilityStatusBadge()
                }
                Button("Open Privacy & Security Settings") {
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                    )
                }
                .buttonStyle(.link)
            }
        }
        .padding()
    }

    private func toggleLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            // Revert toggle on failure (e.g. unsigned debug build, app not in /Applications)
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = "Couldn't update: \(error.localizedDescription)"
        }
    }
}

// MARK: - API Tab

struct APISettingsTab: View {
    @EnvironmentObject var appState: AppState
    @State private var showKey = false
    @State private var testResult: String?
    @State private var isTesting = false

    var body: some View {
        Form {
            Section {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    Text("VoiceScribe uses OpenAI for both transcription (Whisper) and grammar formatting (GPT-4o mini). One key covers both.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("OpenAI API Key") {
                HStack {
                    if showKey {
                        TextField("sk-...", text: $appState.openAIAPIKey)
                    } else {
                        SecureField("sk-...", text: $appState.openAIAPIKey)
                    }
                    Button(showKey ? "Hide" : "Show") { showKey.toggle() }
                        .buttonStyle(.borderless)
                }

                Link("Get your API key at platform.openai.com",
                     destination: URL(string: "https://platform.openai.com/api-keys")!)
                    .font(.caption)
            }

            Section("Formatting Model") {
                Picker("Model", selection: $appState.formatterModel) {
                    Text("GPT-4o mini (recommended — fast & cheap)").tag("gpt-4o-mini")
                    Text("GPT-4o (higher quality, costs more)").tag("gpt-4o")
                }
                .pickerStyle(.radioGroup)
                Text("Whisper always uses whisper-1 regardless of this setting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack(spacing: 12) {
                    Button("Test Connection") {
                        Task { await testConnection() }
                    }
                    .disabled(appState.openAIAPIKey.isEmpty || isTesting)

                    if isTesting { ProgressView().scaleEffect(0.7) }

                    if let result = testResult {
                        Text(result)
                            .font(.caption)
                            .foregroundStyle(result.hasPrefix("✓") ? .green : .red)
                    }
                }
            }
        }
        .padding()
    }

    private func testConnection() async {
        isTesting = true
        testResult = nil

        let service = GPTFormatterService(apiKey: appState.openAIAPIKey, model: appState.formatterModel)
        do {
            let result = try await service.format(transcript: "um so yeah testing one two three right")
            testResult = "✓ Connected — GPT says: \"\(result.prefix(60))\""
        } catch {
            testResult = "✗ \(error.localizedDescription)"
        }

        isTesting = false
    }
}

// MARK: - Prompt Tab

struct PromptSettingsTab: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Formatting Prompt")
                .font(.headline)

            Text("This system prompt is sent to GPT before your raw transcript. Edit it to change how your speech is cleaned up.")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $appState.customSystemPrompt)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 220)
                .border(Color.gray.opacity(0.3))

            Button("Reset to Default") {
                appState.customSystemPrompt = GPTFormatterService.defaultSystemPrompt
            }
            .buttonStyle(.borderless)
        }
        .padding()
    }
}

// MARK: - Accessibility Badge

struct AccessibilityStatusBadge: View {
    var isTrusted: Bool { AXIsProcessTrusted() }

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isTrusted ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
            Text(isTrusted ? "Granted" : "Not granted")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
