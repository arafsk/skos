# 04 — Base image pipeline (GitHub)

## Build
- Script: `base-image/build-ubuntu-arm64.sh` (draft). Must run as root on **Linux ARM64** (debootstrap, loop devices, mkfs). A GitHub-hosted ARM64 runner is the plan; confirm the current runner label and that it is available for the chosen repo (public/private).
- Image layout: GPT, partition 1 = EFI System Partition (FAT32, 512 MB), partition 2 = ext4 root labelled `skos-root`.
- Contents: Ubuntu 24.04 (noble) arm64, `linux-image-generic`, `grub-efi-arm64`, a lightweight-but-complete desktop (start with `ubuntu-desktop-minimal`; consider XFCE or KDE if too heavy), `overlayroot`, `spice-vdagent`, `openssh-client`, virtiofs mount unit for `macshare`, resize unit for the overlay disk.
- Output: `ubuntu-24.04-arm64-desktop.img` -> gzip -> split into parts <= 1900 MB.

## Release assets
```
base-ubuntu-24.04-arm64-<date>.img.gz.part-aa, -ab, ...
overlay-template.img.gz
manifest.json
SHA256SUMS
```

## manifest.json schema (the app and the build script must agree)
```json
{
  "id": "ubuntu-24.04-arm64-desktop-20261220",
  "distro": "ubuntu",
  "version": "24.04",
  "arch": "arm64",
  "compression": "gzip",
  "parts": [ { "url": "https://github.com/arafsk/skos/releases/download/TAG/FILE", "sha256": "...", "size": 1900000000 } ],
  "imageSha256": "sha256 of the decompressed .img",
  "imageSize": 12884901888,
  "overlayDevice": "/dev/vdb",
  "overlayTemplate": { "url": "...", "sha256": "...", "size": 1234567 }
}
```
(`BaseImageManifest` in `Sources/SkosCore/Manifest.swift` implements this. If you change one, change the other and the tests.)

## Trademark / licence notes
Ubuntu, Fedora and Arch have trademark and redistribution rules. Before publishing an image publicly, check each project's current policy; if unsure, publish a build *script* and let users build it, or use clearly-distinct naming. Record the result in DECISIONS.md.

## Repo and tags
- Repo: https://github.com/arafsk/skos (clone URL https://github.com/arafsk/skos.git).
- Base image releases use tags starting `base-` (for example `base-20261220`); app releases use tags starting `v`.
- Because both kinds live in one repo, the app must NOT use `releases/latest`. It lists releases (GitHub API: `https://api.github.com/repos/arafsk/skos/releases`) and picks the newest `base-*` one. Constants live in `Sources/SkosCore/Config.swift`.
