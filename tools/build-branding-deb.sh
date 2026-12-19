#!/bin/bash
# build-branding-deb.sh - builds collins-branding_<version>_all.deb, a tiny CollinS update.
# It puts the CollinS website into /etc/os-release (HOME_URL). Safe to install twice.
set -euo pipefail

VERSION=${1:-1.1.0}
OUT=${2:-.}
URL="https://collins-os.netlify.app/"
PKG=collins-branding

t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mkdir -p "$t/$PKG/DEBIAN"

cat > "$t/$PKG/DEBIAN/control" <<CONTROL
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: CollinS <noreply@collins-os.netlify.app>
Section: misc
Priority: optional
Homepage: $URL
Description: CollinS branding details
 Adds the CollinS website address to the system's os-release file.
CONTROL

cat > "$t/$PKG/DEBIAN/postinst" <<POSTINST
#!/bin/sh
set -e
f=/usr/lib/os-release
case "\$1" in
configure)
    if [ -f "\$f" ]; then
        if grep -q '^HOME_URL=' "\$f"; then
            sed -i 's|^HOME_URL=.*|HOME_URL="$URL"|' "\$f"
        else
            [ -z "\$(tail -c1 "\$f")" ] || echo >> "\$f"
            echo 'HOME_URL="$URL"' >> "\$f"
        fi
    fi
    ;;
esac
exit 0
POSTINST
chmod 0755 "$t/$PKG/DEBIAN/postinst"

mkdir -p "$OUT"
dpkg-deb --root-owner-group -Zxz -b "$t/$PKG" "$OUT/${PKG}_${VERSION}_all.deb" >/dev/null
echo "Built $OUT/${PKG}_${VERSION}_all.deb"
