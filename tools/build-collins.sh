#!/usr/bin/env bash
# build-collins.sh - builds the CollinS ISO inside a Debian 13 chroot, from an Ubuntu host.
# The CollinS changes live in the source itself: this script only builds what is checked out.
#
#   sudo bash tools/build-collins.sh
#   sudo BUILD_DIR=/media/collins/DRIVE/cb bash tools/build-collins.sh   # another ext4 drive
#
# Safe to run again after a network drop: downloaded packages are kept.
set -euo pipefail

SRC=${SRC:-$(cd "$(dirname "$0")/.." && pwd)}
BUILD_DIR=${BUILD_DIR:-/var/tmp/collins-builder}
B="$BUILD_DIR/deb13"
BS="$SRC/tools/iso/build.sh"

die() { echo "STOP: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "run it with sudo"
[ -f "$SRC/package.json" ] || die "no source at $SRC (set SRC=/path/to/source)"
case "$BUILD_DIR" in *" "*) die "BUILD_DIR must not contain spaces" ;; esac

grep -q '^PKGS_COLLINS=' "$BS" || die "your CollinS package list is missing from build.sh"

# 2. Disk checks (before anything gets downloaded)
mkdir -p "$BUILD_DIR"
fs=$(findmnt -no FSTYPE -T "$BUILD_DIR")
case "$fs" in ext4|btrfs|xfs) ;; *) die "$BUILD_DIR is on $fs. Use an ext4/btrfs/xfs drive, not NTFS/exFAT" ;; esac
if findmnt -no OPTIONS -T "$BUILD_DIR" | grep -qE '(^|,)(nodev|noexec)(,|$)'; then
    die "run: sudo mount -o remount,dev,suid,exec $(findmnt -no TARGET -T "$BUILD_DIR")"
fi
need=18
[ -f "$B/.collins-ready" ] && need=6
need=$((need+3))     # ONLYOFFICE takes about 1 GB installed, plus copies
need=${MIN_GB:-$need}
free=$(df --output=avail -BG "$BUILD_DIR" | tail -1 | tr -dc '0-9')
[ "$free" -ge "$need" ] || die "only ${free} GB free at $BUILD_DIR, want ${need} GB (free space, or set BUILD_DIR to a bigger drive)"

# 3. Debian 13 builder
if ! command -v debootstrap >/dev/null || ! command -v rsync >/dev/null ||
   [ ! -f /usr/share/keyrings/debian-archive-keyring.gpg ]; then
    apt-get install -y debootstrap debian-archive-keyring rsync
fi

unmount_all() {
    awk -v b="$B/" 'index($2, b) == 1 {print $2}' /proc/mounts | sort -r |
        while read -r m; do umount -l "$m" 2>/dev/null || true; done
}
unmount_all

if [ ! -f "$B/.collins-ready" ]; then
    if grep -q " $B/" /proc/mounts; then die "something is still mounted under $B: reboot, then run again"; fi
    rm -rf "$B"
    mkdir -p "$BUILD_DIR/debs"
    echo "== creating the Debian 13 builder"
    debootstrap --cache-dir="$BUILD_DIR/debs" --components=main,contrib,non-free,non-free-firmware \
        trixie "$B" http://deb.debian.org/debian
    touch "$B/.collins-ready"
fi

# CollinS signing key: made once, kept on this computer, copied into the builder only while it builds
KEYDIR="$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)/.config/collins-release"
KEY="$KEYDIR/release-ed25519.key.pem"
command -v openssl >/dev/null || die "openssl is needed: sudo apt install openssl"
if [ ! -f "$KEY" ]; then
    install -d -m 700 "$KEYDIR"
    (umask 077; openssl genpkey -algorithm ed25519 -out "$KEY")
    chown -R "${SUDO_USER:-root}:" "$KEYDIR"
    echo "== new CollinS signing key: $KEY (back it up, never put it in git)"
fi

trap 'rm -f "$B/root/release.key.pem" "$B/root/release.pub.pem"; unmount_all' EXIT
mount --rbind /dev "$B/dev"; mount --make-rslave "$B/dev"
mount -t proc proc "$B/proc"
mount --rbind /sys "$B/sys"; mount --make-rslave "$B/sys"
rm -f "$B/etc/resolv.conf"; cp -L /etc/resolv.conf "$B/etc/resolv.conf"

# 4. Copy your source in. Ubuntu-compiled objects stay behind.
echo "== copying the source"
mkdir -p "$B/src"
# 'P' = keep what the last run downloaded, so it is not fetched again
rsync -a --no-owner --no-group --delete --exclude=/.git --exclude=/server/build \
    --filter='P /node_modules/***' --filter='P /third_party/audiocpp/***' \
    --filter='P /third_party/ncnn/***' --filter='P /third_party/whispercpp/***' "$SRC/" "$B/src/"
cat > "$B/root/inner.sh" <<'INNER'
#!/bin/bash
set -euo pipefail
umask 022    # Ubuntu's 002 leaves built programs group-writable
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin

cat > /etc/apt/sources.list <<EOF
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF
echo 'Acquire::Retries "10";' > /etc/apt/apt.conf.d/80retries
dpkg --add-architecture i386
echo "== build tools"
apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates curl gnupg unzip git python3 python3-pil python3-fonttools librsvg2-bin nodejs npm \
  build-essential clang cmake pkg-config nasm glslc spirv-headers \
  gcc-mingw-w64-x86-64-posix binutils-mingw-w64-x86-64 \
  debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin grub-common mtools dosfstools lintian \
  libgbm-dev libegl-dev libgles-dev libssl-dev libpoppler-glib-dev libarchive-dev libcairo2-dev libfontconfig-dev \
  libavcodec-dev libavformat-dev libavutil-dev libswscale-dev libswresample-dev libva-dev \
  libsrtp2-dev libusrsctp-dev libtesseract-dev libpipewire-0.3-dev libsystemd-dev libvulkan-dev \
  freerdp3-dev libwayland-dev libwayland-bin wayland-protocols libxkbcommon-dev libxcb1-dev

cd /src
sh -n tools/iso/build.sh

echo "== checking every package name exists in Debian 13"
block=$(sed -n '/^PKGS_COLLINS=/,/^fi$/{p;/^fi$/q}' tools/iso/build.sh)
ARCH=amd64; eval "$block"
apt-get -s install --no-install-recommends $PKGS_COLLINS jmtpfs > /tmp/preflight.log 2>&1 ||
    { tail -25 /tmp/preflight.log; echo "STOP: fix the package named above"; exit 1; }

echo "== compiling (inside Debian 13)"
[ -d third_party/audiocpp ] || sh tools/tts/fetch-audiocpp.sh
[ -d third_party/ncnn ] || sh tools/upscale/fetch-ncnn.sh
[ -d third_party/whispercpp ] || sh tools/stt/fetch-whispercpp.sh
[ -d node_modules/esbuild ] || npm install
npm run build
PUBHEX=$(openssl pkey -pubin -in /root/release.pub.pem -outform DER | tail -c 32 | od -An -v -tx1 | tr -d ' \n')
make -C server GPU=1 CODE_PUBKEY="$PUBHEX" -j"$(nproc)"     # the server trusts the CollinS key for system code
echo "== signing the system code"
CODE_PUB=/root/release.pub.pem sh tools/release/sign-code.sh /src /root/release.key.pem

# fetch (github.com/areofyl/fetch, ISC), pinned to the reviewed 3.0.0 release commit
FETCH_REV=24ca077dabd830809fb6e28f23958ea9330b24c8
if [ "$(git -C /root/fetch rev-parse HEAD 2>/dev/null)" != "$FETCH_REV" ]; then
    rm -rf /root/fetch
    git clone -q https://github.com/areofyl/fetch.git /root/fetch
    git -C /root/fetch checkout -q "$FETCH_REV"
fi
make -C /root/fetch
export FETCH_DIR=/root/fetch

mkdir -p /root/rclone
ls /root/rclone/lordos-rclone_*_amd64.deb >/dev/null 2>&1 || sh tools/iso/mkdeb-rclone.sh /root/rclone amd64
export RCLONE_DEB=$(ls /root/rclone/lordos-rclone_*_amd64.deb | sort -V | tail -1)

# show the build's logs live in this terminal (build.sh keeps them in files)
mkdir -p /var/tmp/collins-iso
tail -n 0 -F /var/tmp/collins-iso/debootstrap.log /var/tmp/collins-iso/apt.log 2>/dev/null &
TAILPID=$!
trap 'kill $TAILPID 2>/dev/null || true' EXIT
sh tools/iso/build.sh /var/tmp/collins-iso
kill $TAILPID 2>/dev/null || true

CH=/var/tmp/collins-iso/chroot
echo "== checking what is really inside the ISO"
code=$(chroot "$CH" /usr/lib/collins/bin/collins-server --check-code /usr/lib/collins 2>&1) || true
grep -q '^state: verified' <<<"$code" || { tail -20 <<<"$code"; echo "STOP: the system code in the ISO is not signed and verified"; exit 1; }
echo "  ok       system code signed by CollinS"
[ -x "$CH/usr/local/bin/fetch" ] && echo "  ok       fetch" || echo "  MISSING  fetch"
ls "$CH"/boot/vmlinuz-7.3.* >/dev/null 2>&1 || { echo "STOP: the ISO does not have the 7.3 kernel"; exit 1; }
echo "  ok       kernel 7.3"
installed=$(chroot "$CH" dpkg -l | awk '$1=="ii"{print $2}')
for pkg in wine lutris vlc localsend jmtpfs gdebi lordos onlyoffice gparted gnome-disk-utility; do
    if grep -qi "^$pkg" <<<"$installed"; then echo "  ok       $pkg"; else echo "  MISSING  $pkg"; fi
done
[ -f "$CH/etc/polkit-1/rules.d/49-collins-udisks-mount.rules" ] && echo "  ok       drive-mount rule" || echo "  MISSING  drive-mount rule"
chroot "$CH" getent passwd collins | grep -q ':CollinS' && echo "  ok       user CollinS" || echo "  MISSING  user CollinS"
grep -qx CollinS-live "$CH/etc/hostname" && echo "  ok       computer name CollinS-live" || echo "  MISSING  computer name CollinS-live"
grep -q '^NAME="CollinS"' "$CH/usr/lib/os-release" && echo "  ok       system name CollinS" || echo "  MISSING  system name CollinS"
chroot "$CH" sh -c 'for f in /usr/lib/collins/bin/*; do ldd "$f" 2>/dev/null | grep "not found" | sed "s|^|  BROKEN $f:|"; done' || true
INNER

install -m 600 "$KEY" "$B/root/release.key.pem"
openssl pkey -in "$KEY" -pubout -out "$B/root/release.pub.pem"

chroot "$B" /usr/bin/env -i TERM="${TERM:-dumb}" /bin/bash /root/inner.sh

mkdir -p "$BUILD_DIR/iso"
for f in "$B"/var/tmp/collins-iso/out/*.iso*; do        # the ISO and its checksum, named CollinS
    n=$(basename "$f"); n=${n#lordos-live-}; mv "$f" "$BUILD_DIR/iso/collins-1.2-phoenix-${n#*-}"
done
sed -i 's/lordos-live-[0-9.]*-/collins-1.2-phoenix-/' "$BUILD_DIR"/iso/collins-1.2-phoenix-*.sha256
chown -R "${SUDO_USER:-root}:" "$BUILD_DIR/iso"
echo
echo "DONE. Your ISO:"
ls -lh "$BUILD_DIR"/iso/collins-1.2-phoenix-*.iso
