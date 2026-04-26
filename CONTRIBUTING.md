# Contributing to VoiceScribe

Thanks for considering a contribution. The codebase is small and intentionally has clear seams between services, so most changes are localised.

## Quick start

```bash
git clone https://github.com/opeoyeleke/voicescribe.git
cd voicescribe/VoiceScribe

# One-time: create a stable signing identity in your login keychain so the
# macOS Accessibility grant survives across rebuilds.
./scripts/setup-signing.sh

# Build (debug)
swift build

# Package + sign + launch
cp .build/debug/VoiceScribe .build/VoiceScribe.app/Contents/MacOS/
codesign --force --deep --sign "VoiceScribe Dev" .build/VoiceScribe.app
open .build/VoiceScribe.app
```

The `.build/VoiceScribe.app` skeleton is created the first time you run `./scripts/build.sh`. Use the release script for the initial setup, then iterate on the debug binary.

## Codebase layout

See the **Architecture** section in [README.md](README.md). The main pipeline is:

```
AudioRecorderService → WhisperService → GPTFormatterService → TextInjectionService
                                                            (orchestrated by RecordingCoordinator)
```

Each service has one responsibility and a narrow public surface. Prefer extending an existing service over adding a new one unless you're introducing a genuinely new concern.

## Where to make changes

- **Different transcription backend** (e.g. local `whisper.cpp`) — implement an alternative to [WhisperService](Sources/VoiceScribe/Services/WhisperService.swift) with the same `transcribe(fileURL:) async throws -> String` shape, then swap it into [RecordingCoordinator](Sources/VoiceScribe/Services/RecordingCoordinator.swift).
- **Different formatter** (e.g. Anthropic, local LLM) — same pattern with [GPTFormatterService](Sources/VoiceScribe/Services/GPTFormatterService.swift). Keep both `format(transcript:)` (for Settings → Test Connection) and `formatStreaming(transcript:onChunk:)` shapes.
- **Different injection strategy** — [TextInjectionService.inject(text:) -> Bool](Sources/VoiceScribe/Services/TextInjectionService.swift) is the entry point. Returns `true` if the AX path succeeded, `false` if it fell back to clipboard.
- **New UI states** — add a case to `RecordingState` in [AppState.swift](Sources/VoiceScribe/Models/AppState.swift), update the `statusLabel` switch and the corresponding switches in [OverlayView.swift](Sources/VoiceScribe/Views/OverlayView.swift) (`indicatorColor`, `borderColor`, `statusIcon`).
- **New persistent setting** — add `@AppStorage(...)` in `AppState`, render a control in [SettingsView.swift](Sources/VoiceScribe/Views/SettingsView.swift).

## Conventions

- **Build clean.** Every PR should leave `swift build 2>&1 | grep -E "error:|warning:"` empty.
- **Comments explain *why*, not *what*.** Names should carry the *what*. Save comments for hidden constraints, surprising behaviour, or workarounds with a specific cause.
- **No new dependencies** unless there's a strong reason. We have one (KeyboardShortcuts) and it does what no Apple framework offers.
- **Don't add abstractions that don't pay rent.** A `Protocol`-based plugin system for transcription backends is not warranted today; if a contributor lands a second backend, *then* extract the interface.
- **Permission grants are tied to the code identity.** Anything that changes how the bundle is signed will invalidate users' Accessibility grants on their next update; flag this prominently in the PR description.

## Testing your changes

There are no automated tests yet. For most changes, manual smoke-testing the full pipeline is the bar:

1. **Build clean** — `swift build 2>&1 | tail`
2. **Sign + relaunch** — see Quick start above
3. **Native AX text injection** — record a sentence into TextEdit or Notes; confirm text appears at the cursor
4. **Clipboard fallback** — record a sentence into Cursor / VS Code / Chrome; confirm text appears (via Cmd+V simulation)
5. **Settings round-trip** — toggle a setting, restart the app, confirm it persists
6. **Error cases** — try with no API key set; with a wrong API key; with a recording that has no speech (silence skip should fire and dismiss quietly)

If your change touches the overlay UI, also verify the `.awaitingEditConfirm` flow with **Preview before injecting** turned on in Settings.

## Reporting bugs

Use the **Bug report** issue template. Include:
- macOS version
- App version (Settings won't show this — for now, the commit hash you built from)
- Steps to reproduce
- What you expected vs what happened
- Anything in `/tmp/voicescribe.log` (if you ran the binary directly with stderr redirected)

## Proposing features

Use the **Feature request** issue template. Open the issue *before* writing code on anything non-trivial — keeps the architecture coherent and avoids wasted PR work.

## License

By contributing, you agree that your contributions will be licensed under the MIT License. See [LICENSE](LICENSE).
