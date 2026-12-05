# My-OS

A lightweight custom x86_64 live Linux operating system built around a Linux 6.18 LTS kernel, minimal Debian Trixie userspace, Chromium, and a Neo-Brutalist Bauhaus/Instrument UI.

## Architecture

- **Custom Kernel (`kernel/mandeep_x86_64.config`)**: Linux `6.18.66` with `EFI_STUB`, `SquashFS` + `OverlayFS`, USB, NVMe, SATA AHCI, VirtIO, compressed firmware loading (`zstd`/`xz`), DRM/KMS, I2C/HID touchpads, Wi-Fi/Ethernet/Bluetooth, audio, and Chromium sandboxing.
- **Custom Initramfs (`initramfs/init`)**: BusyBox early userspace that locates `/live/filesystem.squashfs` on USB/CD/Ventoy media (or copies it to RAM with `toram`), mounts writable `tmpfs` + `overlayfs` root, and switches to `systemd`.
- **Desktop & Apps (`rootfs-overlay/`)**:
  - Account: `user` (default live password `user`, changeable in **Settings -> 04 SYSTEM**) with a Neo-Brutalist boot login & live clock lockscreen.
  - `Openbox` (`MyOSBrutal`) + `picom` + `tint2` Top Bar & Dock + `xcape` release-only `Super` launcher (`rofi`) + `xss-lock` idle lock/sleep.
  - **Quick Panel** (`Super+C`), **Styles & Settings** (`Super+S`: 8 visual styles, custom image wallpapers, mouse/touchpad speed & inverted scroll, display sleep/auto-lock timers, password change), **Capture** (`Print`), **Task Manager** (`Ctrl+Shift+Esc`), **Emojis & Clipboard** (`Super+.` / `Super+V`), **`.deb` Package Installer**.

## Building & Testing in WSL2

```bash
bash "/mnt/c/ANtiGrav/##Operating System/build.sh"
bash "/mnt/c/ANtiGrav/##Operating System/scripts/run_qemu.sh"
```

## Flashing to USB

Flash `dist/My-OS-x86_64.iso` using **Rufus**, **balenaEtcher**, or **Ventoy**. Temporarily disable UEFI Secure Boot if firmware blocks unsigned kernels.
