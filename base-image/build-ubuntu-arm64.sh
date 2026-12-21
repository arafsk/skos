#!/usr/bin/env bash
# Builds the Ubuntu 24.04 ARM64 base image. Run as root on Linux ARM64 (CI).
# Output: out/ubuntu-24.04-arm64-desktop.img (raw disk: GPT, 512MB ESP + ext4 root)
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
  sync
  umount -R "$ROOT" 2>/dev/null
  losetup -d "$LOOP" 2>/dev/null
  rm -rf "$WORK"
}
trap cleanup EXIT

parted -s "$LOOP" mklabel gpt \
  mkpart ESP fat32 1MiB 513MiB set 1 esp on \
  mkpart root ext4 513MiB 100%
partprobe "$LOOP" || true
udevadm settle || true
sleep 1
[ -b "${LOOP}p1" ] && [ -b "${LOOP}p2" ] || { echo "partition devices did not appear"; exit 1; }
mkfs.vfat -F32 -n EFI "${LOOP}p1"
mkfs.ext4 -F -L skos-root "${LOOP}p2"

mount "${LOOP}p2" "$ROOT"
mkdir -p "$ROOT/boot/efi"
mount "${LOOP}p1" "$ROOT/boot/efi"

debootstrap --arch arm64 --components=main,universe \
  --include=systemd-sysv,locales,ca-certificates,sudo \
  "$SUITE" "$ROOT" "$MIRROR"

# Files that ship inside the image (systemd units etc.)
cp -a "$HERE/rootfs-overlay/." "$ROOT/"

cat > "$ROOT/etc/fstab" <<FSTAB
LABEL=skos-root  /          ext4  defaults,noatime  0 1
LABEL=EFI         /boot/efi  vfat  umask=0077        0 1
FSTAB

rm -f "$ROOT/etc/apt/sources.list"
mkdir -p "$ROOT/etc/apt/sources.list.d"
cat > "$ROOT/etc/apt/sources.list.d/ubuntu.sources" <<SRC
Types: deb
URIs: $MIRROR
Suites: $SUITE $SUITE-updates $SUITE-security
Components: main restricted universe multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
SRC

# DNS for apt inside the chroot (replaced by systemd-resolved later)
cp -L /etc/resolv.conf "$ROOT/etc/resolv.conf"

for d in dev dev/pts proc sys; do mount --bind "/$d" "$ROOT/$d"; done

chroot "$ROOT" /usr/bin/env DEBIAN_FRONTEND=noninteractive \
  DESKTOP_PKG="$DESKTOP_PKG" \
  OVERLAY_DEV="$OVERLAY_DEV" \
  /bin/bash -euxo pipefail <<'CHROOT'
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y upgrade
apt-get install -y --no-install-recommends \
    linux-image-generic grub-efi-arm64 initramfs-tools \
    "$DESKTOP_PKG" overlayroot spice-vdagent \
    network-manager systemd-resolved gnome-terminal gnome-keyring \
    sudo nano openssh-client zram-tools ubuntu-wallpapers \
    yaru-theme-gnome-shell yaru-theme-gtk yaru-theme-icon \
    policykit-desktop-privileges xdg-user-dirs

# Basic system identity
echo skos > /etc/hostname
cat > /etc/hosts <<'HOSTS'
127.0.1.1       skos
127.0.0.1       localhost
::1             localhost ip6-localhost ip6-loopback
ff02::1         ip6-allnodes
ff02::2         ip6-allrouters
HOSTS
systemd-machine-id-setup

# Locale
echo 'LANG=en_US.UTF-8' > /etc/default/locale
ln -sf /usr/share/zoneinfo/UTC /etc/localtime
locale-gen en_US.UTF-8

# NetworkManager handles the virtio NIC (DHCP) via netplan
mkdir -p /etc/netplan
cat > /etc/netplan/01-network-manager-all.yaml <<'NETPLAN'
network:
  version: 2
  renderer: NetworkManager
NETPLAN

# Overlay: root read-only, writes go to the second disk (see man overlayroot.conf)
echo "overlayroot=\"device:dev=$OVERLAY_DEV,timeout=30,recurse=0\"" > /etc/overlayroot.local.conf

# GRUB: install to the removable path (EFI/BOOT/BOOTAA64.EFI) and stop it trying
# to write the recordfail flag to the read-only base disk.
sed -i 's/save_env recordfail/true/' /etc/grub.d/00_header
cat > /etc/default/grub <<'GRUBDEF'
GRUB_DEFAULT=0
GRUB_TIMEOUT=0
GRUB_TIMEOUT_STYLE=hidden
GRUB_DISTRIBUTOR=skos
GRUB_CMDLINE_LINUX_DEFAULT="quiet"
GRUB_CMDLINE_LINUX=""
GRUB_TERMINAL=console
GRUB_DISABLE_OS_PROBER=true
GRUBDEF
grub-install --target=arm64-efi --efi-directory=/boot/efi --removable --no-nvram --bootloader-id=ubuntu
update-initramfs -u -k all
update-grub

# Default desktop user with automatic login
useradd -m -s /bin/bash -G sudo skos
for g in adm audio cdrom dialout dip floppy input netdev plugdev video users; do groupadd -f "$g" >/dev/null && usermod -aG "$g" skos || true; done
for g in render kvm; do getent group "$g" >/dev/null && usermod -aG "$g" skos || true; done
echo 'skos:skos' | chpasswd
passwd -l root

echo 'skos ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/skos
chmod 0440 /etc/sudoers.d/skos
mkdir -p /home/skos/.config
touch /home/skos/.config/gnome-initial-setup-done
chown -R skos:skos /home/skos
cat > /etc/gdm3/custom.conf <<'GDM'
[daemon]
WaylandEnable=true
AutomaticLoginEnable=true
AutomaticLogin=skos
AutomaticLoginDelay=0
GDM
systemctl set-default graphical.target
for unit in NetworkManager systemd-resolved gdm3 spice-vdagentd gdm3 skos-resize-overlay.service mnt-macshare.mount; do
  systemctl enable "$unit"
done

# DNS now handled by systemd-resolved
ln -sf ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

# Trim: services we do not need in a VM
systemctl stop apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service 2>/dev/null || true
systemctl disable apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service 2>/dev/null || true
apt-get autoremove
apt-get clean
rm -rf /var/lib/apt/lists/*
CHROOT

sync
echo "Base image ready: $IMG"
