# My-OS

A custom x86_64 Linux operating system built from source around a **Linux 6.18.66 LTS** kernel, a minimal **Debian Trixie** userspace, a custom **BusyBox initramfs**, and a **Neo-Brutalist Bauhaus / Instrument** X11 desktop environment.

---

## Table of Contents

- [Features](#features)
  - [Desktop Shell & Visual System](#desktop-shell--visual-system)
  - [Launcher & File Navigation](#launcher--file-navigation)
  - [Multi-User, Guest Mode & Security](#multi-user-guest-mode--security)
  - [Installer & Disk Partitioning](#installer--disk-partitioning)
  - [Built-in Utilities](#built-in-utilities)
- [Architecture & Build Stack](#architecture--build-stack)
- [Project Structure](#project-structure)
- [Building from Source (WSL2 / Linux)](#building-from-source-wsl2--linux)
- [Testing in QEMU](#testing-in-qemu)
- [Flashing to USB](#flashing-to-usb)
- [Default Credentials](#default-credentials)

---

## Features

### Desktop Shell & Visual System
- **Window Manager & Compositor:** Openbox (`MyOSBrutal` theme) paired with `picom` (`use-damage = false`), `tint2` top status bar (`ETH`, `BT`, `VOL`, `BRI`, `NOTIF`, clock) and application dock, and `dunst` notifications.
- **8 Built-in Themes:** Hot-swappable Neo-Brutalist themes (`bauhaus-paper`, `obsidian-deck`, `swiss-signal`, `phosphor-mono`, `cobalt-blueprint`, `terracotta-clay`, `concrete-red`, `graphite-amber`) plus custom image wallpapers via `myos-style`.
- **Native Desktop Icons (`myos-desktop`):** Lightweight GTK3 desktop layer with smooth drag-and-drop, persistent icon positions (`desktop_pos.json`), and instant `SIGUSR1` reload.

### Launcher & File Navigation
- **Unified Rofi Launcher (`Super` / `myos-launcher`):** Release-only `Super` key trigger (`xcape`) with tabbed modes for **Apps**, **CMD**, **Files** (`myos-rofi-files`), **Search** (`myos-search`), and **Windows**, configured with `click-to-exit: false` for reliable trackpad/mouse tab switching.

### Multi-User, Guest Mode & Security
- **Owner-Protected Multi-User (`myos-admin` & `myos-settings`):** Create/switch/rename/delete user accounts, toggle multi-user mode, and set default boot user. Only the primary owner (`/etc/myos_primary_user`) can demote, delete, or rename the owner account or toggle multi-user/boot-user settings.
- **Ephemeral Guest Mode (`myos-switch-user`):** Launches a fresh, isolated `guest` session from `/etc/skel`, unlocks without a password, and automatically wipes `/home/guest` and restores the primary user on exit or reboot (`myos-guest-restore.service`).
- **Live Account Rename:** Safely stops `getty@tty1.service`, terminates active user processes, migrates `/home/<user>` and group/autologin configs, and restarts into the renamed account's Boot Auth screen.
- **Lockscreen & Power Safety (`myos-lock`, `myos-power`):** Displays live clock, battery status (`BAT:XX%` / `CHG:XX%` / `BAT:--`), `SLEEP`, `RESTART`, and `POWER OFF` with inline confirmation strips (`CONFIRM RESTART?` / `CONFIRM POWER OFF?`) and Rofi power confirmation.

### Installer & Disk Partitioning
- **UEFI/BIOS Disk Installer (`myos-install`):** Supports full-disk installation as well as **safe partition shrinking** (`resize2fs` + `parted`) to carve out space without overwriting existing OS/data partitions, configuring `fstab`, `systemd-machine-id`, and `grub-install`.

### Built-in Utilities
- **Settings (`Super+S` / `myos-settings`):** 6-tab control center (Styles, Display/IO with Night Light & mouse/touchpad tuning, Network/BT, Apps & Defaults, Users & Time, Privacy & Access) with scroll-safe sliders.
- **Quick Panel (`Super+C` / `myos-quickpanel`):** Fast toggles for audio, brightness, Wi-Fi, Bluetooth, Night Light, and power profiles (`myos-powerprofile`).
- **System & Productivity Tools:** Custom App Adder (`myos-app-add`), `.deb` Package Installer (`myos-debinstall`), Task Manager (`Ctrl+Shift+Esc` / `myos-tasks`), Screenshot Capture (`Print` / `myos-capture`), Clipboard History (`Super+V` / `myos-clipd`), Emoji/Symbol Picker (`Super+.` / `myos-symbols`), and Trash Manager (`myos-trash`).

---

## Architecture & Build Stack

| Layer | Technology |
| :--- | :--- |
| **Kernel** | Custom Linux `6.18.66` (`kernel/mandeep_x86_64.config`) with `EFI_STUB`, `SquashFS`, `OverlayFS`, NVMe/SATA/VirtIO, DRM/KMS, Wi-Fi/BT, I2C/HID touchpads, and Chromium sandboxing |
| **Early Userspace** | Custom BusyBox `initramfs/init` locating `/live/filesystem.squashfs` (supports `toram`) and mounting `tmpfs` + `overlayfs` |
| **Base Rootfs** | Minimal Debian Trixie bootstrapped via rootless `mmdebstrap` (`scripts/02_build_rootfs.sh`), compressed with `zstd` SquashFS |
| **Bootloader & ISO** | Hybrid UEFI + BIOS bootable ISO built with `grub-mkrescue` + `xorriso` (`scripts/04_build_iso.sh`) |
| **Desktop & Apps** | Xorg, Openbox, `picom`, `tint2`, `rofi`, `dunst`, `xfce4-terminal`, `pcmanfm`, Chromium, Python 3 + GTK 3 (`PyGObject`) |

---

## Project Structure

```text
.
├── build.sh                  # Full 4-stage build pipeline
├── initramfs/
│   └── init                  # Custom BusyBox early boot script
├── kernel/
│   └── mandeep_x86_64.config # Linux 6.18.66 kernel configuration
├── rootfs-overlay/           # System configs, systemd units, themes, and myos-* apps
│   ├── etc/                  # Polkit rules, sudoers, sysctl, systemd autologin, X11
│   ├── home/user/            # Default user profile, .xinitrc, Openbox/Rofi/Picom configs
│   └── usr/                  # /usr/local/bin/myos-* tools, .desktop entries, icons, styles
├── scripts/
│   ├── 01_build_kernel.sh    # Downloads & compiles Linux 6.18.66
│   ├── 02_build_rootfs.sh    # Bootstraps Debian Trixie + packs filesystem.squashfs
│   ├── 03_build_initramfs.sh # Packs initrd-mandeep.img
│   ├── 04_build_iso.sh       # Generates dist/My-OS-x86_64.iso
│   ├── rootfs_customize.sh   # Applies overlay, permissions, wallpapers, sounds, systemd units
│   ├── gen_wallpaper.py      # Generates Bauhaus/Instrument wallpapers
│   ├── gen_sounds.py         # Generates system indication sounds
│   ├── run_qemu.sh           # Boots the ISO in QEMU (UEFI)
│   └── smoke_test_qemu.sh    # Automated QEMU boot smoke test
└── dist/                     # Output ISO directory (git-ignored)
```

---

## Building from Source (WSL2 / Linux)

```bash
bash build.sh
```

This runs all four stages (`01_build_kernel.sh` -> `02_build_rootfs.sh` -> `03_build_initramfs.sh` -> `04_build_iso.sh`) and outputs `dist/My-OS-x86_64.iso`.

---

## Testing in QEMU

```bash
bash scripts/run_qemu.sh
```

---

## Flashing to USB

Flash `dist/My-OS-x86_64.iso` using **Rufus**, **balenaEtcher**, or **Ventoy**. Temporarily disable UEFI Secure Boot if firmware blocks unsigned kernels.

---

## Default Credentials

- **Live Username:** `user`
- **Live Password:** `user` *(changeable in **Settings -> 05 USERS & TIME** or during disk installation)*

---

## Known Notes

- **Shrinking NTFS Partitions:** `ntfsresize` sets the NTFS dirty flag after shrinking so Windows runs `chkdsk` on next boot. If a shrunk NTFS partition fails to mount (`wrong fs type, bad option, bad superblock`) or appears uninitialized in Windows, clear the dirty flag directly from the **My-OS live USB** (or any Linux terminal) without formatting:
  ```bash
  sudo ntfsfix -d /dev/<partition>
  ```
