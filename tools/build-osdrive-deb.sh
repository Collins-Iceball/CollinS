#!/bin/bash
# build-osdrive-deb.sh - builds collins-osdrive_<version>_all.deb from tools/iso/rootfs
#   bash tools/build-osdrive-deb.sh [version] [output folder]
#   bash tools/collins-apt.sh publish collins-osdrive_<version>_all.deb
set -euo pipefail
VERSION=${1:-1.0.0}
OUT=${2:-.}
R=$(cd "$(dirname "$0")" && pwd)/iso/rootfs
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
p=$t/collins-osdrive
install -d -m 755 "$p" "$p/DEBIAN"
install -D -m 755 "$R/usr/libexec/collins-osdrive" "$p/usr/libexec/collins-osdrive"
install -D -m 644 "$R/usr/lib/systemd/system/collins-osdrive@.service" "$p/usr/lib/systemd/system/collins-osdrive@.service"
install -D -m 644 "$R/usr/lib/udev/rules.d/99-collins-osdrive.rules" "$p/usr/lib/udev/rules.d/99-collins-osdrive.rules"

cat > "$p/DEBIAN/control" <<CONTROL
Package: collins-osdrive
Version: $VERSION
Architecture: all
Depends: bindfs, fuse3, udev, systemd
Maintainer: CollinS <noreply@collins-os.netlify.app>
Section: admin
Priority: optional
Homepage: https://collins-os.netlify.app/
Description: other Linux installations in Files, read and write
 Shows ext4 drives that hold an operating system in Files for the
 administrator, without changing any owner or permission on the drive.
CONTROL

cat > "$p/DEBIAN/postinst" <<'POST'
#!/bin/sh
set -e
[ "$1" = configure ] || exit 0
live=
if [ -d /run/systemd/system ] && ! ischroot; then live=1; fi
# stop first, while the old files still exist, so their mounts come off cleanly
[ -z "$live" ] || systemctl stop 'collins-osdrive@*' || true
# the hand-installed version would override the packaged one
rm -f /usr/local/sbin/collins-osdrive /etc/systemd/system/collins-osdrive@.service /etc/udev/rules.d/99-collins-osdrive.rules
if [ -n "$live" ]; then
    systemctl daemon-reload
    udevadm control --reload
    udevadm trigger --subsystem-match=block --action=change
fi
exit 0
POST
cat > "$p/DEBIAN/prerm" <<'PRERM'
#!/bin/sh
set -e
if [ -d /run/systemd/system ] && ! ischroot; then systemctl stop 'collins-osdrive@*' || true; fi
exit 0
PRERM
chmod 755 "$p/DEBIAN/postinst" "$p/DEBIAN/prerm"
mkdir -p "$OUT"
dpkg-deb --root-owner-group -Zxz -b "$p" "$OUT/collins-osdrive_${VERSION}_all.deb" >/dev/null
echo "Built $OUT/collins-osdrive_${VERSION}_all.deb"
