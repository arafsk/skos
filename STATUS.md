# STATUS (the agent updates this file; the owner can just read it)

Legend: [ ] todo · [x] done with evidence · [~] done but UNVERIFIED (say why)

## Phase 0 — Prepare the Mac
- [ ] bootstrap.sh passes (Apple Silicon, macOS 13+, Swift toolchain, git)
## Phase 1 — Prove a Linux VM boots from our own app
- [ ] Swift package builds
- [ ] App is signed with the virtualization entitlement and opens a window
- [ ] An ARM64 Ubuntu desktop ISO boots inside the window (throw-away test)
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
