#!/bin/sh
export XDG_CURRENT_DESKTOP=Openbox
export XDG_SESSION_TYPE=x11
export QT_QPA_PLATFORMTHEME=gtk3
export NO_AT_BRIDGE=1

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-launch >/dev/null 2>&1; then
    eval "$(dbus-launch --sh-syntax --exit-with-session)"
fi

command -v dbus-update-activation-environment >/dev/null 2>&1 && \
    dbus-update-activation-environment --systemd DISPLAY XAUTHORITY XDG_CURRENT_DESKTOP >/dev/null 2>&1 || true

# Ensure radios are not soft-blocked and cursor is crisp
rfkill unblock all >/dev/null 2>&1 &
xsetroot -cursor_name left_ptr 2>/dev/null || true

# Sync GTK/XSETTINGS dark/light theme quickly (blocking only on uninitialized home)
if command -v myos-style >/dev/null 2>&1; then
    if [ -f "$HOME/.config/tint2/topbar.conf" ] && [ -f "$HOME/.themes/MyOSActive/openbox-3/themerc" ]; then
        myos-style sync >/dev/null 2>&1 &
    else
        myos-style sync >/dev/null 2>&1 || true
    fi
fi
if command -v xsettingsd >/dev/null 2>&1 && [ -f "$HOME/.xsettingsd" ]; then
    xsettingsd -c "$HOME/.xsettingsd" >/dev/null 2>&1 &
fi
[ -f "$HOME/.Xresources" ] && xrdb -merge "$HOME/.Xresources" >/dev/null 2>&1 || true

# Apply active wallpaper or Desktop Icons layer cleanly without root pixmap races
WALLPAPER="$HOME/.config/myos/wallpaper.png"
[ -f "$WALLPAPER" ] || WALLPAPER="/usr/share/myos/wallpaper.png"
DESKTOP_ICONS="off"
[ -f "$HOME/.config/myos/desktop_icons" ] && DESKTOP_ICONS="$(cat "$HOME/.config/myos/desktop_icons")"
if [ "$DESKTOP_ICONS" = "on" ] && [ -x /usr/local/bin/myos-desktop ]; then
    mkdir -p "$HOME/Desktop"
    feh --no-fehbg --bg-fill "$WALLPAPER" &
    /usr/local/bin/myos-desktop >/dev/null 2>&1 &
else
    feh --no-fehbg --bg-fill "$WALLPAPER" &
fi

# Require Neo-Brutalist login screen before entering desktop (unless disabled in Settings, always enforced after guest/switch)
BOOT_AUTH="on"
[ -f "$HOME/.config/myos/boot_auth" ] && BOOT_AUTH="$(cat "$HOME/.config/myos/boot_auth")"
ME_USER="$(id -un 2>/dev/null || echo user)"
if [ -f "/run/myos_force_auth_${ME_USER}" ]; then
    BOOT_AUTH="on"
fi
if [ "$BOOT_AUTH" != "off" ] && [ "$ME_USER" != "guest" ] && [ -x /usr/local/bin/myos-lock ]; then
    if ! /usr/local/bin/myos-lock --boot; then
        exit 0
    fi
fi

# Compositor (damage off prevents transparent ARGB redraw artifacts)
picom --config "$HOME/.config/picom/picom.conf" -b

# Top Instrument Bar + Floating Bauhaus Dock
tint2 -c "$HOME/.config/tint2/topbar.conf" &
DOCK_MODE="bottom"
[ -f "$HOME/.config/myos/dock" ] && DOCK_MODE="$(cat "$HOME/.config/myos/dock")"
[ "$DOCK_MODE" != "none" ] && tint2 -c "$HOME/.config/tint2/dock.conf" &

# Notification daemon, clipboard watcher, polkit, tap-release Super launcher & idle lock/sleep
dunst -conf "$HOME/.config/dunst/dunstrc" &
myos-clipd &
lxpolkit &
command -v xcape >/dev/null 2>&1 && xcape -e 'Super_L=Alt_L|F1' &
command -v xss-lock >/dev/null 2>&1 && xss-lock --transfer-sleep-lock -- /usr/local/bin/myos-lock &
myos-input-apply >/dev/null 2>&1 &
[ -f "$HOME/.config/myos/mic_mute" ] && [ "$(cat "$HOME/.config/myos/mic_mute")" = "1" ] && wpctl set-mute @DEFAULT_AUDIO_SOURCE@ 1 >/dev/null 2>&1 || true
myos-osd night apply >/dev/null 2>&1 &
myos-idled >/dev/null 2>&1 &
(sleep 0.4 && myos-sound startup) &

# Live USB shows "Try Live / Install to Storage" welcome chooser; installed boots run configured startup apps
WEL_STAMP="/tmp/.myos_welcome_${ME_USER}"
if ( [ -f /run/live/medium/live/filesystem.squashfs ] || [ -s /run/live/medium_dev ] ) && [ ! -f "$WEL_STAMP" ] && [ -x /usr/local/bin/myos-welcome ]; then
    (sleep 0.4 && touch "$WEL_STAMP" && myos-welcome) &
fi
[ -x /usr/local/bin/myos-autostart ] && (sleep 0.5 && /usr/local/bin/myos-autostart) &

exec openbox-session
