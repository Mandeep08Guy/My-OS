#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$HOME/mandeep-os-build}"
KERNEL_VERSION="${KERNEL_VERSION:-6.18.66}"
JOBS="${KERNEL_JOBS:-4}"

SRC_DIR="$BUILD_ROOT/src"
KSRC="$SRC_DIR/linux-$KERNEL_VERSION"
KBUILD="$BUILD_ROOT/kernel-build"
KMOD_OUT="$BUILD_ROOT/kernel-modules"
OUT_DIR="$BUILD_ROOT/out"

mkdir -p "$SRC_DIR" "$KBUILD" "$KMOD_OUT" "$OUT_DIR"

if [ ! -d "$KSRC" ]; then
    TARBALL="$SRC_DIR/linux-$KERNEL_VERSION.tar.xz"
    if [ ! -f "$TARBALL" ]; then
        MAJOR="${KERNEL_VERSION%%.*}"
        URL="https://cdn.kernel.org/pub/linux/kernel/v${MAJOR}.x/linux-${KERNEL_VERSION}.tar.xz"
        echo "[kernel] Downloading $URL..."
        wget -c -q --show-progress "$URL" -O "$TARBALL"
    fi
    echo "[kernel] Extracting $TARBALL..."
    tar -xf "$TARBALL" -C "$SRC_DIR"
fi

CFG_TMP="$BUILD_ROOT/mandeep_x86_64.config"
tr -d '\r' < "$PROJECT_DIR/kernel/mandeep_x86_64.config" > "$CFG_TMP"

echo "[kernel] Generating base x86_64_defconfig..."
make -C "$KSRC" O="$KBUILD" x86_64_defconfig

echo "[kernel] Merging custom Mandeep OS kernel fragment..."
"$KSRC/scripts/kconfig/merge_config.sh" -m -O "$KBUILD" "$KBUILD/.config" "$CFG_TMP"
make -C "$KSRC" O="$KBUILD" olddefconfig

echo "[kernel] Verifying required kernel config symbols..."
for sym in \
    CONFIG_EFI_STUB=y \
    CONFIG_SQUASHFS=y \
    CONFIG_OVERLAY_FS=y \
    CONFIG_DEVTMPFS=y \
    CONFIG_USB_XHCI_HCD=y \
    CONFIG_USB_STORAGE=y \
    CONFIG_BLK_DEV_NVME=y \
    CONFIG_DRM=y \
    CONFIG_DRM_SIMPLEDRM=y \
    CONFIG_FW_LOADER_COMPRESS_ZSTD=y \
    CONFIG_USER_NS=y \
    CONFIG_SECCOMP=y
do
    if ! grep -q "^${sym}$" "$KBUILD/.config"; then
        echo "ERROR: Missing expected kernel option: $sym" >&2
        grep "^${sym%%=*}" "$KBUILD/.config" || true
        exit 1
    fi
done

echo "[kernel] Compiling bzImage and modules with -j${JOBS}..."
make -C "$KSRC" O="$KBUILD" -j"$JOBS" bzImage modules

echo "[kernel] Installing modules into $KMOD_OUT..."
rm -rf "$KMOD_OUT"
mkdir -p "$KMOD_OUT"
make -C "$KSRC" O="$KBUILD" INSTALL_MOD_PATH="$KMOD_OUT" INSTALL_MOD_STRIP=1 modules_install

cp "$KBUILD/arch/x86/boot/bzImage" "$OUT_DIR/vmlinuz-mandeep"
cp "$KBUILD/.config" "$OUT_DIR/kernel.config"
ls -lh "$OUT_DIR/vmlinuz-mandeep"
echo "[kernel] Kernel build complete!"
