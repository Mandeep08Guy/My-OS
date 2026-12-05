#!/usr/bin/env bash
set -euo pipefail

ROOTFS="$1"
: "${PROJECT_DIR:?PROJECT_DIR must be set}"
: "${BUILD_ROOT:?BUILD_ROOT must be set}"

echo "[rootfs-hook] Configuring locales and system identity..."
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' "$ROOTFS/etc/locale.gen"
echo 'LANG=en_US.UTF-8' > "$ROOTFS/etc/default/locale"
chroot "$ROOTFS" locale-gen

echo "127.0.0.1 localhost" > "$ROOTFS/etc/hosts"
echo "127.0.1.1 my-os" >> "$ROOTFS/etc/hosts"

# Create primary user (UID 1000) with default live password 'user'
if ! chroot "$ROOTFS" id user >/dev/null 2>&1; then
    chroot "$ROOTFS" useradd -m -u 1000 -s /bin/bash -G sudo,audio,video,netdev,plugdev,render user
fi
chroot "$ROOTFS" usermod -aG bluetooth user 2>/dev/null || true
echo "user:user" | chroot "$ROOTFS" chpasswd
echo "root:myos" | chroot "$ROOTFS" chpasswd

echo "[rootfs-hook] Applying My-OS overlay..."
cp -r --no-preserve=ownership "$PROJECT_DIR/rootfs-overlay/." "$ROOTFS/"
mkdir -p "$ROOTFS/etc/skel"
cp -a --no-preserve=ownership "$PROJECT_DIR/rootfs-overlay/home/user/." "$ROOTFS/etc/skel/"
cp -f "$PROJECT_DIR/scripts/gen_wallpaper.py" "$ROOTFS/usr/share/myos/gen_wallpaper.py"

# Ensure Unix LF line endings on overlaid scripts and configs
find "$ROOTFS/home/user" "$ROOTFS/etc/skel" "$ROOTFS/usr/local/bin" "$ROOTFS/usr/local/lib" "$ROOTFS/etc/systemd" "$ROOTFS/etc/sysctl.d" "$ROOTFS/etc/sudoers.d" "$ROOTFS/etc/polkit-1" "$ROOTFS/usr/share/polkit-1" "$ROOTFS/etc/udev" "$ROOTFS/etc/X11" "$ROOTFS/etc/xdg" "$ROOTFS/usr/share/myos" "$ROOTFS/usr/share/themes" "$ROOTFS/usr/share/applications" "$ROOTFS/usr/share/file-manager" "$ROOTFS/usr/share/xdg-desktop-portal" \
    -type f \( -name "*.sh" -o -name "*.py" -o -name "*.conf" -o -name "*.rules" -o -name "*.policy" -o -name "*.xml" -o -name "*.rasi" -o -name "*.ini" -o -name "*.css" -o -name "*.html" -o -name "*.svg" -o -name "*.json" -o -name "*.list" -o -name "*.desktop" -o -name "*rc" -o -name "themerc" -o -name "*.xbm" -o -name ".bashrc" -o -name ".bash_profile" -o -name ".xinitrc" -o -name ".xsettingsd" -o -name ".gtkrc-2.0" -o -path "*/usr/local/bin/*" -o -path "*/usr/local/lib/*" -o -path "*/etc/sudoers.d/*" \) \
    -exec sed -i 's/\r$//' {} + 2>/dev/null || true

sed -i 's/\r$//' "$ROOTFS/etc/os-release" "$ROOTFS/etc/hostname" "$ROOTFS/etc/issue"

chown -R 0:0 "$ROOTFS/etc/sudoers.d" "$ROOTFS/etc/polkit-1" "$ROOTFS/usr/share/polkit-1" "$ROOTFS/etc/udev" "$ROOTFS/etc/systemd" "$ROOTFS/etc/sysctl.d" "$ROOTFS/etc/X11" "$ROOTFS/etc/xdg" "$ROOTFS/usr/local" "$ROOTFS/usr/share/myos" "$ROOTFS/usr/share/themes" "$ROOTFS/usr/share/applications" "$ROOTFS/usr/share/file-manager" "$ROOTFS/usr/share/xdg-desktop-portal"
chown 0:0 "$ROOTFS" "$ROOTFS/usr" "$ROOTFS/etc/os-release" "$ROOTFS/etc/hostname" "$ROOTFS/etc/issue"
chmod 0755 "$ROOTFS" "$ROOTFS/usr" "$ROOTFS/usr/local" "$ROOTFS/usr/local/bin" "$ROOTFS/usr/local/lib"
chmod 0750 "$ROOTFS/etc/sudoers.d"
chmod 0755 "$ROOTFS/usr/local/bin/myos-"*
chmod 0644 "$ROOTFS/usr/local/lib/myos_scale.py" 2>/dev/null || true
chmod 0755 "$ROOTFS/usr/share/myos/gen_wallpaper.py"
chmod 0755 "$ROOTFS/home/user/.xinitrc" "$ROOTFS/etc/skel/.xinitrc"
chmod 0440 "$ROOTFS/etc/sudoers.d/myos"
mkdir -p "$ROOTFS/usr/local/share/myos-apps"
chmod 0755 "$ROOTFS/usr/local/share/myos-apps"
chown 0:0 "$ROOTFS/usr/local/share/myos-apps"
printf "on\n" > "$ROOTFS/etc/myos_multiuser"
chmod 0644 "$ROOTFS/etc/myos_multiuser"
printf "user\n" > "$ROOTFS/etc/myos_primary_user"
chmod 0644 "$ROOTFS/etc/myos_primary_user"

cat > "$ROOTFS/etc/systemd/system/myos-guest-restore.service" << 'EOF'
[Unit]
Description=Restore primary autologin user after ephemeral Guest session
After=local-fs.target systemd-remount-fs.service
Before=getty@tty1.service getty.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/myos-switch-user _boot-restore

[Install]
WantedBy=multi-user.target
EOF
chmod 0644 "$ROOTFS/etc/systemd/system/myos-guest-restore.service"
chroot "$ROOTFS" systemctl enable myos-guest-restore.service || true

mkdir -p "$ROOTFS/home/user/Pictures" "$ROOTFS/home/user/Videos" "$ROOTFS/home/user/Downloads" "$ROOTFS/home/user/Templates"
mkdir -p "$ROOTFS/etc/skel/Pictures" "$ROOTFS/etc/skel/Videos" "$ROOTFS/etc/skel/Downloads" "$ROOTFS/etc/skel/Templates"
chown -R 0:0 "$ROOTFS/etc/skel"
chown -R 1000:1000 "$ROOTFS/home/user"
chmod 0700 "$ROOTFS/home/user"
chroot "$ROOTFS" sh -c 'if [ -x /usr/bin/xfce4-terminal.wrapper ]; then update-alternatives --set x-terminal-emulator /usr/bin/xfce4-terminal.wrapper; elif [ -x /usr/bin/xfce4-terminal ]; then update-alternatives --set x-terminal-emulator /usr/bin/xfce4-terminal; fi' || true

# Hide redundant or non-app utility desktop entries while keeping all real present and future installed apps visible
for f in python3*.desktop picom.desktop openbox.desktop tint2.desktop tint2conf.desktop \
         rofi.desktop rofi-theme-selector.desktop feh.desktop pcmanfm-desktop-pref.desktop \
         chromium.desktop pcmanfm.desktop xfce4-terminal.desktop xfce4-terminal-settings.desktop \
         org.xfce.mousepad.desktop org.xfce.mousepad-settings.desktop nm-applet.desktop htop.desktop; do
    for p in "$ROOTFS/usr/share/applications/"$f; do
        [ -f "$p" ] || continue
        sed -i '/^NoDisplay=/d' "$p"
        sed -i '/^\[Desktop Entry\]/a NoDisplay=true' "$p"
    done
done
chroot "$ROOTFS" update-desktop-database /usr/share/applications || true
chroot "$ROOTFS" fc-cache -f || true

echo "[rootfs-hook] Generating My-OS wallpapers & indication sounds..."
mkdir -p "$ROOTFS/usr/share/myos/wallpapers" "$ROOTFS/usr/share/myos/sounds"
python3 "$PROJECT_DIR/scripts/gen_sounds.py" "$ROOTFS/usr/share/myos/sounds"
chmod 0644 "$ROOTFS/usr/share/myos/sounds/"*.wav
for st_name in bauhaus-paper obsidian-deck swiss-signal phosphor-mono cobalt-blueprint terracotta-clay concrete-red graphite-amber; do
    python3 "$PROJECT_DIR/scripts/gen_wallpaper.py" "$ROOTFS/usr/share/myos/wallpapers/${st_name}.png" --style "$st_name"
done
cp -f "$ROOTFS/usr/share/myos/wallpapers/bauhaus-paper.png" "$ROOTFS/usr/share/myos/wallpaper.png"

echo "[rootfs-hook] Installing custom kernel modules..."
KMOD_SRC="${KMOD_SRC:-$BUILD_ROOT/kernel-modules/lib/modules}"
if [ ! -d "$KMOD_SRC" ]; then
    echo "ERROR: Missing compiled kernel modules at $KMOD_SRC" >&2
    exit 1
fi
mkdir -p "$ROOTFS/usr/lib/modules"
cp -a "$KMOD_SRC/." "$ROOTFS/usr/lib/modules/"
chown -R 0:0 "$ROOTFS/usr/lib/modules"
for kdir in "$ROOTFS/usr/lib/modules/"*; do
    [ -d "$kdir" ] || continue
    KVER="$(basename "$kdir")"
    rm -f "$kdir/build" "$kdir/source"
    echo "[rootfs-hook] Running depmod for $KVER..."
    chroot "$ROOTFS" depmod -a "$KVER"
done

echo "[rootfs-hook] Configuring NetworkManager, journald, and fast boot..."
mkdir -p "$ROOTFS/etc/NetworkManager/conf.d"
cat > "$ROOTFS/etc/NetworkManager/conf.d/myos-managed.conf" << 'EOF'
[main]
plugins=ifupdown,keyfile

[ifupdown]
managed=true
EOF

mkdir -p "$ROOTFS/etc/systemd/journald.conf.d"
cat > "$ROOTFS/etc/systemd/journald.conf.d/volatile.conf" << 'EOF'
[Journal]
Storage=volatile
RuntimeMaxUse=16M
EOF

mkdir -p "$ROOTFS/boot/efi"
mkdir -p "$ROOTFS/etc/default/grub.d"
cat > "$ROOTFS/etc/default/grub.d/90-myos.cfg" << 'EOF'
GRUB_DISTRIBUTOR="My-OS"
GRUB_TIMEOUT=5
GRUB_CMDLINE_LINUX_DEFAULT="quiet loglevel=3"
GRUB_DISABLE_OS_PROBER=false
EOF

chroot "$ROOTFS" systemctl enable NetworkManager.service
chroot "$ROOTFS" systemctl enable bluetooth.service || true
chroot "$ROOTFS" systemctl enable systemd-timesyncd.service || true
chroot "$ROOTFS" systemctl disable NetworkManager-wait-online.service || true
chroot "$ROOTFS" systemctl disable apt-daily.timer apt-daily-upgrade.timer dpkg-db-backup.timer e2scrub_all.timer man-db.timer || true

# Clean build-host resolv.conf and machine-id for live boot
if ! mountpoint -q "$ROOTFS/etc/resolv.conf" 2>/dev/null; then
    rm -f "$ROOTFS/etc/resolv.conf" || true
    ln -sf /run/NetworkManager/resolv.conf "$ROOTFS/etc/resolv.conf" || true
fi
printf "uninitialized\n" > "$ROOTFS/etc/machine-id"
