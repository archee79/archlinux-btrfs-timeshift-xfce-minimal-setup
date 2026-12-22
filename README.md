# Interactive Minimal Xfce & Arch Linux Btrfs Setup Scripts (EXPERIMENTAL, NOT TESTED ON REAL HARDWARE)

[![ShellCheck Lint](https://github.com/archee79/archlinux-btrfs-timeshit-xfce-minimal-setup/actions/workflows/shellcheck.yml/badge.svg)](https://github.com/archee79/archlinux-btrfs-timeshit-xfce-minimal-setup/actions/workflows/shellcheck.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A collection of interactive, modular Bash scripts for setting up a clean, lightweight **Xfce desktop environment** across **Arch Linux**, plus a full **Arch Linux Live ISO installer** with Timeshift-ready Btrfs subvolumes.

## Repository Contents

| Script | Target OS | Purpose |
| :--- | :--- | :--- |
| **`installation.sh`** | Arch Linux (Live ISO) | Full bare-metal/VM installer supporting UEFI & Legacy BIOS, Timeshift Btrfs subvolumes (`@`, `@home`, `@log`, `@pkg`, `@snapshots`), `grub-btrfs`. |
| **`arch-xfce-postinstall.sh`** | Arch Linux (Existing) | Interactive post-install script to set up minimal Xfce, PipeWire, ZRAM, TLP, browsers, and CLI/media tools. |

---

## Features

* **100% Interactive `[Y/n]` Prompts:** Every module asks before making changes and defaults to `Yes` on pressing `Enter`.
* **Minimal Xfce + PipeWire:** Installs core `xfce4`, `lightdm` with greeter NumLock, `pipewire`, and essential plugins without heavy desktop bloat.
* **Smart Browser Selection:**
  * **Arch Linux:** Choose between **LibreWolf**, **Firefox Release** (official `extra` repo), or **Firefox ESR** (AUR).
* **Power & Memory Optimization:** Configures `tlp` + `tlp-rdw` for laptops and `zstd`-compressed ZRAM swap.
* **Terminal & Media Goodies:** Optional one-click installation of [pfetch](https://github.com/dylanaraps/pfetch), [pmrp-ng](https://github.com/hakerdefo/pmrp-ng), and [mpv](https://mpv.io/) enhanced with [uosc](https://github.com/tomasklaen/uosc) and [thumbfast](https://github.com/po5/thumbfast).

---

## Quick Start

### Option A: Fresh Arch Linux Install (from Arch Live ISO)

1. Boot into the Arch Linux Live ISO and connect to the internet (e.g., via Ethernet or `iwctl`).
2. Download and run the installer:

```bash
curl -fsSL https://raw.githubusercontent.com/archee79/archlinux-btrfs-timeshit-xfce-minimal-setup/main/installation.sh -o installation.sh
chmod +x installation.sh
./installation.sh
```

3. Reboot into your new system, log into the TTY as your created user, and run Stage 2:

```bash
./setup-xfce.sh
```

### Option B: Post-Install on Existing Arch Linux

Run as your regular user (with `sudo` privileges):

```bash
curl -fsSL https://raw.githubusercontent.com/archee79/archlinux-btrfs-timeshit-xfce-minimal-setup/main/arch-xfce-postinstall.sh -o arch-xfce-postinstall.sh
chmod +x arch-xfce-postinstall.sh
./arch-xfce-postinstall.sh
```

---

## License

This project is licensed under the [MIT License](LICENSE).
