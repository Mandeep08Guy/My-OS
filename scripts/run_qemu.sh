#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ISO_PATH="${ISO_PATH:-$PROJECT_DIR/dist/My-OS-x86_64.iso}"
MODE="${QEMU_MODE:-uefi}"
MEM="${QEMU_MEM:-1536}"
SMP="${QEMU_SMP:-2}"
HEADLESS="${QEMU_HEADLESS:-0}"

if [ ! -f "$ISO_PATH" ]; then
    echo "ERROR: ISO not found at $ISO_PATH. Run ./build.sh first." >&2
    exit 1
fi

ACCEL_ARGS=()
if [ -w /dev/kvm ]; then
    ACCEL_ARGS=(-enable-kvm -cpu host)
else
    ACCEL_ARGS=(-cpu max)
fi

FIRMWARE_ARGS=()
if [ "$MODE" = "uefi" ]; then
    OVMF_CODE="/usr/share/OVMF/OVMF_CODE_4M.fd"
    if [ ! -f "$OVMF_CODE" ]; then
        echo "ERROR: $OVMF_CODE not found (install ovmf)." >&2
        exit 1
    fi
    FIRMWARE_ARGS=(-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE")
fi

DISPLAY_ARGS=(-vga std)
if [ "$HEADLESS" = "1" ]; then
    DISPLAY_ARGS+=(-display none)
else
    DISPLAY_ARGS+=(-display gtk)
fi

exec qemu-system-x86_64 \
    "${ACCEL_ARGS[@]}" \
    "${FIRMWARE_ARGS[@]}" \
    -m "$MEM" \
    -smp "$SMP" \
    -boot d \
    -cdrom "$ISO_PATH" \
    -netdev user,id=net0 \
    -device e1000,netdev=net0 \
    -device qemu-xhci \
    -device usb-tablet \
    "${DISPLAY_ARGS[@]}" \
    "$@"
