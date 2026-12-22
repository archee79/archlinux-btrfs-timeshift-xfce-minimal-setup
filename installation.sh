#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
#  Single-Stage Interactive Arch Linux + Btrfs (Timeshift) + Minimal Xfce
#  Supports both UEFI and Legacy BIOS! Run directly from Arch Live ISO as root.
# ==============================================================================

ask_yes_no() {
    local prompt="$1"
    local reply
    while true; do
        read -r -p "$prompt [Y/n]: " reply
        case "${reply:-Y}" in
            [Yy]* ) return 0 ;;
            [Nn]* ) return 1 ;;
            * ) echo "Please answer y or n." ;;
        esac
    done
}

# 1. Verify Live ISO Environment & Internet
if [ "$EUID" -ne 0 ]; then
    echo "Error: Run this installer as root inside the Arch Linux Live ISO."
    exit 1
fi

if ! ping -c 1 archlinux.org >/dev/null 2>&1; then
    echo "Error: No internet connection detected. Connect via 'iwctl' or Ethernet first."
    exit 1
fi

# Detect current boot firmware mode
if [ -d /sys/firmware/efi/efivars ]; then
    DETECTED_BOOT="UEFI"
else
    DETECTED_BOOT="BIOS"
fi

clear
echo "=================================================================="
echo "   Single-Stage Arch Linux + Btrfs + Minimal Xfce Installer       "
echo "=================================================================="
echo "Detected Firmware Mode: $DETECTED_BOOT"
echo ""

# 2. Boot Mode Selection (UEFI vs Legacy BIOS)
echo "Select Bootloader Mode:"
echo "  1) UEFI (GPT + 512M EFI System Partition + GRUB EFI)"
echo "  2) Legacy BIOS (GPT + 2M BIOS Boot Partition + GRUB i386-pc)"
if [ "$DETECTED_BOOT" = "UEFI" ]; then
    read -r -p "Enter choice [1-2] (default: 1 - UEFI): " BOOT_CHOICE
    BOOT_CHOICE="${BOOT_CHOICE:-1}"
else
    read -r -p "Enter choice [1-2] (default: 2 - Legacy BIOS): " BOOT_CHOICE
    BOOT_CHOICE="${BOOT_CHOICE:-2}"
fi

if [ "$BOOT_CHOICE" = "1" ]; then
    BOOT_MODE="UEFI"
else
    BOOT_MODE="BIOS"
fi

# 3. Target Disk Selection
echo ""
lsblk -d -p -n -o NAME,SIZE,MODEL | grep -vE "loop|sr0" || true
echo ""
read -r -p "Enter target disk (e.g., /dev/nvme0n1 or /dev/sda): " DISK
if [ ! -b "$DISK" ]; then
    echo "Error: '$DISK' is not a valid block device."
    exit 1
fi

# 4. Console Keymap Selection
echo ""
echo "Select Console Keymap:"
echo "  1) us (US English)"
echo "  2) uk (UK English)"
echo "  3) Custom keymap"
read -r -p "Enter choice [1-3] (default: 1): " KEYMAP_CHOICE
case "${KEYMAP_CHOICE:-1}" in
    1) KEYMAP="us" ;;
    2) KEYMAP="uk" ;;
    3)
        read -r -p "Enter console keymap name (e.g., de-latin1, fr, es): " KEYMAP
        KEYMAP="${KEYMAP:-us}"
        ;;
    *) KEYMAP="us" ;;
esac
loadkeys "$KEYMAP" 2>/dev/null || true

# 5. Dynamic Two-Step Timezone Selection (Region -> City)
echo ""
echo "=== Timezone Selection ==="
mapfile -t REGIONS < <(find /usr/share/zoneinfo -mindepth 1 -maxdepth 1 -type d ! -name "posix" ! -name "right" -printf "%f\n" | sort)
for i in "${!REGIONS[@]}"; do
    printf "  %2d) %-15s" $((i+1)) "${REGIONS[$i]}"
    if (( (i+1) % 3 == 0 )); then echo ""; fi
done
echo ""
read -r -p "Select Region number (or type full zone like UTC): " REGION_INPUT

if [[ "$REGION_INPUT" =~ ^[0-9]+$ ]] && [ "$REGION_INPUT" -ge 1 ] && [ "$REGION_INPUT" -le "${#REGIONS[@]}" ]; then
    SELECTED_REGION="${REGIONS[$((REGION_INPUT-1))]}"
    echo ""
    echo "Available cities/zones in $SELECTED_REGION:"
    mapfile -t CITIES < <(find "/usr/share/zoneinfo/$SELECTED_REGION" -type f -printf "%P\n" | sort)
    for i in "${!CITIES[@]}"; do
        printf "  %3d) %-22s" $((i+1)) "${CITIES[$i]}"
        if (( (i+1) % 3 == 0 )); then echo ""; fi
    done
    echo ""
    read -r -p "Select City number: " CITY_INPUT
    if [[ "$CITY_INPUT" =~ ^[0-9]+$ ]] && [ "$CITY_INPUT" -ge 1 ] && [ "$CITY_INPUT" -le "${#CITIES[@]}" ]; then
        TIMEZONE="$SELECTED_REGION/${CITIES[$((CITY_INPUT-1))]}"
    else
        echo "Invalid city selection."
        exit 1
    fi
elif [ -f "/usr/share/zoneinfo/$REGION_INPUT" ]; then
    TIMEZONE="$REGION_INPUT"
else
    echo "Invalid timezone selection."
    exit 1
fi

# 6. Locale Selection
echo ""
echo "Select System Locale:"
echo "  1) en_US.UTF-8 (US English)"
echo "  2) en_GB.UTF-8 (UK English)"
echo "  3) en_IN.UTF-8 (Indian English)"
echo "  4) Custom UTF-8 locale"
read -r -p "Enter choice [1-4] (default: 1): " LOCALE_CHOICE
case "${LOCALE_CHOICE:-1}" in
    1) LOCALE="en_US.UTF-8" ;;
    2) LOCALE="en_GB.UTF-8" ;;
    3) LOCALE="en_IN.UTF-8" ;;
    4)
        read -r -p "Enter UTF-8 locale (e.g., de_DE.UTF-8, fr_FR.UTF-8): " LOCALE
        LOCALE="${LOCALE:-en_US.UTF-8}"
        ;;
    *) LOCALE="en_US.UTF-8" ;;
esac

# 7. Hostname & User Credentials
echo ""
read -r -p "Enter hostname (default: arch-xfce): " HOSTNAME
HOSTNAME="${HOSTNAME:-arch-xfce}"

read -r -p "Enter username to create: " USERNAME
if [ -z "$USERNAME" ]; then
    echo "Error: Username cannot be empty."
    exit 1
fi

while true; do
    read -r -s -p "Enter password for $USERNAME (and root): " USER_PASS
    echo ""
    read -r -s -p "Confirm password: " USER_PASS_CONFIRM
    echo ""
    if [ -n "$USER_PASS" ] && [ "$USER_PASS" = "$USER_PASS_CONFIRM" ]; then
        break
    fi
    echo "Passwords do not match or are empty. Try again."
done

# 8. Kernel, Microcode & Btrfs Compression Selection
echo ""
echo "Select Kernel:"
echo "  1) linux (Standard latest kernel)"
echo "  2) linux-lts (Long-Term Support kernel)"
echo "  3) linux-zen (Desktop/performance tuned kernel)"
read -r -p "Enter choice [1-3] (default: 1): " KERNEL_CHOICE
case "${KERNEL_CHOICE:-1}" in
    2)
        KERNEL_PKG="linux-lts"
        KERNEL_HEADERS="linux-lts-headers"
        ;;
    3)
        KERNEL_PKG="linux-zen"
        KERNEL_HEADERS="linux-zen-headers"
        ;;
    *)
        KERNEL_PKG="linux"
        KERNEL_HEADERS="linux-headers"
        ;;
esac

echo ""
echo "Select CPU Microcode:"
echo "  1) intel-ucode (Intel CPUs)"
echo "  2) amd-ucode (AMD CPUs)"
echo "  3) Both (intel-ucode + amd-ucode)"
echo "  4) None"
read -r -p "Enter choice [1-4] (default: 3): " UCODE_CHOICE
case "${UCODE_CHOICE:-3}" in
    1) UCODE_PKG="intel-ucode" ;;
    2) UCODE_PKG="amd-ucode" ;;
    3) UCODE_PKG="intel-ucode amd-ucode" ;;
    *) UCODE_PKG="" ;;
esac

echo ""
echo "Select Btrfs Compression Level:"
echo "  1) zstd:1 (Fastest, ideal for SSD/NVMe)"
echo "  2) zstd:3 (Balanced compression)"
echo "  3) None (Uncompressed)"
read -r -p "Enter choice [1-3] (default: 1): " COMP_CHOICE
case "${COMP_CHOICE:-1}" in
    1) BTRFS_OPTS="noatime,compress=zstd:1,space_cache=v2" ;;
    2) BTRFS_OPTS="noatime,compress=zstd:3,space_cache=v2" ;;
    *) BTRFS_OPTS="noatime,space_cache=v2" ;;
esac

# 9. Desktop & Software Choices (Upfront so installation runs hands-free)
echo ""
echo "Select Web Browser(s):"
echo "  1) Firefox Release only (official extra repo - default)"
echo "  2) LibreWolf only (official extra repo)"
echo "  3) Firefox ESR only (firefox-esr-bin via AUR)"
echo "  4) LibreWolf + Firefox Release (official repos)"
echo "  5) LibreWolf + Firefox ESR"
echo "  6) Skip browser installation"
read -r -p "Enter choice [1-6] (default: 1): " BROWSER_CHOICE
BROWSER_CHOICE="${BROWSER_CHOICE:-1}"

INSTALL_YAY="N"
if [[ "$BROWSER_CHOICE" == "3" || "$BROWSER_CHOICE" == "5" ]]; then
    INSTALL_YAY="Y"
else
    if ask_yes_no "Install yay (AUR helper)?"; then
        INSTALL_YAY="Y"
    fi
fi

INSTALL_PRINTER="N"
if ask_yes_no "Install minimal plug-and-play printer support (CUPS + driverless/USB drivers)?"; then
    INSTALL_PRINTER="Y"
fi

INSTALL_GITHUB_TOOLS="N"
if ask_yes_no "Install pfetch and pmrp-ng from GitHub?"; then
    INSTALL_GITHUB_TOOLS="Y"
fi

INSTALL_MPV_EXTRAS="N"
if ask_yes_no "Install uosc UI and thumbfast thumbnailer for mpv?"; then
    INSTALL_MPV_EXTRAS="Y"
fi

CREATE_TIMESHIFT="N"
if ask_yes_no "Configure Timeshift Btrfs & create initial snapshot before reboot?"; then
    CREATE_TIMESHIFT="Y"
fi

echo ""
echo "=================================================================="
echo "SUMMARY OF SINGLE-STAGE INSTALLATION:"
echo "  Boot Mode      : $BOOT_MODE"
echo "  Target Disk    : $DISK (ALL DATA WILL BE WIPED!)"
echo "  Filesystem     : Btrfs (@, @home, @log, @pkg, @snapshots)"
echo "  Mount Opts     : $BTRFS_OPTS"
echo "  Kernel         : $KERNEL_PKG"
echo "  Microcode      : ${UCODE_PKG:-None}"
echo "  Timezone       : $TIMEZONE | Locale: $LOCALE | Keymap: $KEYMAP"
echo "  Hostname       : $HOSTNAME | User: $USERNAME"
echo "  Browser Choice : $BROWSER_CHOICE | AUR (yay): $INSTALL_YAY"
echo "  Printer (CUPS) : $INSTALL_PRINTER | GitHub Tools: $INSTALL_GITHUB_TOOLS"
echo "  Initial Snap   : $CREATE_TIMESHIFT"
echo "=================================================================="
if ! ask_yes_no "WARNING: Confirm wiping $DISK and starting full installation?"; then
    echo "Aborted. No changes were made."
    exit 0
fi

# 10. Partitioning (GPT for both UEFI and Legacy BIOS)
echo ""
echo "=== 1. Partitioning $DISK ($BOOT_MODE Mode) ==="
timedatectl set-ntp true
umount -R /mnt 2>/dev/null || true
wipefs -af "$DISK"
sgdisk -Z "$DISK"

if [ "$BOOT_MODE" = "UEFI" ]; then
    sgdisk -n 1:0:+512M -t 1:ef00 -c 1:"EFI" "$DISK"
    sgdisk -n 2:0:0     -t 2:8300 -c 2:"ARCH_BTRFS" "$DISK"
else
    sgdisk -n 1:0:+2M   -t 1:ef02 -c 1:"BIOS_BOOT" "$DISK"
    sgdisk -n 2:0:0     -t 2:8300 -c 2:"ARCH_BTRFS" "$DISK"
fi

partprobe "$DISK"
sleep 2

if [[ "$DISK" == *"nvme"* || "$DISK" == *"mmcblk"* ]]; then
    BOOT_PART="${DISK}p1"
    ROOT_PART="${DISK}p2"
else
    BOOT_PART="${DISK}1"
    ROOT_PART="${DISK}2"
fi

# 11. Formatting & Creating Timeshift Btrfs Subvolumes
echo "=== 2. Formatting & Creating Timeshift Btrfs Subvolumes ==="
if [ "$BOOT_MODE" = "UEFI" ]; then
    mkfs.fat -F32 "$BOOT_PART"
fi
mkfs.btrfs -f -L ARCH_ROOT "$ROOT_PART"

mount "$ROOT_PART" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@log
btrfs subvolume create /mnt/@pkg
btrfs subvolume create /mnt/@snapshots
umount /mnt

mount -o "$BTRFS_OPTS,subvol=@" "$ROOT_PART" /mnt
mkdir -p /mnt/{home,var/log,var/cache/pacman/pkg,.snapshots}

mount -o "$BTRFS_OPTS,subvol=@home" "$ROOT_PART" /mnt/home
mount -o "$BTRFS_OPTS,subvol=@log" "$ROOT_PART" /mnt/var/log
mount -o "$BTRFS_OPTS,subvol=@pkg" "$ROOT_PART" /mnt/var/cache/pacman/pkg
mount -o "$BTRFS_OPTS,subvol=@snapshots" "$ROOT_PART" /mnt/.snapshots

if [ "$BOOT_MODE" = "UEFI" ]; then
    mkdir -p /mnt/boot/efi
    mount "$BOOT_PART" /mnt/boot/efi
fi

# 12. Installing Full System, Minimal Xfce, Drivers & Apps via pacstrap
echo "=== 3. Running pacstrap (Base, Kernel, Xfce, Drivers & Apps) ==="
pacman -Sy --noconfirm archlinux-keyring
sed -i 's/^#Color/Color/' /etc/pacman.conf
sed -i 's/^#ParallelDownloads/ParallelDownloads/' /etc/pacman.conf

EFI_PKG=""
if [ "$BOOT_MODE" = "UEFI" ]; then
    EFI_PKG="efibootmgr"
fi

BROWSER_PKGS=""
case "$BROWSER_CHOICE" in
    1) BROWSER_PKGS="firefox" ;;
    2) BROWSER_PKGS="librewolf" ;;
    4) BROWSER_PKGS="firefox librewolf" ;;
    5) BROWSER_PKGS="librewolf" ;;
esac

PRINTER_PKGS=""
if [ "$INSTALL_PRINTER" = "Y" ]; then
    PRINTER_PKGS="cups cups-browsed avahi nss-mdns system-config-printer gutenprint hplip"
fi

# shellcheck disable=SC2086
pacstrap -K /mnt \
    base \
    base-devel \
    "$KERNEL_PKG" \
    "$KERNEL_HEADERS" \
    linux-firmware \
    sof-firmware \
    $UCODE_PKG \
    btrfs-progs \
    grub \
    $EFI_PKG \
    grub-btrfs \
    inotify-tools \
    timeshift \
    networkmanager \
    network-manager-applet \
    sudo \
    git \
    nano \
    vim \
    tlp \
    tlp-rdw \
    zram-generator \
    mesa \
    vulkan-intel \
    vulkan-radeon \
    libva-intel-driver \
    intel-media-driver \
    bluez \
    bluez-utils \
    blueman \
    xorg-server \
    xorg-xinit \
    xfce4 \
    xfce4-whiskermenu-plugin \
    xfce4-pulseaudio-plugin \
    xfce4-weather-plugin \
    xfce4-notifyd \
    xfce4-screenshooter \
    xfce4-screensaver \
    lightdm \
    lightdm-gtk-greeter \
    lightdm-gtk-greeter-settings \
    pipewire \
    pipewire-alsa \
    pipewire-pulse \
    wireplumber \
    pavucontrol \
    polkit-gnome \
    udisks2 \
    xdg-user-dirs \
    xdg-utils \
    noto-fonts \
    noto-fonts-emoji \
    arc-gtk-theme \
    papirus-icon-theme \
    menulibre \
    mugshot \
    7zip \
    unrar \
    bleachbit \
    util-linux \
    conky \
    curl \
    dosfstools \
    exfatprogs \
    ntfs-3g \
    flatpak \
    fzf \
    galculator \
    geany \
    github-cli \
    gparted \
    gvfs \
    gvfs-mtp \
    gvfs-smb \
    htop \
    jq \
    make \
    mpv \
    numlockx \
    redshift \
    thunar-volman \
    thunar-archive-plugin \
    tumbler \
    unzip \
    usbutils \
    pciutils \
    viewnior \
    xarchiver \
    $BROWSER_PKGS \
    $PRINTER_PKGS

# 13. Generate fstab
echo "=== 4. Generating fstab ==="
genfstab -U /mnt >> /mnt/etc/fstab

# Capture Root UUID for Timeshift Btrfs configuration inside chroot
ROOT_UUID=$(blkid -s UUID -o value "$ROOT_PART")

# 14. Configure Everything inside arch-chroot
echo "=== 5. Configuring System, Desktop, Themes, AUR & Services inside chroot ==="
cat > /mnt/root/chroot-setup.sh << EOF
#!/usr/bin/env bash
set -euo pipefail

# Timezone & Hardware Clock
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
hwclock --systohc

# Localization & Keymap
sed -i "s/^#${LOCALE} UTF-8/${LOCALE} UTF-8/" /etc/locale.gen
locale-gen
echo "LANG=${LOCALE}" > /etc/locale.conf
echo "KEYMAP=${KEYMAP}" > /etc/vconsole.conf

# Hostname & Hosts
echo "$HOSTNAME" > /etc/hostname
cat > /etc/hosts << HOSTS
127.0.0.1   localhost
::1         localhost
127.0.1.1   $HOSTNAME.localdomain $HOSTNAME
HOSTS

# Pacman tweaks inside installed system
sed -i 's/^#Color/Color/' /etc/pacman.conf
sed -i 's/^#ParallelDownloads/ParallelDownloads/' /etc/pacman.conf

# Root & User Setup
cat << 'CREDS' | chpasswd
root:${USER_PASS}
CREDS

useradd -m -G wheel,lp -s /bin/bash "$USERNAME"
cat << 'CREDS' | chpasswd
${USERNAME}:${USER_PASS}
CREDS

sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

# Add btrfs module & remove fsck hook in mkinitcpio
sed -i 's/^MODULES=(/MODULES=(btrfs /' /etc/mkinitcpio.conf
sed -i 's/ fsck//' /etc/mkinitcpio.conf
mkinitcpio -P

# Install & Configure GRUB (UEFI or Legacy BIOS)
if [ "$BOOT_MODE" = "UEFI" ]; then
    if [ -d /sys/firmware/efi/efivars ]; then
        grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=GRUB
    else
        grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=GRUB --removable
    fi
else
    grub-install --target=i386-pc "$DISK"
fi

# ZRAM Configuration
cat > /etc/systemd/zram-generator.conf << ZRAM
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
ZRAM

# NetworkManager Wi-Fi Powersave Tweak
mkdir -p /etc/NetworkManager/conf.d
cat > /etc/NetworkManager/conf.d/10-wifi-powersave.conf << WIFI
[device]
wifi.scan-rand-mac-address=no
wifi.powersave=2
WIFI

# LightDM NumLock & Dark Theme
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm.conf.d/50-numlock.conf << NUMLOCK
[Seat:*]
greeter-setup-script=/usr/bin/numlockx on
NUMLOCK

cat > /etc/lightdm/lightdm-gtk-greeter.conf << GREETER
[greeter]
theme-name = Arc-Dark
icon-theme-name = Papirus-Dark
font-name = Noto Sans 10
GREETER

# Enable System Services
systemctl enable grub-btrfsd
systemctl enable NetworkManager
systemctl enable tlp
systemctl mask systemd-rfkill.service systemd-rfkill.socket 2>/dev/null || true
systemctl enable bluetooth
systemctl enable lightdm

if [ "$INSTALL_PRINTER" = "Y" ]; then
    systemctl enable avahi-daemon cups cups-browsed
fi

# User-level Configuration & GitHub Tools
sudo -u "$USERNAME" bash << 'USER_EOF'
set -euo pipefail
cd "$HOME"

# Xfce Dark Theme & Font Settings
mkdir -p "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
cat > "$HOME/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml" << 'XSETTINGS'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Arc-Dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Noto Sans 10"/>
  </property>
</channel>
XSETTINGS

xdg-user-dirs-update

# GitHub Tools (pfetch & pmrp-ng)
if [ "$INSTALL_GITHUB_TOOLS" = "Y" ]; then
    TMP_GH=\$(mktemp -d)
    git clone --depth 1 https://github.com/dylanaraps/pfetch.git "\$TMP_GH/pfetch"
    sudo make -C "\$TMP_GH/pfetch" install
    touch "$HOME/.bashrc"
    grep -qxF "pfetch" "$HOME/.bashrc" || echo "pfetch" >> "$HOME/.bashrc"

    git clone --depth 1 https://github.com/hakerdefo/pmrp-ng.git "\$TMP_GH/pmrp-ng"
    sudo install -m 755 "\$TMP_GH/pmrp-ng/pmrp-ng" /usr/local/bin/pmrp-ng
    rm -rf "\$TMP_GH"
fi

# mpv Enhancements (uosc & thumbfast)
if [ "$INSTALL_MPV_EXTRAS" = "Y" ]; then
    mkdir -p "$HOME/.config/mpv/scripts" "$HOME/.config/mpv/script-opts"
    /bin/bash -c "\$(curl -fsSL https://raw.githubusercontent.com/tomasklaen/uosc/HEAD/installers/unix.sh)" </dev/null
    curl -fsSL https://raw.githubusercontent.com/po5/thumbfast/master/thumbfast.lua -o "$HOME/.config/mpv/scripts/thumbfast.lua"
    curl -fsSL https://raw.githubusercontent.com/po5/thumbfast/master/thumbfast.conf -o "$HOME/.config/mpv/script-opts/thumbfast.conf"
    touch "$HOME/.config/mpv/mpv.conf"
    if ! grep -q "osd-bar=no" "$HOME/.config/mpv/mpv.conf"; then
        cat >> "$HOME/.config/mpv/mpv.conf" << 'MPVCONF'

# uosc integration
osd-bar=no
border=no
MPVCONF
    fi
fi
USER_EOF

# Passwordless sudo temporarily for AUR builds (yay / firefox-esr-bin) inside chroot
if [ "$INSTALL_YAY" = "Y" ] || [ "$BROWSER_CHOICE" = "3" ] || [ "$BROWSER_CHOICE" = "5" ]; then
    echo "$USERNAME ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/99-temp-aur
    chmod 440 /etc/sudoers.d/99-temp-aur

    if [ "$INSTALL_YAY" = "Y" ]; then
        sudo -u "$USERNAME" bash -c '
            set -euo pipefail
            TMP_YAY=$(mktemp -d)
            git clone https://aur.archlinux.org/yay-bin.git "$TMP_YAY/yay-bin"
            (cd "$TMP_YAY/yay-bin" && makepkg -si --noconfirm)
            rm -rf "$TMP_YAY"
        '
    fi

    if [ "$BROWSER_CHOICE" = "3" ] || [ "$BROWSER_CHOICE" = "5" ]; then
        sudo -u "$USERNAME" bash -c '
            set -euo pipefail
            if command -v yay >/dev/null 2>&1; then
                yay -S --needed --noconfirm firefox-esr-bin
            else
                TMP_ESR=$(mktemp -d)
                git clone https://aur.archlinux.org/firefox-esr-bin.git "$TMP_ESR/firefox-esr-bin"
                (cd "$TMP_ESR/firefox-esr-bin" && makepkg -si --noconfirm)
                rm -rf "$TMP_ESR"
            fi
        '
    fi

    rm -f /etc/sudoers.d/99-temp-aur
fi

# Configure Timeshift Btrfs mode & take initial snapshot inside chroot
mkdir -p /etc/timeshift
cat > /etc/timeshift/timeshift.json << TSJSON
{
  "backup_device_uuid" : "$ROOT_UUID",
  "parent_device_uuid" : "",
  "do_first_run" : "false",
  "btrfs_mode" : "true",
  "include_btrfs_home_for_backup" : "false",
  "include_btrfs_home_for_restore" : "false",
  "stop_cron_emails" : "true",
  "schedule_monthly" : "false",
  "schedule_weekly" : "false",
  "schedule_daily" : "false",
  "schedule_hourly" : "false",
  "schedule_boot" : "false",
  "count_monthly" : "2",
  "count_weekly" : "3",
  "count_daily" : "5",
  "count_hourly" : "6",
  "count_boot" : "5",
  "snapshot_size" : "0",
  "snapshot_count" : "0",
  "date_format" : "%Y-%m-%d %H:%M:%S",
  "exclude" : [],
  "exclude-apps" : []
}
TSJSON

if [ "$CREATE_TIMESHIFT" = "Y" ]; then
    echo "-> Creating initial Timeshift Btrfs snapshot..."
    timeshift --create --comments "Initial Single-Stage Minimal Xfce Setup" --tags O
fi

# Generate GRUB config (automatically includes Timeshift Btrfs snapshots via grub-btrfs)
grub-mkconfig -o /boot/grub/grub.cfg
EOF

chmod +x /mnt/root/chroot-setup.sh
arch-chroot /mnt /root/chroot-setup.sh
rm -f /mnt/root/chroot-setup.sh

# 15. Unmount & Finish
umount -R /mnt
echo ""
echo "=================================================================="
echo " Single-Stage Arch + Btrfs ($BOOT_MODE) + Minimal Xfce is DONE!   "
echo "                                                                  "
echo " Run 'reboot' now (and remove your USB installation media) to     "
echo " boot straight into your configured LightDM + Xfce desktop!       "
echo "=================================================================="
