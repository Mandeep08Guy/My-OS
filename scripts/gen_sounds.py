#!/usr/bin/env python3
"""Generate Neo-Brutalist geometric PCM notification & indicator sounds (.wav) at rootfs build."""
import math
import os
import struct
import sys
import wave

SR = 44100


def write_wav(path: str, samples: list[float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "w") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        buf = bytearray()
        for s in samples:
            val = max(-32767, min(32767, int(s * 32767)))
            buf.extend(struct.pack("<h", val))
        wf.writeframes(bytes(buf))


def tone(freq: float, dur: float, amp: float = 0.32, shape: str = "tri", decay: float = 10.0) -> list[float]:
    n = int(SR * dur)
    out = []
    attack = max(1, int(SR * 0.006))
    for i in range(n):
        t = i / SR
        ph = 2.0 * math.pi * freq * t
        if shape == "sq":
            w = 1.0 if math.sin(ph) >= 0 else -1.0
        elif shape == "tri":
            w = (2.0 / math.pi) * math.asin(math.sin(ph))
        else:
            w = math.sin(ph)
        env = min(1.0, i / attack) * math.exp(-decay * t)
        out.append(w * amp * env)
    return out


def mix(seqs: list[tuple[int, list[float]]]) -> list[float]:
    total = max((off + len(seq) for off, seq in seqs), default=0)
    out = [0.0] * total
    for off, seq in seqs:
        for i, v in enumerate(seq):
            out[off + i] = max(-0.95, min(0.95, out[off + i] + v))
    return out


if __name__ == "__main__":
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/myos/sounds"
    os.makedirs(out_dir, exist_ok=True)

    # 1. Notification: crisp Bauhaus two-note chime (E5 -> G#5)
    write_wav(os.path.join(out_dir, "notif.wav"), mix([
        (0, tone(659.25, 0.14, 0.28, "sine", 14.0)),
        (int(SR * 0.085), tone(830.61, 0.20, 0.26, "sine", 11.0)),
    ]))
    # 2. Error: unmistakable low dual buzz (A3 -> F3)
    write_wav(os.path.join(out_dir, "error.wav"), mix([
        (0, tone(220.0, 0.14, 0.28, "sq", 14.0)),
        (int(SR * 0.11), tone(174.61, 0.22, 0.28, "sq", 11.0)),
    ]))
    # 3. Interrupt / Destructive Alert: sharp downward interval (C5 -> F#4)
    write_wav(os.path.join(out_dir, "interrupt.wav"), mix([
        (0, tone(523.25, 0.09, 0.28, "tri", 18.0)),
        (int(SR * 0.07), tone(369.99, 0.15, 0.30, "tri", 14.0)),
    ]))
    # 4. Unlocked / Authenticated: bright ascending architectural triad (C5 -> E5 -> G5)
    write_wav(os.path.join(out_dir, "unlocked.wav"), mix([
        (0, tone(523.25, 0.11, 0.24, "sine", 15.0)),
        (int(SR * 0.075), tone(659.25, 0.12, 0.26, "sine", 14.0)),
        (int(SR * 0.15), tone(783.99, 0.24, 0.28, "sine", 9.0)),
    ]))
    # 5. Locked: tactile descending settle (G4 -> C4)
    write_wav(os.path.join(out_dir, "locked.wav"), mix([
        (0, tone(392.00, 0.10, 0.24, "tri", 16.0)),
        (int(SR * 0.08), tone(261.63, 0.18, 0.24, "sine", 12.0)),
    ]))
    # 6. Startup: subtle warm chord resolve (C4 + E4 + G4 + B4)
    write_wav(os.path.join(out_dir, "startup.wav"), mix([
        (0, tone(261.63, 0.42, 0.18, "sine", 5.5)),
        (int(SR * 0.06), tone(329.63, 0.40, 0.18, "sine", 5.5)),
        (int(SR * 0.12), tone(392.00, 0.42, 0.18, "sine", 5.5)),
        (int(SR * 0.19), tone(493.88, 0.48, 0.18, "sine", 4.8)),
    ]))
    # 7. Capture / Camera Shutter: short crisp double click
    write_wav(os.path.join(out_dir, "capture.wav"), mix([
        (0, tone(1400.0, 0.035, 0.26, "tri", 48.0)),
        (int(SR * 0.045), tone(980.0, 0.045, 0.22, "tri", 40.0)),
    ]))
    # 8. Toggle / Click: clean minimal pip
    write_wav(os.path.join(out_dir, "toggle.wav"), tone(720.0, 0.045, 0.18, "sine", 42.0))
