#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$HOME/mandeep-os-build}"

OUT_DIR="$BUILD_ROOT/out"
ISO_STAGE="$BUILD_ROOT/iso-stage"
DIST_DIR="$PROJECT_DIR/dist"
ISO_PATH="$DIST_DIR/My-OS-x86_64.iso"

KERNEL_BIN="$OUT_DIR/vmlinuz-mandeep"
INITRD_BIN="$OUT_DIR/initrd-mandeep.img"
for req in "$KERNEL_BIN" "$INITRD_BIN" "$OUT_DIR/filesystem.squashfs"; do
    if [ ! -f "$req" ]; then
        echo "ERROR: Missing build artifact: $req" >&2
        exit 1
    fi
done

mkdir -p "$DIST_DIR"
rm -rf "$ISO_STAGE"
mkdir -p "$ISO_STAGE/live" "$ISO_STAGE/boot/grub/fonts"
if [ -f /usr/share/grub/unicode.pf2 ]; then
    cp /usr/share/grub/unicode.pf2 "$ISO_STAGE/boot/grub/fonts/unicode.pf2"
fi

echo "[iso] Staging kernel, initramfs, and root squashfs..."
cp "$KERNEL_BIN" "$ISO_STAGE/live/vmlinuz"
cp "$INITRD_BIN" "$ISO_STAGE/live/initrd.img"
cp "$OUT_DIR/filesystem.squashfs" "$ISO_STAGE/live/filesystem.squashfs"
printf "My-OS 1.0 (x86_64)\n" > "$ISO_STAGE/live/my-os.marker"

cat > "$ISO_STAGE/boot/grub/grub.cfg" << 'EOF'
set timeout=5
set default=0

insmod all_video
insmod gfxterm
if loadfont /boot/grub/fonts/unicode.pf2; then
    set gfxmode=auto
    terminal_output gfxterm
else
    terminal_output console
fi

set menu_color_normal=light-gray/black
set menu_color_highlight=black/light-gray

menuentry "My-OS 1.0 (Live Session)" {
    linux /live/vmlinuz quiet loglevel=3
    initrd /live/initrd.img
}

menuentry "My-OS 1.0 (Copy to RAM - faster, USB removable)" {
    linux /live/vmlinuz toram quiet loglevel=3
    initrd /live/initrd.img
}

menuentry "My-OS 1.0 (Safe Graphics & Debug Console)" {
    linux /live/vmlinuz nomodeset myos_debug loglevel=7
    initrd /live/initrd.img
}
EOF

echo "[iso] Building hybrid UEFI + BIOS bootable ISO via grub-mkrescue..."
rm -f "$ISO_PATH"
grub-mkrescue -o "$ISO_PATH" "$ISO_STAGE" -- -volid "MY_OS"

ls -lh "$ISO_PATH"
echo "[iso] Created $ISO_PATH"
