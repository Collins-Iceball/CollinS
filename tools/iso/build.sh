#!/bin/sh
# build.sh — builds the LordOS live ISO (Debian 13 + LordOS), hybrid for USB and CD. The architecture
# is the build host's (dpkg --print-architecture): amd64 boots with BIOS and UEFI, arm64 with UEFI only
# (on an x86-64 machine, tools/iso/build-arm64.sh runs this script in an arm64 chroot). See docs/ISO.md.
#
# Usage (as root, on Debian 13, from the root of the already built repository):
#   make -C server -j"$(nproc)"          # lord-server and lord-sessiond (needs libssl-dev, freerdp3-dev, libsrtp2-dev and libusrsctp-dev: the remote desktop is WebRTC only; clang for lord-netperm's BPF)
#   (the themes: npm run build on the development machine; the .bundle.js files travel with the tree)
#   sudo tools/iso/build.sh [work folder]   # default /var/tmp/lordos-iso
#
# Result: <work>/out/lordos-live-<version>-<arch>.iso, lordos_<version>_<arch>.deb,
# lordos-hwdata_<snapshot date>_all.deb (the signed tested-hardware snapshot, which collins depends on),
# lordos-themes_<version>_all.deb (Classic, Workspaces and Luna, which collins recommends; 0.8.9.6.3),
# lordos-machines_<version>_<arch>.deb and lordos-databases_<version>_<arch>.deb (the optional apps' programs, for the
# release and the repository, never installed in the image; 0.8.9.6.3, docs/PACKAGES.md "Optional LordOS apps") and
# lordos-live-<version>-<arch>.sources.tsv (the image's source packages, tools/release/image-sources.sh)
set -eu

[ "$(id -u)" = 0 ] || { echo "build.sh: run as root (sudo)" >&2; exit 1; }
ROOT=$(pwd)
[ -f "$ROOT/package.json" ] && [ -d "$ROOT/server" ] || { echo "build.sh: run from the repository root" >&2; exit 1; }
VERSION=$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' package.json | head -1)
RELEASE="1.2 (Phoenix)"      # what people see: boot menu, os-release, About, Store
WORK=${1:-/var/tmp/lordos-iso}
MIRROR=${MIRROR:-http://deb.debian.org/debian}
SUITE=trixie
CH="$WORK/chroot"
IMG="$WORK/image"
OUT="$WORK/out"
ARCH=$(dpkg --print-architecture)
case "$ARCH" in
    # the CPU's microcode updates (Intel and AMD, non-free-firmware): without them the kernel keeps the BIOS's,
    # often years old, and reports CPU flaws it can't mitigate (MMIO Stale Data, SRBDS, GDS on an i9-10900)
    amd64) PKG_KERNEL=linux-image-amd64; PKGS_GRUB="grub-efi-amd64-bin grub-pc-bin"; GRUB_DIR=x86_64-efi; SQUASHFS_BCJ="-Xbcj x86"
           PKGS_MICROCODE="intel-microcode amd64-microcode"
           # NVIDIA's firmware for nouveau (0.8.10, approved by the maintainer 2026-12-06): Debian 13's kernel needs the
           # GSP firmware to drive an RTX 40 (Ada) at all, and an RTX 30 (Ampere) gets no acceleration without its GR
           # firmware; the live session and the installer run before the Store could offer it. 65 MB installed, amd64
           # only: the arm64 ISO's machines rarely carry an NVIDIA card (the Store offers it there when the kernel asks)
           PKGS_FIRMWARE_ARCH="firmware-nvidia-graphics"
           GRUB_META="grub-pc grub-efi-amd64" ;;
    # UEFI only. mksquashfs has no BCJ filter for 64-bit ARM ("arm" is the 32-bit instruction set)
    arm64) PKG_KERNEL=linux-image-arm64; PKGS_GRUB="grub-efi-arm64-bin"; GRUB_DIR=arm64-efi; SQUASHFS_BCJ=""; PKGS_MICROCODE=""; PKGS_FIRMWARE_ARCH=""; GRUB_META="grub-efi-arm64" ;;
    *) echo "build.sh: LordOS builds a live ISO for amd64 and arm64, not $ARCH" >&2; exit 1 ;;
esac
ISO="$OUT/lordos-live-$VERSION-$ARCH.iso"
DEB="$OUT/lordos_${VERSION}_$ARCH.deb"
T0=$(date +%s)

for t in debootstrap mksquashfs xorriso grub-mkrescue mformat dpkg-deb dpkg-query python3; do
    command -v "$t" >/dev/null || { echo "build.sh: missing $t (see docs/ISO.md, build packages)" >&2; exit 1; }
done
[ -d "/usr/lib/grub/$GRUB_DIR" ] || { echo "build.sh: missing /usr/lib/grub/$GRUB_DIR (see docs/ISO.md, build packages)" >&2; exit 1; }

# Live system packages. LordOS does not use GNOME or KDE: only what is below (xwayland only for X11 apps).
PKGS_BASE="$PKG_KERNEL initramfs-tools live-boot live-boot-initramfs-tools systemd-sysv udev kmod dbus dbus-user-session sudo locales tzdata
 iproute2 iputils-ping less nano ca-certificates apt dpkg passwd procps"
# command-line tools, the same in the ISO and the Raspberry Pi image (also Recommends of the collins package)
. "$ROOT/tools/iso/packages-tools.sh"
# gsettings-desktop-schemas: without it GTK 3 apps can't read gtk-theme from the keyfile backend
# lord-server writes, and they draw light Adwaita instead of LordOS / LordOS-dark (docs/WAYLAND.md)
# file: xdg-open (Chromium's "open the download") finds a file's type with it, else a browser opens every file; also a
# Depends of the collins package (tools/iso/mkdeb.sh OPENDEPS)
PKGS_LORDOS="systemd-zram-generator libwayland-server0 libwayland-client0 libxkbcommon0 xkb-data pipewire pipewire-pulse pipewire-alsa wireplumber rtkit polkitd pkexec
 alsa-ucm-conf wpasupplicant openvpn fonts-noto-core fonts-noto-cjk fonts-noto-color-emoji libthai-data
 skkdic rime-data-pinyin-simp fonts-dejavu-core
 libpoppler-glib8t64 libarchive13t64 poppler-data cups avahi-daemon libnss-mdns
 libtesseract5 tesseract-ocr-eng tesseract-ocr-spa tesseract-ocr-por tesseract-ocr-fra tesseract-ocr-ita libpipewire-0.3-0t64
 libhunspell-1.7-0 hunspell-en-us hunspell-es hunspell-pt-br
 libavcodec61 libavformat61 libavutil59 libswscale8 libswresample5 libva2 libva-drm2 mesa-va-drivers
 bluez libspa-0.2-bluetooth power-profiles-daemon systemd-timesyncd shared-mime-info file
 gsettings-desktop-schemas xwayland pciutils usbutils"
# firmware-mediatek and firmware-intel-graphics were split out of firmware-misc-nonfree, which only Recommends
# them, and this list installs without Recommends: without them a MediaTek MT7921/MT7922 card binds mt7921e but
# never gets a Wi-Fi interface (#227) and i915 runs without its DMC firmware (server/tests/iso_firmware_test.mjs)
# firmware-intel-sound (#345, #332): the SST sound DSPs older than Sound Open Firmware (Bay Trail and Cherry Trail
# laptops and Chromebooks, Skylake and Kaby Lake's dsp_fw_*); Debian's kernel drives Bay Trail sound only with it
PKGS_FIRMWARE="firmware-amd-graphics firmware-misc-nonfree firmware-iwlwifi firmware-realtek firmware-atheros
 firmware-brcm80211 firmware-mediatek firmware-intel-graphics firmware-sof-signed firmware-intel-sound wireless-regdb bluez-firmware"
PKGS_GPU="libgl1-mesa-dri libegl1 libgles2 libgbm1 mesa-vulkan-drivers mesa-utils vulkan-tools glmark2-es2-wayland"
# preinstalled browsers (Linux apps; they draw their own bar with LordOS's window buttons, see docs/WAYLAND.md)
PKGS_APPS="foot featherpad qt6-wayland chromium firefox-esr"
# The toolkit audit (lordos-testbench --toolkits, docs/TOOLKIT-AUDIT.md) and every Python GTK or Qt app: the GTK 3 and
# GTK 4 bindings and typelibs, PyQt5 and PyQt6, and Qt's Wayland plugins (without them a Qt app falls back to X11).
# qgnomeplatform-qt5/-qt6: the Qt platform theme lord-server names (QT_QPA_PLATFORMTHEME=gnome, server/src/wl/toolkitenv.h),
# with which Qt 5 and Qt 6 apps follow LordOS's dark mode. Also Recommends of the collins package (tools/iso/mkdeb.sh).
# librsvg2-common: gdk-pixbuf's SVG loader, a Recommends of libgtk-3-0 and libgtk-4-1 that --no-install-recommends
# leaves out. Adwaita's symbolic icons are SVG only, so without it every GTK 3 and GTK 4 app (GNOME Web's header bar)
# drew the missing-image placeholder instead of its icons.
PKGS_TOOLKITS="python3-gi gir1.2-gtk-3.0 gir1.2-gtk-4.0 python3-pyqt5 python3-pyqt6 qtwayland5 qt6-wayland
 qgnomeplatform-qt5 qgnomeplatform-qt6 librsvg2-common"
# the disk installer (server/src/install): partition, format, copy and grub (UEFI and BIOS on amd64, UEFI on
# arm64). efibootmgr and os-prober are for installing in free space: the boot entry and the other system's menu entry.
# xfsprogs and btrfs-progs (0.8.10, approved by the maintainer 2026-12-05): mkfs.xfs and mkfs.btrfs for the advanced
# mount points ("Choose partitions"), and fsck.xfs/btrfs in the installed copy (the target is this image's copy)
# ntfs-3g (0.8.10, approved by the maintainer 2026-12-06): ntfsresize for Disks' resize ("make room for LordOS"
# next to Windows), run contained (server/src/disk/fstool.c). Making and renaming NTFS stay the Store's Disk Formats
# item's: disk-format/disk-label and lord.disks.tools() check its marker, not the program. Mounting NTFS stays the
# kernel's ntfs3 (disk-mount names the type), never ntfs-3g's FUSE helper.
PKGS_INSTALLER="gdisk dosfstools e2fsprogs xfsprogs btrfs-progs ntfs-3g squashfs-tools util-linux grub-common grub2-common efibootmgr os-prober $PKGS_GRUB"
# the boot splash (the LordOS Plymouth theme comes in the collins package; plymouth-label draws the
# password prompt's text for encrypted disks)
PKGS_SPLASH="plymouth plymouth-label"
# GRUB's firmware package for the installed system (0.8.10, approved by the maintainer 2026-12-06; src/pkg/grubmeta.h):
# the installer installs grub-pc after a Legacy BIOS install or grub-efi-amd64 (grub-efi-arm64) after a UEFI one, so
# Debian's GRUB updates rewrite the boot loader. Not installed here (they conflict, and the live system is both): their
# .deb files, of the same version as the -bin packages in PKGS_INSTALLER, wait in /usr/lib/collins/installer/grub (GRUB_META); ucf
# is what they need besides those
PKGS_INSTALLER_GRUB="ucf"
# guest tools for VMware virtual machines (power operations from the hypervisor, time sync, guest IP
# report). The base package only: open-vm-tools-desktop targets X11 (no clipboard sharing or automatic
# resize yet). Its units carry ConditionVirtualization=vmware, so they don't run anywhere else.
# qemu-guest-agent for QEMU/KVM guests (LordOS in Machines, docs/VIRTUALIZATION.md 6.17; Proxmox): shut down, the
# guest's address and name for the host. Debian's udev rule starts it only when the org.qemu.guest_agent.0 port exists
# (BindsTo that device), so it never runs on a computer or a machine without it.
PKGS_VM="open-vm-tools qemu-guest-agent"
# the SSH server, installed but off, as in the Raspberry Pi image: Settings → Sharing → "Remote login (SSH)"
# makes this computer's host keys and turns it on for good (ssh-set on, server/src/remote/ssh_admin.c).
# openssh-sftp-server too: scp and sftp need it
PKGS_SSH="openssh-server openssh-sftp-server"

# CollinS OS confirmed hardware & usability fixes (Latitude E5450 NVIDIA Tesla 535, UDisks2, FUSE2/3 + i386, GDebi, MTP, 7zip/unrar, VLC, VA-API)
PKGS_COLLINS="wine wine64 wine32:i386 winetricks libwine libwine:i386 fonts-wine libgl1-mesa-dri:i386 libgl1:i386 mesa-vulkan-drivers:i386 libvulkan1 libvulkan1:i386 libasound2-plugins:i386 libsdl2-2.0-0:i386 libfreetype6:i386 udisks2 exfatprogs smartmontools fuse3 libfuse3-4 libfuse2t64 libfuse2t64:i386 gdebi gvfs gvfs-backends gvfs-fuse libmtp-runtime mtp-tools 7zip unrar vlc lutris i965-va-driver intel-media-va-driver vainfo"
if [ "$ARCH" = "amd64" ]; then
    PKGS_COLLINS="$PKGS_COLLINS"
fi


PKGS_COLLINS="$PKGS_COLLINS jmtpfs android-file-transfer gparted gnome-disk-utility libglib2.0-bin"
echo "== CollinS $VERSION: live ISO in $WORK"
umount_all() {
    for m in var/cache/apt/archives dev/pts dev proc sys run; do mountpoint -q "$CH/$m" 2>/dev/null && umount -l "$CH/$m" || true; done
}
trap umount_all EXIT
umount_all
rm -rf "$CH" "$IMG"
mkdir -p "$CH" "$IMG/live" "$IMG/boot/grub" "$OUT"
mkdir -p "$WORK/debs/partial"

# 1. the LordOS packages: collins and the tested-hardware snapshot it depends on (docs/BENCHMARK.md)
sh tools/iso/mkdeb.sh "$DEB"
HWDEB=$(sh tools/iso/mkdeb-hwdata.sh "$OUT")
echo "   $(basename "$HWDEB")"
# (0.8.9.6.3) Classic, Workspaces and Luna: their own package with its own signed manifest (docs/SIGNING.md "Package
# manifests"), a Recommends of lordos; installed here by name, since the image installs no Recommends
THDEB=$(sh tools/iso/mkdeb-themes.sh "$OUT")
echo "   $(basename "$THDEB")"
# (0.8.9.6.3) Machines' and Databases' programs: optional apps a new system doesn't have (the Store installs them; an
# upgrade from a collins that still had them installs them as lordos's new Recommends). Built for the release, not installed
for s in machines databases; do
    OPTDEB=$(sh "tools/iso/mkdeb-$s.sh" "$OUT") || exit 1
    echo "   $(basename "$OPTDEB")"
done
# rclone for Cloud (docs/CLOUD.md 3.1): rclone's signed release binary, repackaged by tools/iso/mkdeb-rclone.sh <folder> <arch>; RCLONE_DEB names it,
# else the newest lordos-rclone_*_<arch>.deb in the output folder
RCDEB=${RCLONE_DEB:-$(ls "$OUT"/lordos-rclone_*_"$ARCH".deb 2>/dev/null | sort -V | tail -n 1)}
[ -f "$RCDEB" ] || { echo "no lordos-rclone_<version>_$ARCH.deb: build it with tools/iso/mkdeb-rclone.sh $OUT $ARCH (downloads and checks rclone's signed release), or set RCLONE_DEB" >&2; exit 1; }
echo "   $(basename "$RCDEB")"

# 2. sistema base
echo "== debootstrap $SUITE (minbase)"
debootstrap --cache-dir="$WORK/debs" --variant=minbase --components=main,contrib,non-free,non-free-firmware \
    "$SUITE" "$CH" "$MIRROR" > "$WORK/debootstrap.log" 2>&1 || { tail -20 "$WORK/debootstrap.log"; exit 1; }

cat > "$CH/etc/apt/sources.list" <<EOF
deb $MIRROR $SUITE main contrib non-free non-free-firmware
deb $MIRROR $SUITE-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security $SUITE-security main contrib non-free non-free-firmware
EOF
# CollinS: the 7.3 LTS kernel and newer firmware from Debian's backports. The pin holds the kernel on 7.3,
# and stays on the installed system, so apt upgrade brings 7.3 fixes and never moves to a later series
echo "deb $MIRROR $SUITE-backports main contrib non-free non-free-firmware" > "$CH/etc/apt/sources.list.d/collins-backports.list"
cat > "$CH/etc/apt/preferences.d/collins-kernel.pref" <<EOF
Package: src:linux src:linux-signed-amd64 src:linux-signed-arm64
Pin: version 7.3.*
Pin-Priority: 900

Package: src:firmware-nonfree src:linux-base
Pin: release n=$SUITE-backports
Pin-Priority: 900
EOF
echo CollinS-live > "$CH/etc/hostname"
# networking is handled by LordOS (its own DHCP): no ifupdown or system interfaces (live-boot writes
# its own on boot; lordos-live-prep resets it to just lo)
mkdir -p "$CH/etc/network"; printf 'auto lo\niface lo inet loopback\n' > "$CH/etc/network/interfaces"
printf '127.0.0.1\tlocalhost\n127.0.1.1\tCollinS-live\n::1\tlocalhost ip6-localhost ip6-loopback\n' > "$CH/etc/hosts"
# no systemd-resolved: LordOS networking writes /etc/resolv.conf (a regular file, not a symlink)
rm -f "$CH/etc/resolv.conf"; cp /etc/resolv.conf "$CH/etc/resolv.conf" 2>/dev/null || : > "$CH/etc/resolv.conf"
# keep dpkg from starting services inside the chroot
printf '#!/bin/sh\nexit 101\n' > "$CH/usr/sbin/policy-rc.d"; chmod 755 "$CH/usr/sbin/policy-rc.d"

mount --bind /dev "$CH/dev"; mount -t devpts devpts "$CH/dev/pts"
mount -t proc proc "$CH/proc"; mount -t sysfs sysfs "$CH/sys"; mount -t tmpfs tmpfs "$CH/run"
in_ch() { chroot "$CH" env DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 PATH=/usr/sbin:/usr/bin:/sbin:/bin "$@"; }

echo "== paquetes"
mount --bind "$WORK/debs" "$CH/var/cache/apt/archives"
echo 'Acquire::Retries "10";' > "$CH/etc/apt/apt.conf.d/80collins-retries"
[ "$ARCH" = "amd64" ] && in_ch dpkg --add-architecture i386
in_ch apt-get update -q > "$WORK/apt.log" 2>&1
# shellcheck disable=SC2086
in_ch apt-get install -y -q --no-install-recommends $PKGS_BASE $PKGS_TOOLS $PKGS_LORDOS $PKGS_FIRMWARE $PKGS_FIRMWARE_ARCH $PKGS_MICROCODE $PKGS_GPU $PKGS_APPS $PKGS_TOOLKITS $PKGS_INSTALLER $PKGS_INSTALLER_GRUB $PKGS_SPLASH $PKGS_VM $PKGS_SSH $PKGS_COLLINS \
    >> "$WORK/apt.log" 2>&1 || { tail -30 "$WORK/apt.log"; exit 1; }
# the firmware packages' .deb files, the exact version of the installed -bin ones (grub-pc Depends grub-pc-bin (= v))
GV=$(chroot "$CH" dpkg-query -W -f '${Version}' grub-common)
mkdir -p "$CH/usr/lib/collins/installer/grub"
for p in $GRUB_META; do
    in_ch sh -c "cd /usr/lib/collins/installer/grub && apt-get download -q '$p=$GV'" >> "$WORK/apt.log" 2>&1 ||
        { echo "build.sh: could not download $p $GV (see $WORK/apt.log)" >&2; exit 1; }
done
chmod 644 "$CH"/usr/lib/collins/installer/grub/*.deb
cp "$DEB" "$CH/tmp/lordos.deb"
cp "$HWDEB" "$CH/tmp/lordos-hwdata.deb"
cp "$RCDEB" "$CH/tmp/lordos-rclone.deb"
cp "$THDEB" "$CH/tmp/lordos-themes.deb"
in_ch apt-get install -y -q --no-install-recommends /tmp/lordos-hwdata.deb /tmp/lordos-rclone.deb /tmp/lordos.deb /tmp/lordos-themes.deb >> "$WORK/apt.log" 2>&1 || { tail -30 "$WORK/apt.log"; exit 1; }
# the browsers' defaults (their own bar with LordOS's window buttons), shared with the Pi image
sh tools/iso/browser-defaults.sh "$CH"
install -D -m 644 tools/iso/rootfs/etc/wireplumber/wireplumber.conf.d/lordos-bluez.conf "$CH/etc/wireplumber/wireplumber.conf.d/lordos-bluez.conf"
# a Bluetooth headset plays in high fidelity until its microphone is chosen (issue #78, docs/SOUND.md)
install -D -m 644 tools/iso/rootfs/etc/wireplumber/wireplumber.conf.d/lordos-bluez-profiles.conf "$CH/etc/wireplumber/wireplumber.conf.d/lordos-bluez-profiles.conf"
install -D -m 644 tools/iso/rootfs/etc/wireplumber/wireplumber.conf.d/lordos-volume.conf "$CH/etc/wireplumber/wireplumber.conf.d/lordos-volume.conf"
install -D -m 644 tools/iso/rootfs/etc/polkit-1/rules.d/49-collins-udisks-mount.rules "$CH/etc/polkit-1/rules.d/49-collins-udisks-mount.rules"
install -D -m 644 tools/iso/rootfs/etc/xdg/mimeapps.list "$CH/etc/xdg/mimeapps.list"
install -D -m 644 tools/iso/rootfs/etc/skel/.config/fetch/logo.txt "$CH/etc/skel/.config/fetch/logo.txt"
if [ -n "${FETCH_DIR:-}" ]; then      # the fetch program itself, built by tools/build-collins.sh
    install -D -m 755 "$FETCH_DIR/fetch" "$CH/usr/local/bin/fetch"
    install -D -m 644 "$FETCH_DIR/LICENSE" "$CH/usr/share/doc/fetch/copyright"
fi
install -D -m 644 tools/iso/rootfs/etc/modules-load.d/collins-fuse.conf "$CH/etc/modules-load.d/collins-fuse.conf"
install -D -m 755 tools/iso/rootfs/usr/local/bin/phone "$CH/usr/local/bin/phone"
# a phone (USB "File transfer") is mounted by itself when plugged in: Files lists it under /media/<user>/Phone
install -D -m 755 tools/iso/rootfs/usr/libexec/collins-phone "$CH/usr/libexec/collins-phone"
install -D -m 644 tools/iso/rootfs/etc/default/collins-phone "$CH/etc/default/collins-phone"
install -D -m 755 tools/iso/rootfs/usr/libexec/collins-media-dirs "$CH/usr/libexec/collins-media-dirs"
install -D -m 644 tools/iso/rootfs/usr/lib/systemd/user/collins-phone-watch.service "$CH/usr/lib/systemd/user/collins-phone-watch.service"
install -D -m 644 tools/iso/rootfs/usr/lib/systemd/system/collins-media-dirs.service "$CH/usr/lib/systemd/system/collins-media-dirs.service"
install -D -m 644 tools/iso/rootfs/etc/pipewire/pipewire-pulse.conf.d/lordos-no-modules.conf "$CH/etc/pipewire/pipewire-pulse.conf.d/lordos-no-modules.conf"
# OS drives (another Linux on this computer) read/write in Files: collins-osdrive, its own package so updates reach it
OSVER=1.0.0
bash tools/build-osdrive-deb.sh "$OSVER" "$OUT"
cp "$OUT/collins-osdrive_${OSVER}_all.deb" "$CH/tmp/collins-osdrive.deb"
# collins-branding depends on each CollinS fix, so installed systems get new ones as a normal upgrade
BRVER=1.8.0
bash tools/build-branding-deb.sh "$BRVER" "$OUT"
cp "$OUT/collins-branding_${BRVER}_all.deb" "$CH/tmp/collins-branding.deb"
in_ch apt-get install -y -q --no-install-recommends /tmp/collins-osdrive.deb /tmp/collins-branding.deb >> "$WORK/apt.log" 2>&1 || { tail -30 "$WORK/apt.log"; exit 1; }
rm -f "$CH/tmp/collins-osdrive.deb" "$CH/tmp/collins-branding.deb"
rm -f "$CH/tmp/lordos.deb" "$CH/tmp/lordos-hwdata.deb" "$CH/tmp/lordos-rclone.deb" "$CH/tmp/lordos-themes.deb"



# ONLYOFFICE (about 280 MB, kept for the next run)
if [ "$ARCH" = amd64 ]; then
    echo "== ONLYOFFICE Desktop Editors"
    [ -s "$WORK/onlyoffice.deb" ] || { curl -fL -C - https://github.com/ONLYOFFICE/DesktopEditors/releases/latest/download/onlyoffice-desktopeditors_amd64.deb -o "$WORK/onlyoffice.part" && mv "$WORK/onlyoffice.part" "$WORK/onlyoffice.deb"; }
    cp "$WORK/onlyoffice.deb" "$CH/tmp/onlyoffice.deb"
    in_ch apt-get install -y -q --no-install-recommends /tmp/onlyoffice.deb >> "$WORK/apt.log" 2>&1
    rm -f "$CH/tmp/onlyoffice.deb"
fi
# Install LocalSend out of the box (latest amd64 .deb from GitHub releases)
if [ "$ARCH" = "amd64" ]; then
    echo "== installing LocalSend"
    LS_URL=$(curl -fsSL https://api.github.com/repos/localsend/localsend/releases/latest | grep -oE 'https://[^"]+linux-x86-64\.deb' | head -n 1)
    if [ -n "$LS_URL" ]; then
        { [ -s "$WORK/localsend.deb" ] || { curl -fL -C - "$LS_URL" -o "$WORK/localsend.part" && mv "$WORK/localsend.part" "$WORK/localsend.deb"; }; } && cp "$WORK/localsend.deb" "$CH/tmp/localsend.deb" && \
        in_ch apt-get install -y -q --no-install-recommends /tmp/localsend.deb >> "$WORK/apt.log" 2>&1 || true
        rm -f "$CH/tmp/localsend.deb"
    fi
fi

# SSH off, and no host keys in the image: every computer installed from this ISO would share them
# (Remote login makes its own with ssh-keygen -A when turned on)
rm -f "$CH/etc/ssh/ssh_host_"*
in_ch systemctl disable ssh.service ssh.socket > /dev/null 2>&1 || true

# 3. configuration
echo "== configuration"
# the system's name; diverted so a Debian update does not bring the old one back
in_ch dpkg-divert --local --no-rename --divert /usr/lib/os-release.debian --add /usr/lib/os-release
cat > "$CH/usr/lib/os-release" <<OSREL
PRETTY_NAME="CollinS $RELEASE"
NAME="CollinS"
VERSION_ID="1.2"
VERSION="$RELEASE"
VERSION_CODENAME=phoenix
COLLINS_VERSION_FULL=1.2
ID=collins
ID_LIKE=debian
DEBIAN_CODENAME=trixie
HOME_URL="https://collins-os.netlify.app/"
OSREL
cat > "$CH/etc/locale.gen" <<'EOF'
es_ES.UTF-8 UTF-8
es_AR.UTF-8 UTF-8
es_MX.UTF-8 UTF-8
en_US.UTF-8 UTF-8
pt_BR.UTF-8 UTF-8
fr_FR.UTF-8 UTF-8
it_IT.UTF-8 UTF-8
EOF
in_ch locale-gen > /dev/null
echo 'LANG=en_US.UTF-8' > "$CH/etc/default/locale"     # English by default (lordos-live-prep switches it)
ln -sf /usr/share/zoneinfo/UTC "$CH/etc/localtime"; echo UTC > "$CH/etc/timezone"

# ping without root (in the live system the executable's cap_net_raw capability does not survive)
echo 'net.ipv4.ping_group_range = 0 2147483647' > "$CH/etc/sysctl.d/50-lordos-ping.conf"

# live session user: no password, passwordless sudo. Logs in automatically (lord-sessiond
# autologin); locking the screen unlocks again with the empty password (only on the monitor and
# only for the autologin user; see docs/SESSIONS.md)
in_ch useradd -m -s /bin/bash -c "CollinS" -G sudo,audio,video,input,render,lpadmin,pipewire,plugdev collins
in_ch passwd -d collins > /dev/null
mkdir -p "$CH/etc/lordos"
printf '# Live ISO: logs in automatically as the collins user. The installed system uses the login screen.\nAUTOLOGIN=collins\n' > "$CH/etc/lordos/session.conf"
# the login screen's system user (lord-sessiond also creates it if missing)
in_ch useradd --system --home-dir /var/lib/lordos-greeter --create-home --shell /usr/sbin/nologin --comment LordOS lordos-greeter
in_ch usermod -aG render,video lordos-greeter
install -m 440 tools/iso/rootfs/etc/sudoers.d/lordos-live "$CH/etc/sudoers.d/lordos-live"
mkdir -p "$CH/var/lib/systemd/linger"; : > "$CH/var/lib/systemd/linger/collins"
# user PipeWire (the packages already enable the global units; just in case)
in_ch systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service > /dev/null 2>&1 || true
# LordOS on tty1 instead of the text login; the other consoles remain (Ctrl+Alt+F2)
in_ch systemctl enable lordos.service > /dev/null
in_ch systemctl enable lord-netperm.service > /dev/null
in_ch systemctl enable lord-fand.service > /dev/null     # fans by temperature (docs/FANS.md)
# bluetoothd from boot, so a paired mouse or keyboard reconnects at the login screen (bluez's postinst does
# it too; made sure, as on the Pi; docs/SETTINGS.md, "Bluetooth")
in_ch systemctl enable bluetooth.service > /dev/null
in_ch systemctl enable collins-media-dirs.service > /dev/null
in_ch systemctl --global enable collins-phone-watch.service > /dev/null
in_ch systemctl enable lordos-autoinstall.service > /dev/null   # runs only with lordos.auto=1 (docs/UNATTENDED.md)
in_ch systemctl mask getty@tty1.service > /dev/null
# the boot splash: the LordOS theme (the initramfs below is built with it); docs/ISO.md, "Boot splash"
in_ch plymouth-set-default-theme lordos
# quiet and faster boot
in_ch systemctl mask systemd-networkd-wait-online.service > /dev/null 2>&1 || true
printf 'root:lordos\n' | in_ch chpasswd     # emergency console: root / collins (documented)

rm -f "$CH/usr/sbin/policy-rc.d"
# the image's source packages and versions, published next to it (docs/SOURCE-OFFER.md); before the APT lists
# go, so each package's origin is read from them
sh tools/release/image-sources.sh "$CH" "$OUT/lordos-live-$VERSION-$ARCH.sources.tsv"
umount "$CH/var/cache/apt/archives"
in_ch apt-get clean
rm -rf "$CH/var/lib/apt/lists/"* "$CH/var/cache/apt/"*.bin "$CH/tmp/"* "$CH/var/log/"*.log
: > "$CH/etc/resolv.conf"
: > "$CH/etc/machine-id"     # generated on every boot
in_ch update-initramfs -u > /dev/null 2>&1
# /etc/.updated and /var/.updated: without them every live boot ran ldconfig.service and
# systemd-update-done (ConditionNeedsUpdate= compares them with /usr's time), about 7 s on VM 117.
# The ld.so cache is already current (dpkg's triggers); written last, after every change to /usr.
in_ch ldconfig
in_ch /usr/lib/systemd/systemd-update-done
umount_all

# 4. kernel, initramfs and squashfs
echo "== squashfs"
KVER=$(ls "$CH/boot" | sed -n 's/^vmlinuz-//p' | sort -V | tail -1)
cp "$CH/boot/vmlinuz-$KVER" "$IMG/live/vmlinuz"
cp "$CH/boot/initrd.img-$KVER" "$IMG/live/initrd.img"
rm -f "$IMG/live/filesystem.squashfs"
# shellcheck disable=SC2086 # $SQUASHFS_BCJ: empty, or an option and its value
mksquashfs "$CH" "$IMG/live/filesystem.squashfs" -comp xz $SQUASHFS_BCJ -b 1M -noappend

# 5. grub (BIOS + UEFI in the same hybrid ISO on amd64; UEFI on arm64: grub-mkrescue builds for the
# platforms it finds in /usr/lib/grub). GRUB menus are English; the entries with a
# language name pass lordos.lang to lordos-live-prep (English is the default).
# The LordOS boot menu theme (dark, small crown, rounded selection); "safe mode" boots
# without the splash (text), the other entries with it.
# Legacy BIOS (0.8.0 bug): the theme's terminal font was Inter, a proportional font, and GRUB's
# gfxterm corrupts its own memory with it at 640x480, the mode "auto" falls back to on BIOS (VBE)
# when the display has no EDID (the VMware-compatible display): VMware triple-faulted when the
# timeout fired, QEMU hung at the menu. The theme now uses GRUB's fixed-width Unifont for the
# terminal, and BIOS asks for 1024x768 or 800x600 first (the theme's layout fits; 640x480 still
# works). UEFI is unchanged (GOP, native mode). docs/ISO.md, "Firmware and displays".
install -d "$IMG/boot/grub/themes/lordos"
install -m 644 tools/iso/grub/lordos/theme.txt tools/iso/grub/lordos/*.png tools/iso/grub/lordos/*.pf2 "$IMG/boot/grub/themes/lordos/"
cat > "$IMG/boot/grub/grub.cfg" <<EOF
set default=0
set timeout=5
insmod all_video
insmod gfxterm
insmod png
loadfont unicode
if [ "\$grub_platform" = pc ]; then
    set gfxmode=1024x768x32,800x600x32,auto
else
    set gfxmode=auto
fi
set gfxpayload=keep
terminal_output gfxterm
loadfont /boot/grub/themes/lordos/inter-regular-14.pf2
loadfont /boot/grub/themes/lordos/inter-regular-16.pf2
loadfont /boot/grub/themes/lordos/inter-semibold-16.pf2
set theme=/boot/grub/themes/lordos/theme.txt
# while an entry loads (the kernel and initrd from the stick or DVD take seconds), GRUB's terminal shows: with the
# theme's backdrop as its background it looks like the menu without its entries, not a black box over them (rc1)
background_image /boot/grub/themes/lordos/background.png
menuentry "CollinS $RELEASE · live" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 splash vt.global_cursor_default=0 lordos.lang=en
    initrd /live/initrd.img
}
menuentry "Check this computer · nothing is installed" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 splash vt.global_cursor_default=0 lordos.check=1 lordos.lang=en
    initrd /live/initrd.img
}
menuentry "CollinS $RELEASE · safe mode: no GPU" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 nosplash lordos.gpu=0 lordos.lang=en
    initrd /live/initrd.img
}
menuentry "CollinS $RELEASE · Español" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 splash vt.global_cursor_default=0 lordos.lang=es
    initrd /live/initrd.img
}
menuentry "CollinS $RELEASE · Português" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 splash vt.global_cursor_default=0 lordos.lang=pt
    initrd /live/initrd.img
}
menuentry "CollinS $RELEASE · Français" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 splash vt.global_cursor_default=0 lordos.lang=fr
    initrd /live/initrd.img
}
menuentry "CollinS $RELEASE · copy to RAM: the USB drive can be removed" {
    linux /live/vmlinuz boot=live components quiet loglevel=3 splash vt.global_cursor_default=0 toram lordos.lang=en
    initrd /live/initrd.img
}
menuentry "Install automatically · erases the disk named in your config file" {
    linux /live/vmlinuz boot=live components loglevel=3 nosplash lordos.auto=1 lordos.lang=en console=tty1 console=ttyS0,115200
    initrd /live/initrd.img
}
EOF
echo "== ISO"
rm -f "$ISO"
# grub-mkrescue prints nothing while it writes, so the bar follows the size of the ISO file against the size of
# what goes into it (the ISO is those files plus a few MB of boot images)
total=$(du -sb "$IMG" | cut -f1)
grub-mkrescue -o "$ISO" "$IMG" -- -volid COLLINSLIVE > "$WORK/grub-mkrescue.log" 2>&1 &
mk=$!
last=-1
while kill -0 "$mk" 2>/dev/null; do
    cur=$(stat -c %s "$ISO" 2>/dev/null || echo 0)
    pct=$(( cur * 100 / total ))
    if [ "$pct" -gt 99 ]; then pct=99; fi
    if [ -t 1 ]; then
        fill=$(( pct * 40 / 100 ))
        printf '\r[%s%s] %3d%%  %d / %d MB ' "$(printf '%*s' "$fill" '' | tr ' ' '#')" "$(printf '%*s' $(( 40 - fill )) '' | tr ' ' '.')" "$pct" $(( cur / 1048576 )) $(( total / 1048576 ))
    elif [ $(( pct / 10 )) -ne "$last" ]; then
        last=$(( pct / 10 )); echo "   ISO $pct%"
    fi
    sleep 1
done
if wait "$mk"; then
    if [ -t 1 ]; then printf '\r[%s] 100%%  %d MB            \n' "$(printf '%*s' 40 '' | tr ' ' '#')" $(( $(stat -c %s "$ISO") / 1048576 )); fi
else
    echo; tail -20 "$WORK/grub-mkrescue.log"; exit 1
fi
(cd "$OUT" && sha256sum "$(basename "$ISO")" > "$(basename "$ISO").sha256")

T1=$(date +%s)
echo "== done in $(( (T1 - T0) / 60 )) min $(( (T1 - T0) % 60 )) s"
ls -l "$ISO" "$DEB"
echo "squashfs: $(du -h "$IMG/live/filesystem.squashfs" | cut -f1) · uncompressed system: $(du -sh --exclude=proc --exclude=sys "$CH" | cut -f1)"
