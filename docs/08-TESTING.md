# 08 — Testing

Automated (`swift test`): sparse-file creation and size checks, SHA-256, manifest decoding, profile folder creation (uses a temporary folder via `SkosPaths.rootOverride`).

Scripted (`scripts/verify.sh`): build, tests, app bundle assembly, `codesign --verify`, `bash -n` on every script, JSON/plist validity.

Manual (ask the owner for a screenshot or yes/no):
1. Fresh first run downloads and boots.
2. Install a package, restart: persists.
3. Reset: clean again.
4. Resize window: desktop resizes.
5. Copy/paste text both ways.
6. Shared folder visible in Linux.
7. Sound plays.
