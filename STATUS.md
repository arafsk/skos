# STATUS (the agent updates this file; the owner can just read it)

Legend: [ ] todo · [x] done with evidence · [~] done but UNVERIFIED (say why)

## Phase 0 — Prepare the Mac
- [x] bootstrap.sh passes (Apple Silicon, macOS 13+, Swift toolchain, git)
  - Evidence: `./scripts/bootstrap.sh` -> `OK: Apple Silicon`, `OK: macOS 27.3`, `OK: developer tools at /Applications/Xcode.app/Contents/Developer`, `swift 6.4.4`, `OK: git`, `OK: GitHub CLI (gh)`, `OK: 79 GB free`, `READY`. Fixed BSD `df` flag (`-g` -> `-k`).

## Phase 1 — Prove a Linux VM boots from our own app
- [x] Swift package builds
  - Evidence: `swift build` -> `Build complete! (4.70 sec)`; `swift test` -> 5 tests, 0 failures.
- [x] App is signed with the virtualization entitlement and opens a window
  - Evidence: `scripts/build_app.sh` -> `Built: dist/skos.app`; `codesign --verify` -> `valid on disk`; entitlements contain `com.apple.security.virtualization`. Window "skos" visible in screenshot; fixed memorySize 1 MiB alignment bug (`Invalid virtual machine configuration`).
- [~] An ARM64 Ubuntu desktop ISO boots inside the window (throw-away test)
  - Tested with official Ubuntu 24.04 ARM64 cloud image (604 MB, under 1 GB; no desktop, console login). Booted to `Ubuntu 24.04.5 LTS ubuntu tty1` / `ubuntu login:` in the app window; keyboard input works (typed `ubuntu`, login prompted for password).
  - Screenshot: `docs/screenshots/phase1-ubuntu-login.png`
  - UNVERIFIED part: mouse and desktop GUI not yet checked (cloud image is server-only and was booted read-only without overlayroot). Will be verified with our own desktop base image in Phase 3.

## Phase 2 — Base image pipeline (GitHub)
- [ ] Repo https://github.com/arafsk/skos.git exists and this project is pushed to it (needs gh sign-in)
- [ ] build-ubuntu-arm64.sh works in GitHub Actions (arm64 runner)
- [ ] Release contains split image parts + manifest.json + overlay template

## Phase 3 — Overlay disk
- [ ] Sparse overlay disk created per profile on first run
- [ ] Guest mounts base read-only + overlay writable; changes persist after reboot
- [ ] Overlay grows on use; Reset works

## Phase 4 — Download + first-run flow
- [ ] Manifest fetch, resumable download, checksum verify, unpack
- [ ] Friendly progress screen and error messages

## Phase 5 — Desktop experience
- [ ] Auto-resize display, clipboard sharing, shared folder, sound, network

## Phase 6 — Performance tuning
- [ ] Defaults for CPU/RAM, disk cache settings, guest tweaks (docs/05-PERFORMANCE.md)

## Phase 7 — More distros
- [ ] Fedora ARM64
- [ ] Arch Linux ARM

## Phase 8 — Packaging
- [ ] .app + DMG build
- [ ] Update check against GitHub Releases

## Phase 9 — Docs and polish
- [ ] User guide, troubleshooting, final verify.sh

## NEEDS HUMAN
(nothing yet)

## Log (newest first)
- 2026-12-21: Phase 0 done. Phase 1.1/1.2 done; Phase 1.3 cloud-image boot proved (keyboard works, GUI/mouse pending). Pushing improved base-image build script to GitHub Actions (tag base-20261221) to build the real Ubuntu desktop image.
