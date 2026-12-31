#!/usr/bin/env bash
# clean-collins.sh - frees the space old builds left behind, and keeps every download cache.
#   sudo bash tools/clean-collins.sh         only shows what would go
#   sudo bash tools/clean-collins.sh --yes   deletes it
set -euo pipefail
SRC=$(cd "$(dirname "$0")/.." && pwd)
BUILD_DIR=${BUILD_DIR:-/var/tmp/collins-builder}
B="$BUILD_DIR/deb13"
W="$B/var/tmp/collins-iso"

[ "$(id -u)" = 0 ] || { echo "STOP: run it with sudo" >&2; exit 1; }
# /dev is bind-mounted into the builder: deleting through a live mount would hit the real system
if awk '{print $2}' /proc/mounts | grep -qE "^($BUILD_DIR|/var/tmp/(lordos|collins)-iso)/"; then
    echo "STOP: something is still mounted under a build folder. Reboot, then run this again." >&2; exit 1
fi

shopt -s nullglob
junk=("$W/chroot" "$W/image" "$W/img" "$W/out" /var/tmp/lordos-iso /var/tmp/collins-iso)
isos=("$BUILD_DIR"/iso/*.iso)
if [ ${#isos[@]} -gt 1 ]; then      # keep the newest ISO and its checksum
    newest=$(ls -t "${isos[@]}" | head -n 1)
    for i in "${isos[@]}"; do [ "$i" = "$newest" ] || junk+=("$i" "$i.sha256"); done
fi
for d in "$SRC"/tools/{iso,rpi}/rootfs/usr/lib/lordos; do
    [ -n "$(git -c safe.directory="$SRC" -C "$SRC" ls-files "$d")" ] || junk+=("$d")
done

found=0
for p in "${junk[@]}"; do
    [ -e "$p" ] || continue
    found=1
    du -xsh "$p"
    [ "${1:-}" != --yes ] || rm -rf --one-file-system "$p"
done
[ $found = 1 ] || echo "nothing to clean"
[ "${1:-}" = --yes ] || echo "Nothing deleted yet. Add --yes to delete the above."
df -h --output=avail,target "$BUILD_DIR" 2>/dev/null || true
