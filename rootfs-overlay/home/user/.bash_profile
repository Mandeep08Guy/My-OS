[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"

# Automatically start X11 on tty1 login (per-user log avoids multi-user /tmp collision)
if [ -z "${DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    exec startx >"/tmp/xorg-${USER:-$(id -u)}.log" 2>&1
fi
