#!/usr/bin/env bash
# DRAFT. Run as root on Linux ARM64. Never executed yet: test and fix in CI.
# Output: out/ubuntu-24.04-arm64-desktop.img  (raw disk: GPT, 512MB ESP + ext4 root)
set -euo pipefail

IMG="${IMG:-out/ubuntu-24.04-arm64-desktop.img}"
SIZE="${SIZE:-12G}"
SUITE="${SUITE:-noble}"
MIRROR="${MIRROR:-http://ports.ubuntu.com/ubuntu-ports}"
DESKTOP_PKG="${DESKTOP_PKG:-ubuntu-desktop-minimal}"
OVERLAY_DEV="${OVERLAY_DEV:-/dev/vdb}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"
ROOT="$WORK/root"

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ "$(uname -m)" = "aarch64" ] || { echo "needs an ARM64 Linux host"; exit 1; }

mkdir -p "$(dirname "$IMG")" "$ROOT"
truncate -s "$SIZE" "$IMG"
LOOP="$(losetup --find --show --partscan "$IMG")"

cleanup() {
  set +e
  umount -R "$ROOT" 2>/dev/null
  losetup -d "$LOOP" 2>/dev/null
  rm -rf "$WORK"
}
trap cleanup EXIT

parted -s "$LOOP" mklabel gpt \
  mkpart ESP fat32 1MiB 513MiB set 1 esp on \
  mkpart root ext4 513MiB 100%
partprobe "$LOOP"; sleep 1
mkfs.vfat -F32 -n EFI "${LOOP}p1"
mkfs.ext4 -L skos-root "${LOOP}p2"

mount "${LOOP}p2" "$ROOT"
mkdir -p "$ROOT/boot/efi"
mount "${LOOP}p1" "$ROOT/boot/efi"

debootstrap --arch arm64 --include=systemd-sysv,locales,ca-certificates "$SUITE" "$ROOT" "$MIRROR"

# Files that ship inside the image (systemd units etc.)
cp -a "$HERE/rootfs-overlay/." "$ROOT/"

cat > "$ROOT/etc/fstab" <<FSTAB
LABEL=skos-root  /          ext4  defaults,noatime  0 1
LABEL=EFI         /boot/efi  vfat  umask=0077        0 1
FSTAB

cat > "$ROOT/etc/apt/sources.list.d/ubuntu.sources" <<SRC
Types: deb
URIs: $MIRROR
Suites: $SUITE $SUITE-updates $SUITE-security
Components: main universe
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
SRC

for d in dev dev/pts proc sys; do mount --bind "/$d" "$ROOT/$d"; done

chroot "$ROOT" /bin/bash -euxo pipefail <<CHROOT
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y linux-image-generic grub-efi-arm64 initramfs-tools \
    $DESKTOP_PKG overlayroot spice-vdagent network-manager openssh-client zram-tools
# Overlay: root read-only, writes go to the second disk (VERIFY syntax: man overlayroot.conf)
echo 'overlayroot="device:dev=$OVERLAY_DEV,recurse=0"' > /etc/overlayroot.conf
update-initramfs -u
grub-install --target=arm64-efi --efi-directory=/boot/efi --removable --no-nvram
update-grub
systemctl enable NetworkManager skos-resize-overlay.service mnt-macshare.mount || true
# Trim: services we do not need in a VM
systemctl disable --now apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
apt-get clean
CHROOT

echo "Base image ready: $IMG"
