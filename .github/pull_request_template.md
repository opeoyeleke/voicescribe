## What this PR does

<!-- One or two sentences. -->

## Why

<!-- The problem this addresses. Link the issue if there is one (closes #N). -->

## Files touched

<!-- Brief note on the change in each file, only if non-obvious. -->

## Testing

- [ ] `swift build 2>&1 | grep -E "error:|warning:"` is empty
- [ ] Recorded a sentence into a native AppKit app (TextEdit / Notes) and text injected at cursor
- [ ] Recorded a sentence into an Electron app (Cursor / VS Code / Chrome) and text injected via clipboard fallback
- [ ] If the change touches Settings, the new state persists across app restarts
- [ ] If the change touches the overlay UI, both `editBeforeInject = true` and `false` flows behave correctly

## Risks / things reviewers should look at

<!--
For example:
  - "Changes how the bundle is signed → users will need to re-grant Accessibility on update"
  - "Adds a new persistent setting; old installs will pick up the default"
  - "Slows the formatting step by ~200ms because of the extra round-trip"
-->

## Screenshots / GIF

<!-- If the change is visible. -->
