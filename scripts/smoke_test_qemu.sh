#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ISO_PATH="${ISO_PATH:-$PROJECT_DIR/dist/My-OS-x86_64.iso}"
OUT_PNG_DIR="${1:-/tmp/myos-qemu-shots}"
MODE="${QEMU_MODE:-uefi}"

mkdir -p "$OUT_PNG_DIR"
TMP_PPM_DIR="$(mktemp -d /tmp/mandeep-qemu-ppm.XXXXXX)"
MON_SOCK="/tmp/mandeep_qemu_mon.sock"
rm -f "$MON_SOCK"

ACCEL_ARGS=(-cpu max -smp 4)
if [ -w /dev/kvm ]; then
    ACCEL_ARGS=(-enable-kvm -cpu host -smp 4)
fi

FIRMWARE_ARGS=()
if [ "$MODE" = "uefi" ]; then
    FIRMWARE_ARGS=(-drive "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd")
fi

echo "[qemu-test] Starting QEMU ($MODE) for $ISO_PATH..."
qemu-system-x86_64 \
    "${ACCEL_ARGS[@]}" \
    "${FIRMWARE_ARGS[@]}" \
    -m 1536 \
    -boot d \
    -cdrom "$ISO_PATH" \
    -netdev user,id=net0 \
    -device e1000,netdev=net0 \
    -device qemu-xhci \
    -device usb-tablet \
    -vga std \
    -display none \
    -monitor "unix:$MON_SOCK,server,nowait" &
QPID=$!
trap 'kill "$QPID" 2>/dev/null || true; rm -rf "$MON_SOCK" "$TMP_PPM_DIR"' EXIT

python3 - "$MON_SOCK" "$TMP_PPM_DIR" "$OUT_PNG_DIR" << 'PY'
import os, socket, struct, sys, time, zlib

sock_path, tmp_dir, out_dir = sys.argv[1], sys.argv[2], sys.argv[3]

for _ in range(40):
    if os.path.exists(sock_path):
        break
    time.sleep(0.25)

sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
sock.settimeout(30)
sock.connect(sock_path)

def read_until_prompt(timeout: float = 20.0) -> bytes:
    buf = b""
    deadline = time.time() + timeout
    while time.time() < deadline:
        chunk = sock.recv(4096)
        if not chunk:
            break
        buf += chunk
        if b"(qemu) " in buf:
            return buf
    return buf

# Drain initial monitor banner
read_until_prompt()

def mon_cmd(cmd: str) -> bytes:
    sock.sendall((cmd + "\n").encode())
    return read_until_prompt()

def read_ppm_complete(ppm_path: str, timeout: float = 15.0):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if os.path.exists(ppm_path) and os.path.getsize(ppm_path) > 32:
            with open(ppm_path, "rb") as f:
                raw_file = f.read()
            lines = raw_file.splitlines(keepends=True)
            if len(lines) >= 3 and lines[0].strip() == b"P6":
                idx = 1
                while idx < len(lines) and lines[idx].startswith(b"#"):
                    idx += 1
                if idx + 1 < len(lines):
                    w, h = map(int, lines[idx].split())
                    maxval = int(lines[idx + 1].strip())
                    if maxval == 255:
                        hdr_len = sum(len(lines[i]) for i in range(idx + 2))
                        pixel_bytes = raw_file[hdr_len:]
                        expected = w * h * 3
                        if len(pixel_bytes) >= expected:
                            return w, h, pixel_bytes[:expected]
        time.sleep(0.2)
    raise RuntimeError(f"Timed out waiting for complete PPM data in {ppm_path}")

def ppm_to_png(ppm_path: str, png_path: str):
    w, h, data = read_ppm_complete(ppm_path)
    stride = w * 3
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(data[y * stride : (y + 1) * stride])
    assert len(raw) == h * (1 + stride)
    def chunk(tag, d):
        return struct.pack(">I", len(d)) + tag + d + struct.pack(">I", zlib.crc32(tag + d) & 0xFFFFFFFF)
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(raw), 6)
    tmp_png = os.path.join(tmp_dir, os.path.basename(png_path) + ".tmp")
    with open(tmp_png, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b""))
    with open(tmp_png, "rb") as f:
        png_bytes = f.read()
    with open(png_path, "wb") as f:
        f.write(png_bytes)

def capture_png(name: str):
    ppm = os.path.join(tmp_dir, f"{name}.ppm")
    png = os.path.join(out_dir, f"{name}.png")
    mon_cmd(f"screendump {ppm}")
    ppm_to_png(ppm, png)
    os.remove(ppm)
    print(f"Captured {png} ({os.path.getsize(png)} bytes)", flush=True)
    return png

def grab_raw_pixels(tag: str):
    ppm = os.path.join(tmp_dir, f"_probe_{tag}.ppm")
    mon_cmd(f"screendump {ppm}")
    w, h, data = read_ppm_complete(ppm)
    os.remove(ppm)
    return w, h, data

time.sleep(5)
capture_png("01_grub_or_boot")

time.sleep(25)
capture_png("02_early_boot")

# Poll up to 280s for: (1) X11 wallpaper, (2) tint2 taskbar, (3) Chromium window paint
desktop_captured = False
taskbar_captured = False
chromium_captured = False
base_sample = None
deadline = time.time() + 280

while time.time() < deadline:
    time.sleep(12)
    w, h, data = grab_raw_pixels("poll")
    sample = data[::1500]
    non_black = sum(1 for b in sample if b > 20)
    if not desktop_captured:
        if non_black > len(sample) * 0.50:
            capture_png("03_desktop")
            desktop_captured = True
            base_sample = sample
    elif not taskbar_captured:
        diff = sum(1 for a, b in zip(sample, base_sample) if abs(a - b) > 12)
        if len(sample) != len(base_sample) or diff > len(sample) * 0.03:
            capture_png("04_taskbar")
            taskbar_captured = True
            base_sample = sample
    elif not chromium_captured:
        # Wait for Chromium window frame (>20% change), then wait until startpage paints (#EAE5D7 background)
        diff = sum(1 for a, b in zip(sample, base_sample) if abs(a - b) > 12)
        if len(sample) != len(base_sample) or diff > len(sample) * 0.20:
            paint_deadline = time.time() + 130
            while time.time() < paint_deadline:
                time.sleep(5)
                pw, ph, pdata = grab_raw_pixels("paint")
                mid = pdata[len(pdata) // 4 : (len(pdata) * 3) // 4 : 1500]
                non_white = sum(1 for b in mid if b < 245)
                if non_white > len(mid) * 0.25:
                    break
            time.sleep(3)
            capture_png("05_chromium")
            chromium_captured = True
            break

if not desktop_captured:
    capture_png("03_desktop")
if not taskbar_captured:
    capture_png("04_taskbar")
if not chromium_captured:
    capture_png("05_chromium")

# Capture Quick Panel (Super+C) and Settings Studio (Super+S)
mon_cmd("sendkey meta_l-c")
time.sleep(6)
capture_png("06_quickpanel")

mon_cmd("sendkey meta_l-s")
time.sleep(6)
capture_png("07_settings")

mon_cmd("quit")
sock.close()
PY
wait "$QPID" 2>/dev/null || true
echo "[qemu-test] Screenshots saved in $OUT_PNG_DIR"
ls -lh "$OUT_PNG_DIR"
