#!/usr/bin/env python3
"""Generate Neo-Brutalist / Bauhaus 1920x1080 PNG wallpapers for My-OS."""
import argparse
import json
import math
import os
import struct
import zlib

DEFAULT_PALETTES = {
    "bauhaus-paper": {"bg": "#EAE5D7", "surface": "#F6F2E8", "grid": "#DAD4C6", "ink": "#121212", "primary": "#DC3B26", "accent": "#E6A817", "secondary": "#1E50B5", "is_dark": False},
    "obsidian-deck": {"bg": "#141413", "surface": "#1D1D1B", "grid": "#242420", "ink": "#F2EDE2", "primary": "#FF4326", "accent": "#E6A817", "secondary": "#4B82E8", "is_dark": True},
    "swiss-signal": {"bg": "#F4F4F0", "surface": "#FFFFFF", "grid": "#DDDDD5", "ink": "#0B0B0B", "primary": "#FF2E00", "accent": "#FF2E00", "secondary": "#0047BB", "is_dark": False},
    "phosphor-mono": {"bg": "#131613", "surface": "#1B1F1B", "grid": "#202620", "ink": "#D8E2D5", "primary": "#F0A500", "accent": "#52D66A", "secondary": "#4CB8A8", "is_dark": True},
    "cobalt-blueprint": {"bg": "#0F1D36", "surface": "#16294B", "grid": "#1B325B", "ink": "#F2F6FA", "primary": "#FF4A2B", "accent": "#F5B700", "secondary": "#3AC5E6", "is_dark": True},
    "terracotta-clay": {"bg": "#E6D7C6", "surface": "#F4EBDF", "grid": "#D3BEA8", "ink": "#1A130F", "primary": "#C84B31", "accent": "#D99B26", "secondary": "#3D6B52", "is_dark": False},
    "concrete-red": {"bg": "#D4D3CE", "surface": "#EAE9E4", "grid": "#C0BFB9", "ink": "#0D0D0D", "primary": "#D91E18", "accent": "#E8B000", "secondary": "#1A1A1A", "is_dark": False},
    "graphite-amber": {"bg": "#181A1E", "surface": "#22252B", "grid": "#262A31", "ink": "#EDEAE2", "primary": "#E05A47", "accent": "#FF9F1C", "secondary": "#5E81AC", "is_dark": True},
}


def hex_rgb(s: str) -> tuple[int, int, int]:
    s = s.lstrip("#")
    return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)


class Canvas:
    def __init__(self, width: int, height: int, bg: tuple[int, int, int]) -> None:
        self.w = width
        self.h = height
        self.buf = bytearray(bytes(bg) * (width * height))

    def blend_px(self, x: int, y: int, col: tuple[int, int, int], alpha: float) -> None:
        if 0 <= x < self.w and 0 <= y < self.h and alpha > 0.0:
            i = (y * self.w + x) * 3
            inv = 1.0 - alpha
            self.buf[i] = int(self.buf[i] * inv + col[0] * alpha + 0.5)
            self.buf[i + 1] = int(self.buf[i + 1] * inv + col[1] * alpha + 0.5)
            self.buf[i + 2] = int(self.buf[i + 2] * inv + col[2] * alpha + 0.5)

    def fill_rect(self, x0: int, y0: int, w: int, h: int, col: tuple[int, int, int]) -> None:
        x1, y1 = max(0, x0), max(0, y0)
        x2, y2 = min(self.w, x0 + w), min(self.h, y0 + h)
        if x1 >= x2 or y1 >= y2:
            return
        row = bytes(col) * (x2 - x1)
        stride = self.w * 3
        for y in range(y1, y2):
            off = y * stride + x1 * 3
            self.buf[off : off + len(row)] = row

    def stroke_rect(self, x0: int, y0: int, w: int, h: int, bw: int, col: tuple[int, int, int]) -> None:
        self.fill_rect(x0, y0, w, bw, col)
        self.fill_rect(x0, y0 + h - bw, w, bw, col)
        self.fill_rect(x0, y0, bw, h, col)
        self.fill_rect(x0 + w - bw, y0, bw, h, col)

    def neo_block(self, x: int, y: int, w: int, h: int, fill, border_col, shadow_col, border: int = 3, shadow: int = 10) -> None:
        if shadow > 0:
            self.fill_rect(x + shadow, y + shadow, w, h, shadow_col)
        self.fill_rect(x, y, w, h, fill)
        if border > 0:
            self.stroke_rect(x, y, w, h, border, border_col)

    def fill_circle(self, cx: float, cy: float, radius: float, col: tuple[int, int, int]) -> None:
        x1, x2 = max(0, int(math.floor(cx - radius - 1))), min(self.w - 1, int(math.ceil(cx + radius + 1)))
        y1, y2 = max(0, int(math.floor(cy - radius - 1))), min(self.h - 1, int(math.ceil(cy + radius + 1)))
        for y in range(y1, y2 + 1):
            dy = y + 0.5 - cy
            for x in range(x1, x2 + 1):
                dist = math.hypot(x + 0.5 - cx, dy)
                if dist <= radius - 0.5:
                    i = (y * self.w + x) * 3
                    self.buf[i : i + 3] = bytes(col)
                elif dist < radius + 0.5:
                    self.blend_px(x, y, col, radius + 0.5 - dist)

    def fill_ring(self, cx: float, cy: float, radius: float, thickness: float, col: tuple[int, int, int]) -> None:
        outer = radius + thickness * 0.5
        inner = max(0.0, radius - thickness * 0.5)
        x1, x2 = max(0, int(math.floor(cx - outer - 1))), min(self.w - 1, int(math.ceil(cx + outer + 1)))
        y1, y2 = max(0, int(math.floor(cy - outer - 1))), min(self.h - 1, int(math.ceil(cy + outer + 1)))
        for y in range(y1, y2 + 1):
            dy = y + 0.5 - cy
            for x in range(x1, x2 + 1):
                dist = math.hypot(x + 0.5 - cx, dy)
                alpha = min(max(0.0, min(1.0, outer + 0.5 - dist)), max(0.0, min(1.0, dist - (inner - 0.5))))
                if alpha > 0.0:
                    self.blend_px(x, y, col, alpha)

    def diag_band(self, x0: float, y0: float, x1: float, y1: float, half_w: float, col: tuple[int, int, int]) -> None:
        vx, vy = x1 - x0, y1 - y0
        length = math.hypot(vx, vy)
        if length == 0:
            return
        ux, uy = vx / length, vy / length
        nx, ny = -uy, ux
        min_x, max_x = max(0, int(math.floor(min(x0, x1) - half_w - 2))), min(self.w - 1, int(math.ceil(max(x0, x1) + half_w + 2)))
        min_y, max_y = max(0, int(math.floor(min(y0, y1) - half_w - 2))), min(self.h - 1, int(math.ceil(max(y0, y1) + half_w + 2)))
        for y in range(min_y, max_y + 1):
            py = y + 0.5 - y0
            for x in range(min_x, max_x + 1):
                px = x + 0.5 - x0
                proj = px * ux + py * uy
                perp = abs(px * nx + py * ny)
                if 0.0 <= proj <= length:
                    if perp <= half_w - 0.5:
                        i = (y * self.w + x) * 3
                        self.buf[i : i + 3] = bytes(col)
                    elif perp < half_w + 0.5:
                        self.blend_px(x, y, col, half_w + 0.5 - perp)


def load_style(style_name: str) -> dict:
    styles_path = "/usr/share/myos/styles.json"
    if os.path.exists(styles_path):
        with open(styles_path, "r", encoding="utf-8") as f:
            data = json.load(f)
        if style_name in data:
            return data[style_name]
    return DEFAULT_PALETTES.get(style_name, DEFAULT_PALETTES["bauhaus-paper"])


def write_png(path: str, style_name: str = "bauhaus-paper", width: int = 1920, height: int = 1080) -> None:
    st = load_style(style_name)
    bg = hex_rgb(st["bg"])
    paper = hex_rgb(st["surface"])
    stone = hex_rgb(st["grid"])
    ink = hex_rgb(st["ink"])
    primary = hex_rgb(st["primary"])
    accent = hex_rgb(st["accent"])
    secondary = hex_rgb(st["secondary"])
    shadow_col = (8, 8, 8) if st.get("is_dark") else ink
    border_col = ink

    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    c = Canvas(width, height, bg)

    # Drafting crosshairs (tight blueprint grid on blueprint/phosphor, wider on others)
    step = 96 if style_name in ("cobalt-blueprint", "phosphor-mono", "swiss-signal") else 120
    for gy in range(step, height - 60, step):
        for gx in range(step, width - 60, step):
            if style_name == "cobalt-blueprint":
                c.fill_rect(gx - 5, gy, 11, 1, stone)
                c.fill_rect(gx, gy - 5, 1, 11, stone)
            else:
                c.fill_rect(gx - 3, gy, 7, 1, stone)
                c.fill_rect(gx, gy - 3, 1, 7, stone)

    axis_x = 1320
    axis_y = 420
    c.fill_rect(0, axis_y, width, 2, border_col)
    c.fill_rect(axis_x, 0, 2, height, border_col)
    for i, ty in enumerate(range(140, 860, 20)):
        tick_w = 14 if i % 5 == 0 else 7
        c.fill_rect(axis_x - tick_w, ty, tick_w, 2 if i % 5 == 0 else 1, border_col)

    if style_name in ("swiss-signal", "concrete-red", "cobalt-blueprint"):
        # Constructivist stacked columns + precision reticle composition
        c.neo_block(1210, 180, 220, 440, paper, border_col, shadow_col, border=3, shadow=12)
        c.neo_block(1360, 260, 290, 140, primary, border_col, shadow_col, border=3, shadow=10)
        c.neo_block(1260, 520, 360, 96, secondary, border_col, shadow_col, border=3, shadow=10)
        c.fill_circle(1470, 420, 110, accent)
        c.fill_ring(1470, 420, 110, 3.2, border_col)
        c.fill_ring(1470, 420, 54, 3.0, border_col)
        c.diag_band(1140, 740, 1660, 220, 10, border_col)
    else:
        # Classic Bauhaus orb + diagonal beam composition
        c.fill_circle(1476, 434, 178, shadow_col)
        c.fill_circle(1464, 422, 178, primary)
        c.fill_ring(1464, 422, 177, 3.2, border_col)
        c.diag_band(1162, 742, 1662, 242, 24, shadow_col)
        c.diag_band(1170, 750, 1670, 250, 24, border_col)
        c.diag_band(1170, 750, 1670, 250, 16, paper)
        c.diag_band(1160, 740, 1660, 240, 9, border_col)
        c.neo_block(1235, 210, 118, 280, secondary, border_col, shadow_col, border=3, shadow=10)
        c.neo_block(1320, 560, 340, 88, accent, border_col, shadow_col, border=3, shadow=10)
        c.neo_block(1490, 225, 130, 130, paper, border_col, shadow_col, border=3, shadow=10)
        c.fill_circle(1555, 290, 24, border_col)
        c.fill_ring(1464, 422, 92, 3.5, paper)

    for idx, col in enumerate((border_col, primary, accent, secondary, paper)):
        c.neo_block(144 + idx * 34, height - 134, 24, 16, col, border_col, shadow_col, border=2, shadow=3)

    stride = width * 3
    rows = bytearray()
    for y in range(height):
        rows.append(0)
        off = y * stride
        rows.extend(c.buf[off : off + stride])

    def chunk(tag: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    idat = zlib.compress(bytes(rows), level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b""))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("output", nargs="?", default="wallpaper.png")
    parser.add_argument("--style", default="bauhaus-paper")
    args = parser.parse_args()
    write_png(args.output, args.style, 1920, 1080)
    print(f"Generated {args.output} ({args.style})")
