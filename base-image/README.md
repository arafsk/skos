# base-image

Everything needed to build the Linux system images that the app downloads.
These scripts run on **Linux ARM64 as root** (GitHub Actions runner), NOT on the Mac.
They are drafts: the agent must test and fix them in CI (Phase 2).

- `build-ubuntu-arm64.sh`  build the base disk image
- `make-overlay-template.sh`  build the tiny pre-formatted overlay disk
- `make_manifest.py`  split/compress and write `manifest.json` + `SHA256SUMS`
- `rootfs-overlay/`  files copied into the image (systemd units etc.)
