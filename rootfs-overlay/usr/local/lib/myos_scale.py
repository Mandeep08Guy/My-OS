#!/usr/bin/env python3
"""Shared My-OS display zoom & DPI scaling helpers (100% / 125% / 150%)."""
import json
import os
import re

HOME = os.path.expanduser("~")
ACCESS_JSON = os.path.join(HOME, ".config", "myos", "access.json")


def get_scale_pct() -> int:
    try:
        with open(ACCESS_JSON, "r", encoding="utf-8") as f:
            val = int(str(json.load(f).get("text_scale", "100")).strip())
            if val in (100, 125, 150):
                return val
    except Exception:
        pass
    return 100


def get_scale() -> float:
    return get_scale_pct() / 100.0


def s_px(val: int | float, scale: float | None = None) -> int:
    s = get_scale() if scale is None else scale
    return max(1, int(round(val * s)))


def scale_css(css: str, scale: float | None = None) -> str:
    """Scale CSS pixel lengths so GTK apps enlarge smoothly at 125% / 150%."""
    s = get_scale() if scale is None else scale
    if abs(s - 1.0) < 0.01:
        return css

    def _repl(m: re.Match) -> str:
        prop = m.group(1)
        num = float(m.group(2))
        if num <= 2.0:
            return m.group(0)
        scaled = max(2, int(round(num * s)))
        return f"{prop}{scaled}px"

    return re.sub(
        r"(font-size:\s*|padding:\s*|min-width:\s*|min-height:\s*)([0-9]+(?:\.[0-9]+)?)px",
        _repl,
        css,
    )


def apply_window_scale(win, base_w: int, base_h: int, scale: float | None = None) -> None:
    """Resize a GTK window proportionally while clamping safely within monitor workarea."""
    s = get_scale() if scale is None else scale
    w, h = s_px(base_w, s), s_px(base_h, s)
    try:
        from gi.repository import Gdk
        disp = Gdk.Display.get_default()
        mon = disp.get_primary_monitor() or (disp.get_monitor(0) if disp.get_n_monitors() > 0 else None)
        if mon:
            wa = mon.get_workarea()
            w = min(w, max(320, wa.width - 24))
            h = min(h, max(240, wa.height - 24))
    except Exception:
        pass
    win.set_default_size(w, h)
