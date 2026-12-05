#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
export BUILD_ROOT="${BUILD_ROOT:-$HOME/mandeep-os-build}"
DEBIAN_SUITE="${DEBIAN_SUITE:-trixie}"
DEBIAN_MIRROR="${DEBIAN_MIRROR:-https://deb.debian.org/debian}"

OUT_DIR="$BUILD_ROOT/out"
ROOTFS_DIR="$BUILD_ROOT/rootfs"
ROOTFS_TAR="$OUT_DIR/rootfs.tar"
SQUASH_OUT="$OUT_DIR/filesystem.squashfs"

if [ ! -d "$BUILD_ROOT/kernel-modules/lib/modules" ]; then
    echo "ERROR: Compiled kernel modules not found. Run 01_build_kernel.sh first." >&2
    exit 1
fi

mkdir -p "$OUT_DIR" "$ROOTFS_DIR"
WORK_TMP="/var/tmp/mandeep-os-tmp"
rm -rf "$WORK_TMP"
mkdir -p "$WORK_TMP/kmods"
chmod 1777 "$WORK_TMP"
chmod 0755 "$WORK_TMP/kmods"
cp -a "$BUILD_ROOT/kernel-modules/lib/modules/." "$WORK_TMP/kmods/"
chmod -R a+rX "$WORK_TMP/kmods"
export KMOD_SRC="$WORK_TMP/kmods"
export TMPDIR="$WORK_TMP"
trap 'rm -rf "$WORK_TMP"' EXIT

PACKAGES=(
    # Core live OS & systemd
    systemd-sysv libpam-systemd dbus-x11 dbus-user-session polkitd pkexec lxpolkit
    sudo udev kmod locales ca-certificates busybox-static systemd-timesyncd
    iproute2 iputils-ping nano htop procps curl bash-completion

    # Networking, Wi-Fi & Bluetooth
    network-manager network-manager-applet wpasupplicant bluez rfkill

    # X11, GPU acceleration & input
    xserver-xorg-core xserver-xorg-input-libinput libinput-tools
    xserver-xorg-video-fbdev xserver-xorg-video-vesa
    xserver-xorg-video-amdgpu xserver-xorg-video-nouveau
    xinit x11-xserver-utils x11-utils xinput xdg-utils
    libgl1-mesa-dri libglx-mesa0 mesa-vulkan-drivers

    # My-OS UI stack
    openbox tint2 picom rofi feh dunst libnotify-bin xcape xss-lock libxss1 xdotool xsettingsd
    dconf-cli dconf-gsettings-backend libglib2.0-bin gsettings-desktop-schemas xdg-desktop-portal xdg-desktop-portal-gtk
    python3-gi python3-gi-cairo gir1.2-gtk-3.0
    papirus-icon-theme adwaita-icon-theme librsvg2-common desktop-file-utils shared-mime-info
    fonts-inter fonts-jetbrains-mono fonts-dejavu-core fonts-noto-color-emoji

    # Browser & core utilities
    chromium pcmanfm gvfs gvfs-backends gvfs-fuse udisks2 mousepad xfce4-terminal viewnior xarchiver unzip galculator
    pipewire-audio pipewire-pulse pulseaudio-utils pavucontrol brightnessctl

    # Lightweight desktop addons (capture, lock, clipboard)
    maim slop xclip i3lock ffmpeg

    # Storage installer & GRUB bootloader tooling
    parted dosfstools e2fsprogs ntfs-3g squashfs-tools grub-common grub2-common grub-efi-amd64-bin grub-pc-bin efibootmgr os-prober

    # Broad x86_64 Wi-Fi, GPU & laptop audio firmware
    firmware-iwlwifi firmware-realtek firmware-atheros firmware-mediatek
    firmware-brcm80211 firmware-intel-graphics firmware-amd-graphics
    firmware-intel-sound firmware-sof-signed firmware-misc-nonfree
)

PKG_CSV="$(IFS=,; echo "${PACKAGES[*]}")"

KEYRING_FILE="/usr/share/keyrings/debian-archive-keyring.gpg"
if [ ! -f "$KEYRING_FILE" ]; then
    KEYRING_DIR="/tmp/mandeep-keyring"
    KEYRING_FILE="$KEYRING_DIR/debian-archive-keyring.gpg"
    if [ ! -f "$KEYRING_FILE" ]; then
        echo "[rootfs] Fetching debian-archive-keyring..."
        mkdir -p "$BUILD_ROOT/keyring" "$KEYRING_DIR"
        chmod 0755 "$KEYRING_DIR"
        (cd "$BUILD_ROOT/keyring" && apt-get download debian-archive-keyring && dpkg-deb -x debian-archive-keyring_*.deb .)
        cp -L "$BUILD_ROOT/keyring/usr/share/keyrings/debian-archive-keyring.pgp" "$KEYRING_FILE"
        chmod 0644 "$KEYRING_FILE"
    fi
fi

echo "[rootfs] Bootstrapping Debian $DEBIAN_SUITE ($DEBIAN_MIRROR) via rootless mmdebstrap..."
rm -f "$ROOTFS_TAR" "$SQUASH_OUT"

mmdebstrap \
    --mode=unshare \
    --variant=minbase \
    --arch=amd64 \
    --keyring="$KEYRING_FILE" \
    --components="main,contrib,non-free-firmware" \
    --aptopt='Acquire::ForceIPv4 "true";' \
    --aptopt='Acquire::Retries "15";' \
    --aptopt='Acquire::http::Timeout "25";' \
    --aptopt='Acquire::https::Timeout "25";' \
    --aptopt='APT::Install-Recommends "false";' \
    --aptopt='APT::Install-Suggests "false";' \
    --include="$PKG_CSV" \
    --customize-hook="bash \"$SCRIPT_DIR/rootfs_customize.sh\" \"\$1\"" \
    "$DEBIAN_SUITE" \
    "$ROOTFS_TAR" \
    "$DEBIAN_MIRROR"

echo "[rootfs] Extracting busybox binary for initramfs stage..."
rm -rf "$ROOTFS_DIR"
mkdir -p "$ROOTFS_DIR/usr/bin" "$ROOTFS_DIR/bin"
BUSYBOX_MEMBER="$(tar -tf "$ROOTFS_TAR" | grep -E '^\.?/?(usr/)?bin/busybox$' | head -n1)"
if [ -z "$BUSYBOX_MEMBER" ]; then
    echo "ERROR: busybox binary not found inside $ROOTFS_TAR" >&2
    exit 1
fi
tar -xf "$ROOTFS_TAR" -C "$ROOTFS_DIR" "$BUSYBOX_MEMBER"

echo "[rootfs] Compressing rootfs tarball into SquashFS (zstd)..."
sqfstar -comp zstd -Xcompression-level 15 -b 1M "$SQUASH_OUT" < "$ROOTFS_TAR"

rm -f "$ROOTFS_TAR"
ls -lh "$SQUASH_OUT"
echo "[rootfs] Rootfs build complete!"
