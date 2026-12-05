#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_ROOT="${BUILD_ROOT:-$HOME/mandeep-os-build}"

ROOTFS_DIR="$BUILD_ROOT/rootfs"
INITRD_STAGE="$BUILD_ROOT/initramfs-stage"
OUT_DIR="$BUILD_ROOT/out"

mkdir -p "$OUT_DIR"
rm -rf "$INITRD_STAGE"
mkdir -p "$INITRD_STAGE"/{bin,sbin,etc,proc,sys,dev,run,mnt/iso,mnt/ro,mnt/rw,mnt/ram,mnt/root,usr/bin,usr/sbin}

BUSYBOX_BIN="$ROOTFS_DIR/bin/busybox"
if [ ! -x "$BUSYBOX_BIN" ]; then
    BUSYBOX_BIN="$ROOTFS_DIR/usr/bin/busybox"
fi
if [ ! -x "$BUSYBOX_BIN" ]; then
    echo "ERROR: busybox binary not found inside $ROOTFS_DIR" >&2
    exit 1
fi

cp "$BUSYBOX_BIN" "$INITRD_STAGE/bin/busybox"
chmod 0755 "$INITRD_STAGE/bin/busybox"

# If dynamically linked, also copy required shared libraries into initramfs
if ldd "$BUSYBOX_BIN" >/dev/null 2>&1; then
    mkdir -p "$INITRD_STAGE/lib" "$INITRD_STAGE/lib64" "$INITRD_STAGE/lib/x86_64-linux-gnu"
    ldd "$BUSYBOX_BIN" | awk '/=> \// {print $3} /^\t\// {print $1}' | while read -r lib; do
        [ -f "$ROOTFS_DIR$lib" ] && cp -L "$ROOTFS_DIR$lib" "$INITRD_STAGE$lib" 2>/dev/null || true
    done
    if [ -e "$ROOTFS_DIR/lib64/ld-linux-x86-64.so.2" ]; then
        cp -L "$ROOTFS_DIR/lib64/ld-linux-x86-64.so.2" "$INITRD_STAGE/lib64/ld-linux-x86-64.so.2"
    fi
fi

# Symlink BusyBox applets needed by early init
for cmd in sh ash mount umount mkdir rmdir cp mv rm ln ls cat echo sleep grep awk sed cut tr test [ [[ switch_root mountpoint dmesg uname chmod chown mknod findfs; do
    ln -sf busybox "$INITRD_STAGE/bin/$cmd"
done
for cmd in switch_root modprobe; do
    ln -sf ../bin/busybox "$INITRD_STAGE/sbin/$cmd"
done

tr -d '\r' < "$PROJECT_DIR/initramfs/init" > "$INITRD_STAGE/init"
chmod 0755 "$INITRD_STAGE/init"

echo "[initramfs] Packing $OUT_DIR/initrd-mandeep.img..."
(
    cd "$INITRD_STAGE"
    fakeroot sh -c '
        mknod -m 0622 dev/console c 5 1 2>/dev/null || true
        mknod -m 0666 dev/null c 1 3 2>/dev/null || true
        mknod -m 0666 dev/zero c 1 5 2>/dev/null || true
        find . -print0 | cpio --null -o -H newc --quiet | zstd -19 -T0 -q > "'"$OUT_DIR/initrd-mandeep.img"'"
    '
)

ls -lh "$OUT_DIR/initrd-mandeep.img"
echo "[initramfs] Done."
