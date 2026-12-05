#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== [1/4] Building Custom Light Linux Kernel ==="
bash "$SCRIPT_DIR/scripts/01_build_kernel.sh"

echo "=== [2/4] Building Minimal Debian Rootfs + Chromium + My-OS UI ==="
bash "$SCRIPT_DIR/scripts/02_build_rootfs.sh"

echo "=== [3/4] Building Custom Initramfs ==="
bash "$SCRIPT_DIR/scripts/03_build_initramfs.sh"

echo "=== [4/4] Packaging Bootable Hybrid USB ISO ==="
bash "$SCRIPT_DIR/scripts/04_build_iso.sh"

echo ""
echo "Build finished! Output ISO: $SCRIPT_DIR/dist/My-OS-x86_64.iso"
echo "Test in QEMU (UEFI): bash \"$SCRIPT_DIR/scripts/run_qemu.sh\""
